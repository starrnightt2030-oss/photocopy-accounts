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
    expect(find.text('دفع جزء'), findsWidgets); // part paid, clearly labelled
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
    expect(find.text('الإجمالي العام'), findsOneWidget);
    // cost 2,100 ج and selling price 3,000 ج for the whole account
    expect(find.text('2,100 ج.م'), findsWidgets);
    expect(find.text('3,000 ج.م'), findsWidgets);
    expect(find.text('سعر التكلفة'), findsWidgets);
    expect(find.text('سعر البيع'), findsWidgets);
    // The teacher summary is built with the same cost / selling / profit columns.
    expect(find.text('الأرباح حسب المدرس'), findsOneWidget);
    expect(find.text('أ. محمود عبد الحليم'), findsWidgets);
  });

  testWidgets('print shop report per teacher shows status and copies', (tester) async {
    await pump(tester, ReportsScreen(initialShopId: store.shops.first.id, initialShopTeacherId: teacherId));
    expect(find.text('كشف حساب المطبعة'), findsWidgets);
    expect(find.textContaining('لسه في المطبعة'), findsWidgets);
    expect(find.text('150'), findsWidgets); // copies printed
    expect(find.text('150'), findsWidgets); // copies
    expect(find.text('1,000 ج.م'), findsWidgets); // paid to the shop
    // Cost-price columns and the paper total: 120×40 + 30×40 = 6,000 sheets at 0.35 / 0.50.
    expect(find.text('سعر التكلفة'), findsOneWidget);
    expect(find.text('ورق'), findsOneWidget);
    expect(find.textContaining('6000 ورقة مطبوعة'), findsWidgets);
    expect(find.text('2,100 ج.م'), findsWidgets); // total cost (1,680 + 420)
  });

  testWidgets('profits report previews the paper with total and save buttons', (tester) async {
    await pump(tester, const ProfitsReportScreen());
    expect(find.text('حفظ صورة'), findsOneWidget);
    expect(find.text('PDF'), findsOneWidget);
    expect(find.text('طباعة'), findsOneWidget);
    expect(find.text('الأرباح حسب المادة'), findsOneWidget);
    expect(find.text('الأرباح حسب المدرس'), findsOneWidget);
    expect(find.text('إجمالي سعر التكلفة'), findsOneWidget);
    expect(find.text('إجمالي سعر البيع (150 نسخة)'), findsOneWidget);
    expect(find.textContaining('الإجمالي العام'), findsWidgets);
  });

  testWidgets('combined print shop report breaks down by teacher and by subject', (tester) async {
    final shop = store.shops.first.id!;
    final t2 = await store.addTeacher('أ. سامي');
    final s2 = await store.addSubject(t2.id!, 'كيمياء', '3 ثانوي');
    final now = DateTime.now();
    await store.addBatch(Batch(
      subjectId: s2.id!, printShopId: shop, kind: BatchKind.base, sheets: 10, copies: 20,
      sellPrice: 60, costPrice: 40, orderedAt: now.subtract(const Duration(days: 2)),
    ));
    await pump(tester, ReportsScreen(initialShopId: shop));
    expect(find.text('كشف حساب المطبعة'), findsWidgets);
    expect(find.text('ملخص حسب المدرس'), findsOneWidget);
    expect(find.text('ملخص حسب المادة'), findsOneWidget);
    expect(find.text('أ. محمود عبد الحليم'), findsWidgets);
    expect(find.text('أ. سامي'), findsWidgets);
    expect(find.textContaining('دفع جزء'), findsWidgets);
    // Old batches (1,680 + 420) + new chemistry batch (10 × 20 × 0.40 = 80) = 2,180 ج.
    expect(find.text('2,180 ج.م'), findsWidgets);
  });

  testWidgets('teacher payment sheet brings all subjects and splits a total', (tester) async {
    final shop = store.shops.first.id!;
    final chem = await store.addSubject(teacherId, 'كيمياء', '3 ثانوي');
    await store.addBatch(Batch(
      subjectId: chem.id!, printShopId: shop, kind: BatchKind.base, sheets: 10, copies: 100,
      sellPrice: 60, costPrice: 40, orderedAt: DateTime.now(),
    ));
    // Physics still owes 1,500 and chemistry owes 600 -> 2,100 total.
    expect(store.teacherOutstanding(teacherId), 210000);

    await pump(tester, TeacherScreen(teacherId: teacherId));
    await tester.tap(find.text('تسجيل فلوس من المدرس'));
    await tester.pumpAndSettle();
    expect(find.textContaining('دفع كام'), findsOneWidget);
    expect(find.text('فيزياء · 3 ثانوي'), findsWidgets);
    expect(find.text('كيمياء · 3 ثانوي'), findsWidgets);
    expect(find.textContaining('إجمالي الباقي على أ. محمود عبد الحليم'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '2000');
    await tester.pumpAndSettle();
    // Preview shows the split: 1,500 to physics and 500 to chemistry.
    expect(find.text('− 1,500 ج.م'), findsOneWidget);
    expect(find.text('− 500 ج.م'), findsOneWidget);
    await tester.tap(find.text('حفظ الدفعة'));
    await tester.pumpAndSettle();

    expect(store.summary(subjectId).teacherDue, 0);
    expect(store.summary(chem.id!).teacherDue, 10000); // 600 - 500 = 100 ج
    expect(store.payments.where((p) => p.party == PaymentParty.teacher && p.subjectId == subjectId).map((p) => p.amount), [150000, 150000]);
    expect(store.payments.where((p) => p.party == PaymentParty.teacher && p.subjectId == chem.id).single.amount, 50000);
  });

  testWidgets('print shop pay picker scrolls, searches and reaches every teacher', (tester) async {
    final shop = store.shops.first.id!;
    for (var i = 1; i <= 12; i++) {
      final t = await store.addTeacher('أ. مدرس رقم $i');
      final s = await store.addSubject(t.id!, 'مادة $i', '3 ثانوي');
      await store.addBatch(Batch(
        subjectId: s.id!, printShopId: shop, kind: BatchKind.base, sheets: 5, copies: 20 - i,
        sellPrice: 50, costPrice: 30, orderedAt: DateTime.now().subtract(Duration(days: i)),
      ));
    }
    await pump(tester, const PrintShopScreen());
    await tester.tap(find.text('سداد لمدرس'));
    await tester.pumpAndSettle();
    expect(find.textContaining('سداد للمطبعة عن مين؟'), findsOneWidget);
    expect(find.textContaining('13 مدرس'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);

    // The list scrolls to the last teacher (smallest due).
    await tester.drag(find.byType(ListView).last, const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(find.text('أ. مدرس رقم 12'), findsOneWidget);

    // Search narrows the list to any teacher, even one far down.
    await tester.enterText(find.byType(TextField), 'مدرس رقم 12');
    await tester.pumpAndSettle();
    expect(find.text('أ. مدرس رقم 12'), findsOneWidget);
    expect(find.text('أ. مدرس رقم 11'), findsNothing);

    await tester.tap(find.text('أ. مدرس رقم 12'));
    await tester.pumpAndSettle();
    expect(find.textContaining('سداد للمطبعة · أ. مدرس رقم 12'), findsOneWidget);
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
