import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

/// App lock: a 4-digit PIN (stored only as a salted hash in the Android
/// keystore-backed secure storage) plus the phone's fingerprint.
class AuthService {
  final FlutterSecureStorage _storage;
  final LocalAuthentication _bio;

  AuthService({FlutterSecureStorage? storage, LocalAuthentication? bio})
      : _storage = storage ?? const FlutterSecureStorage(),
        _bio = bio ?? LocalAuthentication();

  static const _kHash = 'pin_hash';
  static const _kSalt = 'pin_salt';

  Future<bool> hasPin() async => (await _storage.read(key: _kHash)) != null;

  String _hash(String pin, String salt) => sha256.convert(utf8.encode('$salt:$pin')).toString();

  Future<void> setPin(String pin) async {
    final rnd = Random.secure();
    final salt = base64Url.encode(List<int>.generate(16, (_) => rnd.nextInt(256)));
    await _storage.write(key: _kSalt, value: salt);
    await _storage.write(key: _kHash, value: _hash(pin, salt));
  }

  Future<bool> checkPin(String pin) async {
    final salt = await _storage.read(key: _kSalt);
    final hash = await _storage.read(key: _kHash);
    if (salt == null || hash == null) return false;
    return _hash(pin, salt) == hash;
  }

  Future<bool> biometricAvailable() async {
    try {
      return await _bio.isDeviceSupported() && await _bio.canCheckBiometrics;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static bool _busy = false;
  static DateTime? _lastPrompt;

  /// True while the fingerprint prompt is open or just closed. The prompt
  /// pauses the app on many phones, and that pause must not count as
  /// "the user left the app".
  static bool get promptActive => _busy || (_lastPrompt != null && DateTime.now().difference(_lastPrompt!) < const Duration(seconds: 5));

  /// One fingerprint prompt at a time. persistAcrossBackgrounding stays off:
  /// on many Android phones the prompt itself pauses the app, and with it on
  /// the plugin shows the prompt again right after a successful touch.
  Future<bool> authenticateBiometric() async {
    if (_busy) return false;
    _busy = true;
    try {
      return await _bio.authenticate(
        localizedReason: 'افتح حسابات التصوير',
        biometricOnly: true,
        sensitiveTransaction: false,
      );
    } on Exception {
      return false;
    } finally {
      _busy = false;
      _lastPrompt = DateTime.now();
    }
  }
}
