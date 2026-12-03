import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photocopy_accounts/core/theme.dart';
import 'package:photocopy_accounts/data/database.dart';
import 'package:photocopy_accounts/data/models.dart';
import 'package:photocopy_accounts/data/store.dart';
import 'package:photocopy_accounts/services/auth_service.dart';
import 'package:photocopy_accounts/services/backup_service.dart';
import 'package:photocopy_accounts/services/settings.dart';
import 'package:photocopy_accounts/services/sound_service.dart';
import 'package:photocopy_accounts/ui/screens/add_batch_screen.dart';
import 'package:photocopy_accounts/ui/screens/forms.dart';
import 'package:photocopy_accounts/ui/screens/home_shell.dart';
import 'package:photocopy_accounts/ui/screens/lock_screen.dart';
import 'package:photocopy_accounts/ui/screens/notifications_screen.dart';
import 'package:photocopy_accounts/ui/screens/print_shop_screen.dart';
import 'package:photocopy_accounts/ui/screens/profits_screen.dart';
import 'package:photocopy_accounts/ui/screens/reports_screen.dart';
import 'package:photocopy_accounts/ui/screens/settings_screen.dart';
import 'package:photocopy_accounts/ui/screens/subject_screen.dart';
import 'package:photocopy_accounts/ui/screens/teacher_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Batch;

/// Renders every screen at phone size with sample data, to catch layout
/// overflows and build errors before an APK is made.
void main() {
  sqfliteFfiInit();
  setUpAll(() async {
    // Real Arabic font so text widths match the phone.
    final loader = FontLoader(appFont);
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      final bytes = File('assets/fonts/IBMPlexSansArabic-$w.ttf').readAsBytesSync();
      loader.addFont(Future.value(ByteData.view(bytes.buffer)));
    }
    await loader.load();
  });
  late AppStore store;
  late AppSettings settings;
  late int subjectId;
  late int teacherId;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    settings = await AppSettings.load();
    store = AppStore(await AppDatabase.open(path: inMemoryDatabasePath, factory: databaseFactoryFfiNoIsolate));
    await store.load();
    final t = await store.addTeacher('أ. محمود عبد الحليم', phone: '01000000000');
    teacherId = t.id!;
    final s = await store.addSubject(t.id!, 'فيزياء', '3 ثانوي');
    subjectId = s.id!;
    final shop = store.shops.first.id!;
    final now = DateTime.now();
    final b = await store.addBatch(Batch(
      subjectId: s.id!, printShopId: shop, kind: BatchKind.base, sheets: 40, copies: 120,
      sellPrice: 50, costPrice: 35, orderedAt: now.subtract(const Duration(days: 20)),
    ));
    await store.setBatchStage(b, BatchStage.delivered, when: now.subtract(const Duration(days: 18)));
    await store.addBatch(Batch(
      subjectId: s.id!, printShopId: shop, kind: BatchKind.extra, sheets: 40, copies: 30,
      sellPrice: 50, costPrice: 35, orderedAt: now.subtract(const Duration(days: 4)), atShopAt: now.subtract(const Duration(days: 4)),
    ));
    await store.addPayment(Payment(party: PaymentParty.teacher, subjectId: s.id!, amount: 150000, date: now.subtract(const Duration(days: 10)), note: 'كاش'));
    await store.addPayment(Payment(party: PaymentParty.shop, subjectId: s.id!, printShopId: shop, amount: 100000, date: now.subtract(const Duration(days: 9))));
    await store.checkAlerts(now: now, overdueDays: 14, shopLateDays: 3);
  });

  tearDown(() => store.database.close());

  Future<void> pump(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider.value(value: store),
        ChangeNotifierProvider(create: (_) => BackupService(store, settings)),
        Provider(create: (_) => SoundService()..enabled = false),
        Provider(create: (_) => AuthService()),
      ],
      child: MaterialApp(
        theme: buildTheme(),
        locale: const Locale('ar', 'EG'),
        supportedLocales: const [Locale('ar', 'EG')],
        localizationsDelegates: const [GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
        home: child,
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('home and every tab render', (tester) async {
    await pump(tester, const HomeShell());
    expect(find.text('محتاج متابعة'), findsOneWidget);
    for (final label in ['المدرسين', 'التقارير', 'الرئيسية']) {
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }
    // The print shop tab asks for the PIN first.
    await tester.tap(find.text('المطبعة').last);
    await tester.pumpAndSettle();
    expect(find.byType(LockScreen), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byType(LockScreen), findsNothing);
    expect(find.text('عليك للمطبعة'), findsNothing);
    // Eye toggle hides money.
    await tester.tap(find.byTooltip('إخفاء الأرصدة'));
    await tester.pumpAndSettle();
    expect(find.textContaining('••••'), findsWidgets);
  });

  testWidgets('teacher and subject screens render with all tabs', (tester) async {
    await pump(tester, TeacherScreen(teacherId: teacherId));
    expect(find.text('فيزياء · 3 ثانوي'), findsOneWidget);
    await pump(tester, SubjectScreen(subjectId: subjectId));
    expect(find.text('اتسلمت للمدرس'), findsWidgets);
    await tester.tap(find.text('حركة الفلوس'));
    await tester.pumpAndSettle();
    // Nothing about cost or profit on the screens a teacher may see.
    expect(find.textContaining('تكلفة'), findsNothing);
    expect(find.textContaining('مكسب'), findsNothing);
  });

  testWidgets('add batch calculates live', (tester) async {
    await pump(tester, AddBatchScreen(subjectId: subjectId));
    // Extra prefilled from the last batch: 40 sheets × 0.50
    await tester.enterText(find.byType(TextField).at(1), '10');
    await tester.pumpAndSettle();
    expect(find.text('200 ج'), findsOneWidget); // 10 copies × 20
    expect(find.textContaining('مكسب'), findsNothing);
    expect(find.textContaining('تكلفة'), findsNothing);
  });

  testWidgets('print shop tab shows the account and its history', (tester) async {
    await pump(tester, const PrintShopScreen());
    expect(find.text('عليك للمطبعة'), findsOneWidget);
    expect(find.text('حساب كل مدرس'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('−1,000'), 200, scrollable: find.byType(Scrollable).last);
    expect(find.text('−1,000'), findsOneWidget); // the shop payment in the history
  });

  testWidgets('home shows no profit; profits screen shows it per subject', (tester) async {
    await pump(tester, const HomeShell());
    expect(find.textContaining('مكسب'), findsNothing);
    await pump(tester, const ProfitsScreen());
    expect(find.text('صافي المكسب الكلي'), findsOneWidget);
    // 120 copies × 40 × (0.50 − 0.35) = 720 ; extra 30 copies = 180
    expect(find.text('900 ج.م'), findsWidgets);
    expect(find.text('فيزياء · 3 ثانوي'), findsWidgets);
  });

  testWidgets('print shop report per teacher shows status and copies', (tester) async {
    await pump(tester, ReportsScreen(initialShopId: store.shops.first.id, initialShopTeacherId: teacherId));
    expect(find.text('كشف حساب المطبعة'), findsOneWidget);
    expect(find.textContaining('لسه في المطبعة'), findsWidgets);
    expect(find.text('150'), findsWidgets); // copies printed
    expect(find.text('1,000 ج.م'), findsWidgets); // paid to the shop
  });

  testWidgets('new subject offers secondary grades only', (tester) async {
    await pump(tester, Builder(builder: (c) => Scaffold(body: Center(child: TextButton(onPressed: () => showSubjectForm(c, teacherId: teacherId), child: const Text('go'))))));
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    for (final g in ['الأول الثانوي', 'الثاني الثانوي', 'الثالث الثانوي']) {
      expect(find.text(g), findsOneWidget);
    }
    expect(find.textContaining('إعدادي'), findsNothing);
  });

  testWidgets('statement, notifications and settings render', (tester) async {
    await pump(tester, ReportsScreen(initialTeacherId: teacherId));
    expect(find.text('المتبقي على المدرس'), findsOneWidget);
    expect(find.text('1,500 ج.م'), findsWidgets);
    await pump(tester, const NotificationsScreen());
    expect(find.text('أوردر متأخر في المطبعة'), findsOneWidget);
    await pump(tester, const SettingsScreen());
    expect(find.text('مزامنة Google Drive'), findsOneWidget);
  });
}
