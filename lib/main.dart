import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'data/database.dart';
import 'data/models.dart';
import 'data/store.dart';
import 'services/auth_service.dart';
import 'services/backup_service.dart';
import 'services/notification_service.dart';
import 'services/settings.dart';
import 'services/sound_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final settings = await AppSettings.load();
  final store = AppStore(await AppDatabase.open());
  await store.load();

  final backup = BackupService(store, settings);
  final sounds = SoundService()..enabled = settings.sounds;
  settings.addListener(() => sounds.enabled = settings.sounds);
  final notifications = NotificationService();

  store.onDataChanged = backup.markDirty;
  store.onNewNotices = (list) {
    if (!settings.pushAlerts) return;
    for (final n in list) {
      notifications.show(n);
    }
    if (list.any((n) => n.type == NoticeType.overdueTeacher || n.type == NoticeType.lateAtShop)) {
      sounds.play(AppSound.alert);
    }
  };

  runApp(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: settings),
      ChangeNotifierProvider.value(value: store),
      ChangeNotifierProvider.value(value: backup),
      Provider.value(value: sounds),
      Provider.value(value: notifications),
      Provider(create: (_) => AuthService()),
    ],
    child: const PhotocopyApp(),
  ));

  await notifications.init();
  await backup.init();
  await store.checkAlerts(now: DateTime.now(), overdueDays: settings.overdueDays, shopLateDays: settings.shopLateDays);
}
