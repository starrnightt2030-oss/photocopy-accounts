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
      title: 'Printora',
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
  /// Clock used for the auto-lock check; replaceable in tests.
  final DateTime Function() now;
  const LockGate({super.key, this.now = DateTime.now});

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
      // A pause caused by the fingerprint prompt itself is not the user
      // leaving the app.
      if (!AuthService.promptActive) _pausedAt = widget.now();
      context.read<BackupService>().flush();
    } else if (state == AppLifecycleState.resumed) {
      final pausedAt = _pausedAt;
      // Always forget the old pause time. If it stayed around, the resumed
      // event fired when the fingerprint prompt closes would look like a long
      // absence and lock the app (and reopen the prompt) again and again.
      _pausedAt = null;
      final away = pausedAt == null ? Duration.zero : widget.now().difference(pausedAt);
      if (settings.autoLock && away > const Duration(minutes: 1) && _hasPin == true) {
        setState(() => _locked = true);
      }
      context.read<AppStore>().checkAlerts(now: widget.now(), overdueDays: settings.overdueDays, shopLateDays: settings.shopLateDays);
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
