import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photocopy_accounts/app.dart';
import 'package:photocopy_accounts/core/theme.dart';
import 'package:photocopy_accounts/data/database.dart';
import 'package:photocopy_accounts/data/store.dart';
import 'package:photocopy_accounts/services/auth_service.dart';
import 'package:photocopy_accounts/services/backup_service.dart';
import 'package:photocopy_accounts/services/settings.dart';
import 'package:photocopy_accounts/services/sound_service.dart';
import 'package:photocopy_accounts/ui/screens/home_shell.dart';
import 'package:photocopy_accounts/ui/screens/lock_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Records every fingerprint prompt and lets the test finish it manually.
class _FakeAuth extends AuthService {
  final pending = <Completer<bool>>[];

  @override
  Future<bool> hasPin() async => true;

  @override
  Future<bool> biometricAvailable() async => true;

  @override
  Future<bool> authenticateBiometric() {
    final c = Completer<bool>();
    pending.add(c);
    return c.future;
  }
}

void main() {
  sqfliteFfiInit();
  setUpAll(() async {
    final loader = FontLoader(appFont);
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      final bytes = File('assets/fonts/IBMPlexSansArabic-$w.ttf').readAsBytesSync();
      loader.addFont(Future.value(ByteData.view(bytes.buffer)));
    }
    await loader.load();
  });

  testWidgets('returning from background does not keep reopening the fingerprint prompt', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final settings = await AppSettings.load();
    final store = AppStore(await AppDatabase.open(path: inMemoryDatabasePath, factory: databaseFactoryFfiNoIsolate));
    await store.load();
    addTearDown(() => store.database.close());
    final auth = _FakeAuth();
    final backup = BackupService(store, settings);
    var now = DateTime(2026, 12, 16, 10, 0);
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider.value(value: store),
        ChangeNotifierProvider.value(value: backup),
        Provider(create: (_) => SoundService()..enabled = false),
        Provider<AuthService>.value(value: auth),
      ],
      child: MaterialApp(
        theme: buildTheme(),
        locale: const Locale('ar', 'EG'),
        supportedLocales: const [Locale('ar', 'EG')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: LockGate(now: () => now),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(LockScreen), findsOneWidget);
    expect(auth.pending, hasLength(1));

    auth.pending[0].complete(true);
    await tester.pumpAndSettle();
    expect(find.byType(LockScreen), findsNothing);
    expect(find.byType(HomeShell), findsOneWidget);

    // Leave the app for more than a minute and come back: the lock screen
    // appears and asks for the fingerprint automatically.
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    now = now.add(const Duration(minutes: 2));
    for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(s);
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.byType(LockScreen), findsOneWidget);
    expect(auth.pending, hasLength(2));

    // A correct touch closes the prompt, which also sends a resumed event to
    // the app (after the app was inactive while the prompt was showing). That
    // must unlock, not lock again and reopen the prompt.
    auth.pending[1].complete(true);
    await tester.pumpAndSettle();
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(s);
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.byType(LockScreen), findsNothing);
    expect(auth.pending, hasLength(2));
  });
}
