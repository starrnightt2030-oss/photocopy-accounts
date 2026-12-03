import 'dart:async';
import 'dart:io';

import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/database.dart';
import '../data/store.dart';
import 'settings.dart';

enum SyncState { off, idle, syncing, ok, error, needsSignIn }

/// Keeps a copy of the database on Google Drive (hidden app folder) and on
/// the phone, so no data is lost if the phone is lost or changed.
///
/// - Every change schedules an upload 15 seconds later (changes are batched).
/// - A dated copy is kept per day for the last 30 days on Drive.
/// - Restoring replaces the local database with the chosen copy.
class BackupService extends ChangeNotifier {
  final AppStore store;
  final AppSettings settings;

  BackupService(this.store, this.settings);

  static const _scopes = [drive.DriveApi.driveAppdataScope];
  static const _latestName = 'latest.db';
  static const serverClientId = String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');

  SyncState state = SyncState.off;
  String? lastError;
  bool _dirty = false;
  Timer? _debounce;
  bool _initialized = false;
  GoogleSignInAccount? _account;

  bool get driveConfigured => serverClientId.isNotEmpty;

  Future<void> init() async {
    if (!settings.driveEnabled) {
      state = SyncState.off;
      notifyListeners();
      return;
    }
    await _ensureInit();
    try {
      _account = await GoogleSignIn.instance.attemptLightweightAuthentication();
      state = _account == null ? SyncState.needsSignIn : SyncState.idle;
    } catch (e) {
      state = SyncState.needsSignIn;
    }
    notifyListeners();
    if (settings.lastDataChangeMs > settings.lastBackupMs) markDirty();
  }

  Future<void> _ensureInit() async {
    if (_initialized) return;
    await GoogleSignIn.instance.initialize(serverClientId: driveConfigured ? serverClientId : null);
    _initialized = true;
  }

  /// Interactive sign-in from the settings screen.
  Future<bool> connectDrive() async {
    try {
      await _ensureInit();
      _account = await GoogleSignIn.instance.authenticate(scopeHint: _scopes);
      await _account!.authorizationClient.authorizeScopes(_scopes);
      settings.driveEnabled = true;
      settings.driveAccount = _account!.email;
      state = SyncState.idle;
      notifyListeners();
      return true;
    } catch (e) {
      lastError = e.toString();
      state = SyncState.error;
      notifyListeners();
      return false;
    }
  }

  Future<void> disconnectDrive() async {
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
    _account = null;
    settings.driveEnabled = false;
    settings.driveAccount = '';
    state = SyncState.off;
    notifyListeners();
  }

  /// Called by the store after every change.
  void markDirty() {
    settings.lastDataChangeMs = DateTime.now().millisecondsSinceEpoch;
    _dirty = true;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 15), () => backupNow());
  }

  /// Called when the app goes to the background: upload pending changes now.
  Future<void> flush() async {
    if (_dirty) await backupNow();
  }

  Future<drive.DriveApi?> _api({bool interactive = false}) async {
    if (!settings.driveEnabled) return null;
    await _ensureInit();
    _account ??= await GoogleSignIn.instance.attemptLightweightAuthentication();
    if (_account == null) {
      if (!interactive) return null;
      _account = await GoogleSignIn.instance.authenticate(scopeHint: _scopes);
    }
    var auth = await _account!.authorizationClient.authorizationForScopes(_scopes);
    if (auth == null) {
      if (!interactive) return null;
      auth = await _account!.authorizationClient.authorizeScopes(_scopes);
    }
    return drive.DriveApi(auth.authClient(scopes: _scopes));
  }

  /// Writes a consistent snapshot of the database to a temp file.
  Future<File> _snapshot() async {
    final db = store.database.db;
    final dir = await getTemporaryDirectory();
    final out = File(p.join(dir.path, 'snapshot.db'));
    if (await out.exists()) await out.delete();
    try {
      await db.execute('VACUUM INTO ?', [out.path]);
    } catch (_) {
      // Older SQLite: flush the journal and copy the file.
      try {
        await db.rawQuery('PRAGMA wal_checkpoint(FULL)');
      } catch (_) {}
      await File(db.path).copy(out.path);
    }
    return out;
  }

  /// Keeps the last 10 copies on the phone itself.
  Future<void> _localCopy(File snap) async {
    final dir = Directory(p.join((await getApplicationDocumentsDirectory()).path, 'backups'));
    await dir.create(recursive: true);
    final name = 'backup-${DateFormat('yyyyMMdd-HHmmss').format(DateTime.now())}.db';
    await snap.copy(p.join(dir.path, name));
    final files = dir.listSync().whereType<File>().toList()..sort((a, b) => b.path.compareTo(a.path));
    for (final f in files.skip(10)) {
      await f.delete();
    }
  }

  /// Copy taken right before a full reset. Kept on the phone and, when
  /// connected, on Drive under its own name so the daily copies never replace it.
  /// Returns true when the Drive copy was saved.
  Future<bool> safetyBackup() async {
    final snap = await _snapshot();
    await _localCopy(snap);
    if (!settings.driveEnabled) return false;
    try {
      final api = await _api();
      if (api == null) return false;
      await _upload(api, snap, 'before-reset-${DateFormat('yyyyMMdd-HHmmss').format(DateTime.now())}.db');
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> backupNow({bool interactive = false}) async {
    _debounce?.cancel();
    final wasDirty = _dirty;
    _dirty = false;
    File snap;
    try {
      snap = await _snapshot();
      await _localCopy(snap);
    } catch (e) {
      _dirty = wasDirty;
      lastError = e.toString();
      state = SyncState.error;
      notifyListeners();
      return false;
    }
    if (!settings.driveEnabled) {
      settings.lastBackupMs = DateTime.now().millisecondsSinceEpoch;
      notifyListeners();
      return true;
    }
    state = SyncState.syncing;
    notifyListeners();
    try {
      final api = await _api(interactive: interactive);
      if (api == null) {
        _dirty = true;
        state = SyncState.needsSignIn;
        notifyListeners();
        return false;
      }
      await _upload(api, snap, _latestName);
      await _upload(api, snap, 'daily-${DateFormat('yyyyMMdd').format(DateTime.now())}.db');
      await _pruneDaily(api);
      settings.lastBackupMs = DateTime.now().millisecondsSinceEpoch;
      state = SyncState.ok;
      lastError = null;
      notifyListeners();
      return true;
    } catch (e) {
      _dirty = true;
      lastError = e.toString();
      state = SyncState.error;
      notifyListeners();
      // Try again in a few minutes (e.g. no internet right now).
      _debounce = Timer(const Duration(minutes: 5), () => backupNow());
      return false;
    }
  }

  Future<String?> _findId(drive.DriveApi api, String name) async {
    final list = await api.files.list(spaces: 'appDataFolder', q: "name = '$name' and trashed = false", $fields: 'files(id,name)');
    return list.files?.firstOrNull?.id;
  }

  Future<void> _upload(drive.DriveApi api, File f, String name) async {
    final media = drive.Media(f.openRead(), await f.length());
    final id = await _findId(api, name);
    if (id == null) {
      await api.files.create(drive.File(name: name, parents: ['appDataFolder']), uploadMedia: media);
    } else {
      await api.files.update(drive.File(), id, uploadMedia: media);
    }
  }

  Future<void> _pruneDaily(drive.DriveApi api) async {
    final list = await api.files.list(spaces: 'appDataFolder', q: "name contains 'daily-'", orderBy: 'name desc', $fields: 'files(id,name)', pageSize: 100);
    final files = list.files ?? [];
    for (final f in files.skip(30)) {
      await api.files.delete(f.id!);
    }
  }

  /// Backups on Drive, newest first: (id, name, modified).
  Future<List<drive.File>> listDriveBackups() async {
    final api = await _api(interactive: true);
    if (api == null) return [];
    final list = await api.files.list(spaces: 'appDataFolder', orderBy: 'modifiedTime desc', $fields: 'files(id,name,modifiedTime,size)', pageSize: 50);
    return list.files ?? [];
  }

  Future<void> restoreFromDrive(String fileId) async {
    final api = await _api(interactive: true);
    if (api == null) throw StateError('لازم تسجل دخول جوجل الأول');
    final media = await api.files.get(fileId, downloadOptions: drive.DownloadOptions.fullMedia) as drive.Media;
    final tmp = File(p.join((await getTemporaryDirectory()).path, 'restore.db'));
    final sink = tmp.openWrite();
    await media.stream.pipe(sink);
    await _replaceDatabase(tmp);
  }

  /// Shares the current database file so it can be saved anywhere (WhatsApp, Files...).
  Future<void> exportFile() async {
    final snap = await _snapshot();
    final out = File(p.join(snap.parent.path, 'حسابات-التصوير-${DateFormat('yyyy-MM-dd').format(DateTime.now())}.db'));
    await snap.copy(out.path);
    await SharePlus.instance.share(ShareParams(files: [XFile(out.path)], text: 'نسخة احتياطية من حسابات التصوير'));
  }

  Future<bool> importFile() async {
    final files = await FilePicker.pickFiles(dialogTitle: 'اختار ملف النسخة الاحتياطية');
    if (files.isEmpty) return false;
    final bytes = await files.first.xFile.readAsBytes();
    final tmp = File(p.join((await getTemporaryDirectory()).path, 'import.db'));
    await tmp.writeAsBytes(bytes, flush: true);
    await _replaceDatabase(tmp);
    return true;
  }

  Future<void> _replaceDatabase(File candidate) async {
    // Make sure the file really is our database before touching the real one.
    final check = await AppDatabase.open(path: candidate.path);
    try {
      await check.db.rawQuery('SELECT COUNT(*) FROM teachers');
      await check.db.rawQuery('SELECT COUNT(*) FROM batches');
    } finally {
      await check.close();
    }
    final snap = await _snapshot();
    await _localCopy(snap); // keep what we had, just in case
    final path = await AppDatabase.defaultPath();
    await store.database.close();
    for (final suffix in ['-wal', '-shm', '-journal']) {
      final f = File('$path$suffix');
      if (await f.exists()) await f.delete();
    }
    await candidate.copy(path);
    await store.reopen(await AppDatabase.open(path: path));
    settings.lastDataChangeMs = DateTime.now().millisecondsSinceEpoch;
    notifyListeners();
  }
}
