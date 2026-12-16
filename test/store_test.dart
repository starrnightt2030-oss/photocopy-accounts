import 'package:flutter_test/flutter_test.dart';
import 'package:photocopy_accounts/data/calc.dart';
import 'package:photocopy_accounts/data/database.dart';
import 'package:photocopy_accounts/data/models.dart';
import 'package:photocopy_accounts/data/store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Batch;

void main() {
  sqfliteFfiInit();
  late AppStore store;

  setUp(() async {
    final db = await AppDatabase.open(path: inMemoryDatabasePath, factory: databaseFactoryFfiNoIsolate);
    store = AppStore(db);
    await store.load();
  });

  tearDown(() => store.database.close());

  Future<(Subject, int)> setupSubject() async {
    final t = await store.addTeacher('أ. محمود');
    final s = await store.addSubject(t.id!, 'فيزياء', '3 ثانوي');
    return (s, store.shops.first.id!);
  }

  test('creates a default print shop', () {
    expect(store.shops, hasLength(1));
  });

  test('subject auto-closes and reopens with an extra', () async {
    final (s, shopId) = await setupSubject();
    final b = await store.addBatch(Batch(
      subjectId: s.id!, printShopId: shopId, kind: BatchKind.base, sheets: 10, copies: 10,
      sellPrice: 50, costPrice: 35, orderedAt: DateTime(2026, 11, 1),
    ));
    expect(store.summary(s.id!).teacherDue, 5000);
    await store.setBatchStage(b, BatchStage.delivered);
    await store.addPayment(Payment(party: PaymentParty.teacher, subjectId: s.id!, amount: 5000, date: DateTime.now()));
    expect(store.subject(s.id!)!.closed, isFalse, reason: 'shop not paid yet');
    await store.payShop(shopId, 3500, DateTime.now());
    expect(store.subject(s.id!)!.closed, isTrue);
    expect(store.notices.any((n) => n.type == NoticeType.subjectClosed), isTrue);

    await store.addBatch(Batch(
      subjectId: s.id!, printShopId: shopId, kind: BatchKind.extra, sheets: 10, copies: 5,
      sellPrice: 50, costPrice: 35, orderedAt: DateTime(2026, 11, 5),
    ));
    expect(store.subject(s.id!)!.closed, isFalse);
    expect(store.summary(s.id!).teacherDue, 2500);
  });

  test('data survives reload from the database', () async {
    final (s, shopId) = await setupSubject();
    await store.addBatch(Batch(
      subjectId: s.id!, printShopId: shopId, kind: BatchKind.base, sheets: 40, copies: 120,
      sellPrice: 50, costPrice: 35, orderedAt: DateTime(2026, 11, 1),
    ));
    await store.addPayment(Payment(party: PaymentParty.teacher, subjectId: s.id!, amount: 150000, date: DateTime.now()));
    await store.load();
    expect(store.summary(s.id!).teacherDue, 90000);
    expect(store.shopSummary(shopId).due, 168000);
  });

  test('dashboard totals and overdue alerts', () async {
    final (s, shopId) = await setupSubject();
    final now = DateTime(2026, 12, 3);
    await store.addBatch(Batch(
      subjectId: s.id!, printShopId: shopId, kind: BatchKind.base, sheets: 40, copies: 100,
      sellPrice: 50, costPrice: 35, orderedAt: DateTime(2026, 11, 1), deliveredAt: DateTime(2026, 11, 2),
      atShopAt: DateTime(2026, 11, 1), receivedAt: DateTime(2026, 11, 2),
    ));
    await store.addBatch(Batch(
      subjectId: s.id!, printShopId: shopId, kind: BatchKind.extra, sheets: 40, copies: 10,
      sellPrice: 50, costPrice: 35, orderedAt: DateTime(2026, 11, 25),
    ));
    final d = store.dashboard(now);
    expect(d.teacherDue, 220000);
    expect(d.teachersOwing, 1);
    expect(d.shopDue, 154000);
    expect(d.monthProfit, 0);
    expect(d.prevMonthCopies, 110);

    await store.checkAlerts(now: now, overdueDays: 14, shopLateDays: 3);
    expect(store.notices.where((n) => n.type == NoticeType.overdueTeacher), hasLength(1));
    expect(store.notices.where((n) => n.type == NoticeType.lateAtShop), hasLength(1));
    // Running again the same day does not duplicate.
    await store.checkAlerts(now: now, overdueDays: 14, shopLateDays: 3);
    expect(store.notices, hasLength(2));
  });

  test('reset erases everything and keeps one default shop', () async {
    final t = await store.addTeacher('أ. سامي');
    final s = await store.addSubject(t.id!, 'عربي', '1 ثانوي');
    await store.addPayment(Payment(party: PaymentParty.teacher, subjectId: s.id!, amount: 5000, date: DateTime(2026, 12, 1)));
    var synced = 0;
    store.onDataChanged = () => synced++;
    await store.resetAll();
    expect(store.teachers, isEmpty);
    expect(store.subjects, isEmpty);
    expect(store.payments, isEmpty);
    expect(store.notices, isEmpty);
    expect(store.shops, hasLength(1));
    expect(synced, 1);
  });

  test('transport expenses come off profit, overall, per month and per subject', () async {
    final (s, shopId) = await setupSubject();
    final now = DateTime.now();
    await store.addBatch(Batch(
      subjectId: s.id!, printShopId: shopId, kind: BatchKind.base, sheets: 10, copies: 100,
      sellPrice: 50, costPrice: 35, orderedAt: now,
    )); // profit 100 × 10 × 0.15 = 150 ج
    await store.addExpense(Expense(date: now, amount: 3000, note: 'تاكسي', subjectId: s.id));
    await store.addExpense(Expense(date: DateTime(now.year - 1, 1, 5), amount: 1000));
    expect(store.netProfit(), 15000 - 4000);
    expect(store.netProfit(month: now), 15000 - 3000);
    expect(store.dashboard(now).monthProfit, 12000);
    expect(store.expensesOf(s.id!), 3000);
    expect(store.profitLastMonths(now).last.$2, 12000);
    await store.deleteExpense(store.expenses.first);
    expect(store.expenses, hasLength(1));
  });

  test('each teacher has a separate account with the shop and pays separately', () async {
    final shopId = store.shops.first.id!;
    final t1 = await store.addTeacher('أ. محمود');
    final t2 = await store.addTeacher('أ. سامي');
    final s1 = await store.addSubject(t1.id!, 'فيزياء', '3 ثانوي');
    final s2 = await store.addSubject(t2.id!, 'كيمياء', '3 ثانوي');
    // Physics: 100 copies × 10 sheets × 0.35 = 350 ج. Chemistry: 100 × 10 × 0.70 = 700 ج.
    final b1 = await store.addBatch(Batch(
      subjectId: s1.id!, printShopId: shopId, kind: BatchKind.base, sheets: 10, copies: 100,
      sellPrice: 50, costPrice: 35, orderedAt: DateTime(2026, 12, 1),
    ));
    await store.addBatch(Batch(
      subjectId: s2.id!, printShopId: shopId, kind: BatchKind.base, sheets: 10, copies: 100,
      sellPrice: 100, costPrice: 70, orderedAt: DateTime(2026, 12, 1),
    ));
    expect(store.allReceivedAtShop(shopId, s1.id!), isFalse);
    await store.setBatchStage(b1, BatchStage.delivered, when: DateTime(2026, 12, 2));
    expect(store.allReceivedAtShop(shopId, s1.id!), isTrue);
    expect(store.subjectsAtShopForTeacher(shopId, t1.id!).map((s) => s.id), [s1.id]);
    expect(store.subjectsAtShopForTeacher(shopId, t2.id!).map((s) => s.id), [s2.id]);

    await store.payShopForTeacher(shopId, t1.id!, 2000, DateTime(2026, 12, 3));
    var m1 = store.shopSummaryForTeacher(shopId, t1.id!);
    var m2 = store.shopSummaryForTeacher(shopId, t2.id!);
    expect(m1.cost, 35000);
    expect(m1.paid, 2000);
    expect(m1.due, 33000);
    expect(m1.state, PayState.partial);
    expect(m2.paid, 0, reason: 'another teacher is not touched');
    expect(m2.due, 70000);
    expect(m2.state, PayState.unpaid);
    expect(store.shopSummary(shopId).due, 103000);

    await store.payShopForTeacher(shopId, t1.id!, 33000, DateTime(2026, 12, 4));
    m1 = store.shopSummaryForTeacher(shopId, t1.id!);
    m2 = store.shopSummaryForTeacher(shopId, t2.id!);
    expect(m1.due, 0);
    expect(m1.state, PayState.paid);
    expect(m2.due, 70000);
    expect(store.subject(s1.id!)!.closed, isFalse, reason: 'teacher still owes their own bill');
    expect(store.payments.where((p) => p.party == PaymentParty.shop && p.subjectId == s2.id), isEmpty);
  });

  test('one teacher payment total is split over all their subjects oldest first', () async {
    final shopId = store.shops.first.id!;
    final t = await store.addTeacher('أ. محمود');
    final s1 = await store.addSubject(t.id!, 'فيزياء', '3 ثانوي');
    final s2 = await store.addSubject(t.id!, 'كيمياء', '3 ثانوي');
    await store.addBatch(Batch(
      subjectId: s1.id!, printShopId: shopId, kind: BatchKind.base, sheets: 10, copies: 10,
      sellPrice: 50, costPrice: 35, orderedAt: DateTime(2026, 12, 1),
    )); // 5,000
    await store.addBatch(Batch(
      subjectId: s2.id!, printShopId: shopId, kind: BatchKind.base, sheets: 10, copies: 10,
      sellPrice: 60, costPrice: 40, orderedAt: DateTime(2026, 12, 2),
    )); // 6,000
    expect(store.teacherOutstanding(t.id!), 11000);

    await store.payTeacher(t.id!, 8000, DateTime(2026, 12, 5), note: 'كاش');
    expect(store.summary(s1.id!).teacherDue, 0);
    expect(store.summary(s2.id!).teacherDue, 3000);
    expect(store.payments.where((p) => p.party == PaymentParty.teacher && p.subjectId == s1.id).single.amount, 5000);
    expect(store.payments.where((p) => p.party == PaymentParty.teacher && p.subjectId == s2.id).single.amount, 3000);
    expect(store.payments.every((p) => p.note == 'كاش'), isTrue);

    await store.payTeacher(t.id!, 3000, DateTime(2026, 12, 6));
    expect(store.teacherOutstanding(t.id!), 0);
    expect(store.teacherDue(t.id!), 0);

    // Anything above the total becomes credit on the last subject.
    await store.payTeacher(t.id!, 1000, DateTime(2026, 12, 7));
    expect(store.summary(s1.id!).teacherDue, 0);
    expect(store.summary(s2.id!).teacherDue, -1000);
    expect(store.teacherOutstanding(t.id!), 0);
  });

  test('a version 1 database gets the expenses table on open', () async {
    final path = inMemoryDatabasePath;
    final factory = databaseFactoryFfiNoIsolate;
    final dir = await factory.getDatabasesPath();
    final file = '$dir/v1_upgrade_test.db';
    await factory.deleteDatabase(file);
    final old = await factory.openDatabase(file, options: OpenDatabaseOptions(version: 1, onCreate: (db, v) async {
      await db.execute('CREATE TABLE subjects(id INTEGER PRIMARY KEY)');
    }));
    await old.close();
    final db = await AppDatabase.open(path: file, factory: factory);
    expect(await db.expenses(), isEmpty);
    await db.close();
    await factory.deleteDatabase(file);
    expect(path, isNotEmpty);
  });
}
