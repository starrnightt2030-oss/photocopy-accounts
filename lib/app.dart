import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'core/theme.dart';
import 'data/store.dart';
import 'services/auth_service.dart';
import 'services/backup_service.dart';
import 'services/settings.dart';
import 'ui/screens/home_shell.dart';
import 'ui/screens/lock_screen.dart';

class PhotocopyApp extends StatelessWidget {
  const PhotocopyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'حسابات التصوير',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      locale: const Locale('ar', 'EG'),
      supportedLocales: const [Locale('ar', 'EG'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const LockGate(),
    );
  }
}

/// Shows the lock screen at start and after the app was in the background
/// for more than a minute (if auto-lock is on).
class LockGate extends StatefulWidget {
  const LockGate({super.key});

  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate> with WidgetsBindingObserver {
  bool? _hasPin;
  bool _locked = true;
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    context.read<AuthService>().hasPin().then((v) => setState(() => _hasPin = v));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final settings = context.read<AppSettings>();
    if (state == AppLifecycleState.paused) {
      _pausedAt = AuthService.promptActive ? null : DateTime.now();
      context.read<BackupService>().flush();
    } else if (state == AppLifecycleState.resumed) {
      final away = _pausedAt == null ? Duration.zero : DateTime.now().difference(_pausedAt!);
      if (settings.autoLock && away > const Duration(minutes: 1) && _hasPin == true) {
        setState(() => _locked = true);
      }
      context.read<AppStore>().checkAlerts(now: DateTime.now(), overdueDays: settings.overdueDays, shopLateDays: settings.shopLateDays);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_hasPin == null) return const Scaffold(backgroundColor: AppColors.navy);
    if (_hasPin == false) {
      return LockScreen(setup: true, onUnlocked: () => setState(() {
            _hasPin = true;
            _locked = false;
          }));
    }
    return Stack(children: [
      const HomeShell(),
      if (_locked) Positioned.fill(child: LockScreen(onUnlocked: () => setState(() => _locked = false))),
    ]);
  }
}
