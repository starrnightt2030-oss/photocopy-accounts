import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/money.dart';
import 'calc.dart';
import 'database.dart';
import 'models.dart';

class ShopSummary {
  final int cost;
  final int paid;
  final int copies;
  const ShopSummary(this.cost, this.paid, this.copies);
  int get due => cost - paid;
  PayState get state => payState(total: cost, paid: paid);
  bool get settled => due <= 0;
}

class DashboardStats {
  final int teacherDue;
  final int teachersOwing;
  final int shopDue;
  final int monthProfit;
  final int monthCopies;
  final int prevMonthCopies;
  final int openSubjects;
  const DashboardStats({
    required this.teacherDue,
    required this.teachersOwing,
    required this.shopDue,
    required this.monthProfit,
    required this.monthCopies,
    required this.prevMonthCopies,
    required this.openSubjects,
  });
}

/// In-memory view of the whole database plus every write the app makes.
/// Data for one shop is small (hundreds of rows), so we keep it all loaded
/// and recompute summaries instantly.
class AppStore extends ChangeNotifier {
  AppDatabase _db;
  AppStore(this._db);

  /// Called after every change so the backup service can upload.
  VoidCallback? onDataChanged;

  /// Called with notices that are new (for phone notifications / sounds).
  void Function(List<AppNotice>)? onNewNotices;

  List<Teacher> teachers = [];
  List<PrintShop> shops = [];
  List<Subject> subjects = [];
  List<Batch> batches = [];
  List<Payment> payments = [];
  List<AppNotice> notices = [];
  List<Expense> expenses = [];

  final Map<int, SubjectSummary> _summaryCache = {};

  AppDatabase get database => _db;

  Future<void> load() async {
    teachers = await _db.teachers();
    shops = await _db.printShops();
    if (shops.isEmpty) {
      final id = await _db.insertPrintShop(PrintShop(name: 'المطبعة', createdAt: DateTime.now()));
      shops = [PrintShop(id: id, name: 'المطبعة', createdAt: DateTime.now())];
    }
    subjects = await _db.subjects();
    batches = await _db.batches();
    payments = await _db.payments();
    notices = await _db.notices();
    expenses = await _db.expenses();
    _summaryCache.clear();
    notifyListeners();
  }

  /// Swap in a different database file (after restoring a backup).
  Future<void> reopen(AppDatabase db) async {
    _db = db;
    await load();
  }

  /// Erases all data and starts fresh with the default shop.
  Future<void> resetAll() async {
    await _db.wipeAll();
    await load();
    onDataChanged?.call();
  }

  Future<void> _changed() async {
    _summaryCache.clear();
    notifyListeners();
    onDataChanged?.call();
  }

  // ---- lookups ------------------------------------------------------------

  Teacher? teacher(int id) => teachers.where((t) => t.id == id).firstOrNull;
  PrintShop? shop(int id) => shops.where((s) => s.id == id).firstOrNull;
  Subject? subject(int id) => subjects.where((s) => s.id == id).firstOrNull;
  Batch? batch(int id) => batches.where((b) => b.id == id).firstOrNull;

  List<Subject> subjectsOf(int teacherId) => subjects.where((s) => s.teacherId == teacherId).toList();
  List<Batch> batchesOf(int subjectId) => batches.where((b) => b.subjectId == subjectId).toList();
  List<Payment> paymentsOf(int subjectId, [PaymentParty? party]) =>
      payments.where((p) => p.subjectId == subjectId && (party == null || p.party == party)).toList();

  SubjectSummary summary(int subjectId) =>
      _summaryCache[subjectId] ??= SubjectSummary.of(batchesOf(subjectId), paymentsOf(subjectId));

  int teacherDue(int teacherId) =>
      subjectsOf(teacherId).fold(0, (a, s) => a + summary(s.id!).teacherDue);

  /// Total a teacher still owes across all subjects (credit on one subject
  /// does not hide what is still due on another).
  int teacherOutstanding(int teacherId) => subjectsOf(teacherId).fold(0, (a, s) {
        final due = summary(s.id!).teacherDue;
        return a + (due > 0 ? due : 0);
      });

  int teacherCopies(int teacherId) => subjectsOf(teacherId).fold(0, (a, s) => a + summary(s.id!).copies);

  ShopSummary shopSummary(int shopId, {Set<int>? subjectIds}) {
    var cost = 0, copies = 0, paid = 0;
    for (final b in batches) {
      if (b.printShopId != shopId) continue;
      if (subjectIds != null && !subjectIds.contains(b.subjectId)) continue;
      cost += b.cost;
      copies += b.copies;
    }
    for (final p in payments) {
      if (p.party != PaymentParty.shop || p.printShopId != shopId) continue;
      if (subjectIds != null && !subjectIds.contains(p.subjectId)) continue;
      paid += p.amount;
    }
    return ShopSummary(cost, paid, copies);
  }

  /// Total paper sheets printed for a subject (sheets per copy × copies).
  int subjectPrintedSheets(int subjectId) =>
      batches.where((b) => b.subjectId == subjectId).fold(0, (a, b) => a + b.sheets * b.copies);

  /// Subjects that have batches printed at [shopId].
  List<Subject> subjectsAtShop(int shopId) {
    final ids = batches.where((b) => b.printShopId == shopId).map((b) => b.subjectId).toSet();
    return subjects.where((s) => ids.contains(s.id)).toList();
  }

  /// Subjects of one teacher that have batches printed at [shopId].
  List<Subject> subjectsAtShopForTeacher(int shopId, int teacherId) =>
      subjectsAtShop(shopId).where((s) => s.teacherId == teacherId).toList();

  /// One teacher's whole account with one print shop, separate from other teachers.
  ShopSummary shopSummaryForTeacher(int shopId, int teacherId) =>
      shopSummary(shopId, subjectIds: {for (final s in subjectsAtShopForTeacher(shopId, teacherId)) s.id!});

  /// Whether every batch of [subjectId] sent to [shopId] has been received.
  bool allReceivedAtShop(int shopId, int subjectId) {
    final list = batches.where((b) => b.printShopId == shopId && b.subjectId == subjectId).toList();
    return list.isNotEmpty && list.every((b) => b.stage.index >= BatchStage.received.index);
  }

  /// Batches sent to the shop and not yet received.
  List<Batch> pendingAtShop(int shopId) =>
      batches.where((b) => b.printShopId == shopId && b.stage.index < BatchStage.received.index).toList();

  /// Batches received from the shop but not yet delivered to the teacher.
  List<Batch> awaitingDelivery() => batches.where((b) => b.stage == BatchStage.received).toList();

  /// Display number for an extra batch (1 = first extra).
  int extraNumber(Batch b) {
    final list = batchesOf(b.subjectId).where((x) => x.kind == BatchKind.extra).toList()
      ..sort((a, c) => a.orderedAt.compareTo(c.orderedAt));
    return list.indexWhere((x) => x.id == b.id) + 1;
  }

  String batchLabel(Batch b) => batchTitle(b, b.kind == BatchKind.extra ? extraNumber(b) : 0);

  DashboardStats dashboard(DateTime now) {
    var tDue = 0, owing = <int>{}, open = 0;
    for (final s in subjects) {
      final sum = summary(s.id!);
      if (sum.teacherDue > 0) {
        tDue += sum.teacherDue;
        owing.add(s.teacherId);
      }
      if (!s.closed) open++;
    }
    var sDue = 0;
    for (final sh in shops) {
      final d = shopSummary(sh.id!).due;
      if (d > 0) sDue += d;
    }
    var mProfit = 0, mCopies = 0, pCopies = 0;
    final prev = DateTime(now.year, now.month - 1);
    for (final b in batches) {
      if (b.orderedAt.year == now.year && b.orderedAt.month == now.month) {
        mProfit += b.profit;
        mCopies += b.copies;
      } else if (b.orderedAt.year == prev.year && b.orderedAt.month == prev.month) {
        pCopies += b.copies;
      }
    }
    return DashboardStats(
      teacherDue: tDue,
      teachersOwing: owing.length,
      shopDue: sDue,
      monthProfit: mProfit - expensesTotal(month: now),
      monthCopies: mCopies,
      prevMonthCopies: pCopies,
      openSubjects: open,
    );
  }

  /// Profit for the last [count] months, oldest first: (month start, profit).
  List<(DateTime, int)> profitLastMonths(DateTime now, {int count = 6}) {
    final byMonth = profitByMonth(batches);
    return [
      for (var i = count - 1; i >= 0; i--)
        () {
          final m = DateTime(now.year, now.month - i);
          return (m, (byMonth[m.year * 100 + m.month] ?? 0) - expensesTotal(month: m));
        }(),
    ];
  }

  /// Profit per subject for batches ordered in the given month, highest first.
  List<(Subject, int)> profitBySubject(DateTime month) {
    final map = <int, int>{};
    for (final b in batches) {
      if (b.orderedAt.year == month.year && b.orderedAt.month == month.month) {
        map[b.subjectId] = (map[b.subjectId] ?? 0) + b.profit;
      }
    }
    final list = [
      for (final e in map.entries)
        if (subject(e.key) != null) (subject(e.key)!, e.value),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    return list;
  }

  // ---- expenses (مصاريف نقل) -----------------------------------------------

  bool _inMonth(DateTime d, DateTime m) => d.year == m.year && d.month == m.month;

  /// Expenses in a month, or all of them when [month] is null.
  int expensesTotal({DateTime? month}) =>
      expenses.where((e) => month == null || _inMonth(e.date, month)).fold(0, (a, e) => a + e.amount);

  /// Expenses tied to one subject.
  int expensesOf(int subjectId) => expenses.where((e) => e.subjectId == subjectId).fold(0, (a, e) => a + e.amount);

  /// Profit after expenses, in a month or overall.
  int netProfit({DateTime? month}) =>
      batches.where((b) => month == null || _inMonth(b.orderedAt, month)).fold(0, (a, b) => a + b.profit) - expensesTotal(month: month);

  Future<Expense> addExpense(Expense e) async {
    final id = await _db.insertExpense(e);
    final saved = e.copyWith(id: id);
    expenses = [...expenses, saved]..sort((a, b) => a.date.compareTo(b.date));
    await _changed();
    return saved;
  }

  Future<void> updateExpense(Expense e) async {
    await _db.updateExpense(e);
    expenses = [for (final x in expenses) x.id == e.id ? e : x]..sort((a, b) => a.date.compareTo(b.date));
    await _changed();
  }

  Future<void> deleteExpense(Expense e) async {
    await _db.deleteExpense(e.id!);
    expenses = expenses.where((x) => x.id != e.id).toList();
    await _changed();
  }

  /// When the teacher's oldest unpaid charge on this subject was made.
  DateTime? teacherOwesSince(int subjectId) {
    final s = summary(subjectId);
    if (s.teacherDue <= 0) return null;
    return oldestUnpaidSince(
      [for (final b in batchesOf(subjectId)) (date: b.deliveredAt ?? b.orderedAt, amount: b.total)],
      s.teacherPaid,
    );
  }

  // ---- writes -------------------------------------------------------------

  Future<Teacher> addTeacher(String name, {String phone = '', String notes = ''}) async {
    final t = Teacher(name: name.trim(), phone: phone.trim(), notes: notes.trim(), createdAt: DateTime.now());
    final id = await _db.insertTeacher(t);
    final saved = t.copyWith(id: id);
    teachers = [...teachers, saved]..sort((a, b) => a.name.compareTo(b.name));
    await _changed();
    return saved;
  }

  Future<void> updateTeacher(Teacher t) async {
    await _db.updateTeacher(t);
    teachers = [for (final x in teachers) x.id == t.id ? t : x];
    await _changed();
  }

  Future<void> deleteTeacher(int id) async {
    await _db.deleteTeacher(id);
    await load();
    onDataChanged?.call();
  }

  Future<PrintShop> addShop(String name, {String phone = ''}) async {
    final s = PrintShop(name: name.trim(), phone: phone.trim(), createdAt: DateTime.now());
    final id = await _db.insertPrintShop(s);
    final saved = s.copyWith(id: id);
    shops = [...shops, saved];
    await _changed();
    return saved;
  }

  Future<void> updateShop(PrintShop s) async {
    await _db.updatePrintShop(s);
    shops = [for (final x in shops) x.id == s.id ? s : x];
    await _changed();
  }

  Future<Subject> addSubject(int teacherId, String name, String grade, {String term = '', String notes = ''}) async {
    final s = Subject(teacherId: teacherId, name: name.trim(), grade: grade.trim(), term: term.trim(), notes: notes.trim(), createdAt: DateTime.now());
    final id = await _db.insertSubject(s);
    final saved = s.copyWith(id: id);
    subjects = [...subjects, saved];
    await _changed();
    return saved;
  }

  Future<void> updateSubject(Subject s) async {
    await _db.updateSubject(s);
    subjects = [for (final x in subjects) x.id == s.id ? s : x];
    await _changed();
  }

  Future<void> deleteSubject(int id) async {
    await _db.deleteSubject(id);
    await load();
    onDataChanged?.call();
  }

  Future<Batch> addBatch(Batch b) async {
    final id = await _db.insertBatch(b);
    final saved = b.copyWith(id: id);
    batches = [...batches, saved]..sort((a, c) => a.orderedAt.compareTo(c.orderedAt));
    _summaryCache.remove(b.subjectId);
    await _syncClosed(b.subjectId);
    await _changed();
    return saved;
  }

  Future<void> updateBatch(Batch b) async {
    await _db.updateBatch(b);
    batches = [for (final x in batches) x.id == b.id ? b : x];
    _summaryCache.remove(b.subjectId);
    await _syncClosed(b.subjectId);
    await _changed();
  }

  Future<void> setBatchStage(Batch b, BatchStage stage, {DateTime? when}) =>
      updateBatch(b.advanceTo(stage, when ?? DateTime.now()));

  Future<void> deleteBatch(Batch b) async {
    await _db.deleteBatch(b.id!);
    batches = batches.where((x) => x.id != b.id).toList();
    _summaryCache.remove(b.subjectId);
    await _syncClosed(b.subjectId);
    await _changed();
  }

  Future<Payment> addPayment(Payment p) async {
    final id = await _db.insertPayment(p);
    final saved = p.copyWith(id: id);
    payments = [...payments, saved]..sort((a, b) => a.date.compareTo(b.date));
    _summaryCache.remove(p.subjectId);
    await _syncClosed(p.subjectId);
    await _changed();
    return saved;
  }

  Future<void> updatePayment(Payment p) async {
    await _db.updatePayment(p);
    payments = [for (final x in payments) x.id == p.id ? p : x];
    _summaryCache.remove(p.subjectId);
    await _syncClosed(p.subjectId);
    await _changed();
  }

  Future<void> deletePayment(Payment p) async {
    await _db.deletePayment(p.id!);
    payments = payments.where((x) => x.id != p.id).toList();
    _summaryCache.remove(p.subjectId);
    await _syncClosed(p.subjectId);
    await _changed();
  }

  /// Records money received from a teacher. One total amount is spread over
  /// all of that teacher's subjects that still have a balance, oldest subject
  /// first, so a teacher with several subjects can pay them all together.
  Future<void> payTeacher(int teacherId, int amount, DateTime date, {String note = ''}) async {
    final subs = subjectsOf(teacherId)
      ..sort((a, b) {
        final c = a.createdAt.compareTo(b.createdAt);
        return c != 0 ? c : (a.id ?? 0).compareTo(b.id ?? 0);
      });
    final dues = <({int subjectId, int due})>[
      for (final s in subs) (subjectId: s.id!, due: summary(s.id!).teacherDue),
    ];
    final alloc = spreadPayment(amount, dues);
    for (final e in alloc.entries) {
      if (e.value <= 0) continue;
      await addPayment(Payment(party: PaymentParty.teacher, subjectId: e.key, amount: e.value, date: date, note: note));
    }
  }

  /// Pays a shop for several subjects at once, oldest subject first.
  Future<void> payShop(int shopId, int amount, DateTime date, {String note = ''}) async {
    final subs = subjectsAtShop(shopId)
      ..sort((a, b) {
        final c = a.createdAt.compareTo(b.createdAt);
        return c != 0 ? c : (a.id ?? 0).compareTo(b.id ?? 0);
      });
    await _payShopSubjects(shopId, subs, amount, date, note: note);
  }

  /// Pays the shop for one teacher only. The amount is spent on that
  /// teacher's subjects at this shop, oldest first, so every teacher keeps
  /// a separate account with the shop.
  Future<void> payShopForTeacher(int shopId, int teacherId, int amount, DateTime date, {String note = ''}) async {
    final subs = subjectsAtShopForTeacher(shopId, teacherId)
      ..sort((a, b) {
        final c = a.createdAt.compareTo(b.createdAt);
        return c != 0 ? c : (a.id ?? 0).compareTo(b.id ?? 0);
      });
    await _payShopSubjects(shopId, subs, amount, date, note: note);
  }

  Future<void> _payShopSubjects(int shopId, List<Subject> subs, int amount, DateTime date, {String note = ''}) async {
    final dues = <({int subjectId, int due})>[];
    for (final s in subs) {
      dues.add((subjectId: s.id!, due: shopSummary(shopId, subjectIds: {s.id!}).due));
    }
    final alloc = spreadPayment(amount, dues);
    for (final e in alloc.entries) {
      if (e.value <= 0) continue;
      await addPayment(Payment(party: PaymentParty.shop, subjectId: e.key, printShopId: shopId, amount: e.value, date: date, note: note));
    }
  }

  /// Closes a subject when both accounts are zero and everything is delivered,
  /// and reopens it when a new extra or a change makes it unsettled again.
  Future<void> _syncClosed(int subjectId) async {
    final s = subject(subjectId);
    if (s == null) return;
    final settled = summary(subjectId).settled;
    if (settled && !s.closed) {
      final closed = s.copyWith(closed: true, closedAt: DateTime.now());
      await _db.updateSubject(closed);
      subjects = [for (final x in subjects) x.id == s.id ? closed : x];
      final t = teacher(s.teacherId);
      await _addNotices([
        AppNotice(
          type: NoticeType.subjectClosed,
          title: 'مادة اتقفلت',
          body: '${s.title}${t == null ? '' : '، ${t.name}'}: حساب المدرس والمطبعة بقوا صفر. المكسب ${Money.format(summary(subjectId).profit)} ج.م.',
          createdAt: DateTime.now(),
          key: 'closed:$subjectId:${DateTime.now().millisecondsSinceEpoch}',
          subjectId: subjectId,
        ),
      ]);
    } else if (!settled && s.closed) {
      final reopened = s.copyWith(closed: false, clearClosedAt: true);
      await _db.updateSubject(reopened);
      subjects = [for (final x in subjects) x.id == s.id ? reopened : x];
    }
  }

  // ---- notices ------------------------------------------------------------

  int get unreadNotices => notices.where((n) => !n.read).length;

  Future<void> _addNotices(List<AppNotice> list) async {
    final fresh = <AppNotice>[];
    for (final n in list) {
      if (notices.any((x) => x.key == n.key)) continue;
      final existing = await _db.db.query('notices', where: 'key = ?', whereArgs: [n.key], limit: 1);
      if (existing.isNotEmpty) continue;
      final id = await _db.insertNoticeIfNew(n);
      if (id == null) continue;
      fresh.add(AppNotice.fromMap({...n.toMap(), 'id': id}));
    }
    if (fresh.isEmpty) return;
    notices = [...fresh, ...notices];
    onNewNotices?.call(fresh);
  }

  Future<void> addNotice(AppNotice n) async {
    await _addNotices([n]);
    notifyListeners();
  }

  Future<void> markAllRead() async {
    await _db.markAllNoticesRead();
    notices = [for (final n in notices) n.copyWith(read: true)];
    notifyListeners();
  }

  Future<void> markRead(AppNotice n) async {
    if (n.read || n.id == null) return;
    await _db.markNoticeRead(n.id!);
    notices = [for (final x in notices) x.id == n.id ? x.copyWith(read: true) : x];
    notifyListeners();
  }

  /// Looks for late teacher payments and batches stuck at the print shop.
  Future<void> checkAlerts({required DateTime now, required int overdueDays, required int shopLateDays}) async {
    final list = <AppNotice>[];
    for (final s in subjects) {
      final since = teacherOwesSince(s.id!);
      if (since == null) continue;
      final days = now.difference(since).inDays;
      if (days < overdueDays) continue;
      final t = teacher(s.teacherId);
      final due = summary(s.id!).teacherDue;
      list.add(AppNotice(
        type: NoticeType.overdueTeacher,
        title: 'فلوس متأخرة',
        body: '${t?.name ?? ''} عليه ${Money.format(due)} ج.م لمادة ${s.title} من $days يوم.',
        createdAt: now,
        // One alert per subject per week of delay, so it repeats but does not spam.
        key: 'overdue:${s.id}:${since.millisecondsSinceEpoch}:${days ~/ 7}',
        subjectId: s.id,
      ));
    }
    for (final b in batches) {
      if (b.stage.index >= BatchStage.received.index) continue;
      final sentAt = b.atShopAt ?? b.orderedAt;
      final days = now.difference(sentAt).inDays;
      if (days < shopLateDays) continue;
      final s = subject(b.subjectId);
      list.add(AppNotice(
        type: NoticeType.lateAtShop,
        title: 'أوردر متأخر في المطبعة',
        body: '${batchLabel(b)} ${s?.title ?? ''} (${b.copies} نسخة) في ${shop(b.printShopId)?.name ?? 'المطبعة'} من $days يوم.',
        createdAt: now,
        key: 'late:${b.id}:${days ~/ 3}',
        subjectId: b.subjectId,
      ));
    }
    await _addNotices(list);
    notifyListeners();
  }
}
