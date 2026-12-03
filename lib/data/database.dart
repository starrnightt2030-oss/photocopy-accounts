import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart' hide Batch;

import 'models.dart';

/// SQLite storage. One file on the phone, backed up to Google Drive.
class AppDatabase {
  static const fileName = 'photocopy_accounts.db';
  static const version = 2;

  final Database db;
  AppDatabase._(this.db);

  static Future<String> defaultPath() async => p.join(await getDatabasesPath(), fileName);

  static Future<AppDatabase> open({String? path, DatabaseFactory? factory}) async {
    final f = factory ?? databaseFactory;
    final db = await f.openDatabase(
      path ?? await defaultPath(),
      options: OpenDatabaseOptions(
        version: version,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, v) async {
          await _create(db);
          await _createExpenses(db);
        },
        onUpgrade: (db, from, to) async {
          if (from < 2) await _createExpenses(db);
        },
      ),
    );
    return AppDatabase._(db);
  }

  static Future<void> _create(Database db) async {
    final b = db.batch();
    b.execute('''CREATE TABLE teachers(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL, phone TEXT NOT NULL DEFAULT '', notes TEXT NOT NULL DEFAULT '',
      created_at INTEGER NOT NULL)''');
    b.execute('''CREATE TABLE print_shops(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL, phone TEXT NOT NULL DEFAULT '', created_at INTEGER NOT NULL)''');
    b.execute('''CREATE TABLE subjects(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      teacher_id INTEGER NOT NULL REFERENCES teachers(id) ON DELETE CASCADE,
      name TEXT NOT NULL, grade TEXT NOT NULL DEFAULT '', term TEXT NOT NULL DEFAULT '',
      notes TEXT NOT NULL DEFAULT '', closed INTEGER NOT NULL DEFAULT 0,
      created_at INTEGER NOT NULL, closed_at INTEGER)''');
    b.execute('''CREATE TABLE batches(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      subject_id INTEGER NOT NULL REFERENCES subjects(id) ON DELETE CASCADE,
      print_shop_id INTEGER NOT NULL REFERENCES print_shops(id),
      kind TEXT NOT NULL, sheets INTEGER NOT NULL, copies INTEGER NOT NULL,
      sell_price INTEGER NOT NULL, cost_price INTEGER NOT NULL, double_sided INTEGER NOT NULL DEFAULT 1,
      ordered_at INTEGER NOT NULL, at_shop_at INTEGER, received_at INTEGER, delivered_at INTEGER,
      notes TEXT NOT NULL DEFAULT '')''');
    b.execute('''CREATE TABLE payments(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      party TEXT NOT NULL,
      subject_id INTEGER NOT NULL REFERENCES subjects(id) ON DELETE CASCADE,
      print_shop_id INTEGER REFERENCES print_shops(id),
      amount INTEGER NOT NULL, date INTEGER NOT NULL, note TEXT NOT NULL DEFAULT '')''');
    b.execute('''CREATE TABLE notices(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      type TEXT NOT NULL, title TEXT NOT NULL, body TEXT NOT NULL,
      created_at INTEGER NOT NULL, read INTEGER NOT NULL DEFAULT 0,
      key TEXT NOT NULL UNIQUE, subject_id INTEGER)''');
    b.execute('CREATE INDEX idx_subjects_teacher ON subjects(teacher_id)');
    b.execute('CREATE INDEX idx_batches_subject ON batches(subject_id)');
    b.execute('CREATE INDEX idx_payments_subject ON payments(subject_id)');
    await b.commit(noResult: true);
  }

  static Future<void> _createExpenses(Database db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS expenses(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      date INTEGER NOT NULL, amount INTEGER NOT NULL, note TEXT NOT NULL DEFAULT '',
      subject_id INTEGER REFERENCES subjects(id) ON DELETE SET NULL)''');
  }

  Future<void> close() => db.close();

  /// Deletes every record (used by "تصفير البرنامج").
  Future<void> wipeAll() => db.transaction((t) async {
        for (final table in ['expenses', 'payments', 'batches', 'subjects', 'teachers', 'print_shops', 'notices']) {
          await t.delete(table);
        }
      });

  // ---- generic helpers -------------------------------------------------

  Future<int> _insert(String table, Map<String, Object?> map) {
    final m = Map.of(map)..remove('id');
    return db.insert(table, m);
  }

  Future<void> _update(String table, int id, Map<String, Object?> map) =>
      db.update(table, Map.of(map)..remove('id'), where: 'id = ?', whereArgs: [id]);

  Future<void> _delete(String table, int id) => db.delete(table, where: 'id = ?', whereArgs: [id]);

  // ---- teachers ----------------------------------------------------------
  Future<List<Teacher>> teachers() async => (await db.query('teachers', orderBy: 'name')).map(Teacher.fromMap).toList();
  Future<int> insertTeacher(Teacher t) => _insert('teachers', t.toMap());
  Future<void> updateTeacher(Teacher t) => _update('teachers', t.id!, t.toMap());
  Future<void> deleteTeacher(int id) => _delete('teachers', id);

  // ---- print shops -------------------------------------------------------
  Future<List<PrintShop>> printShops() async => (await db.query('print_shops', orderBy: 'id')).map(PrintShop.fromMap).toList();
  Future<int> insertPrintShop(PrintShop s) => _insert('print_shops', s.toMap());
  Future<void> updatePrintShop(PrintShop s) => _update('print_shops', s.id!, s.toMap());

  // ---- subjects ----------------------------------------------------------
  Future<List<Subject>> subjects() async => (await db.query('subjects', orderBy: 'created_at')).map(Subject.fromMap).toList();
  Future<int> insertSubject(Subject s) => _insert('subjects', s.toMap());
  Future<void> updateSubject(Subject s) => _update('subjects', s.id!, s.toMap());
  Future<void> deleteSubject(int id) => _delete('subjects', id);

  // ---- batches -----------------------------------------------------------
  Future<List<Batch>> batches() async => (await db.query('batches', orderBy: 'ordered_at')).map(Batch.fromMap).toList();
  Future<int> insertBatch(Batch b) => _insert('batches', b.toMap());
  Future<void> updateBatch(Batch b) => _update('batches', b.id!, b.toMap());
  Future<void> deleteBatch(int id) => _delete('batches', id);

  // ---- payments ----------------------------------------------------------
  Future<List<Payment>> payments() async => (await db.query('payments', orderBy: 'date')).map(Payment.fromMap).toList();
  Future<int> insertPayment(Payment p) => _insert('payments', p.toMap());
  Future<void> updatePayment(Payment p) => _update('payments', p.id!, p.toMap());
  Future<void> deletePayment(int id) => _delete('payments', id);

  // ---- notices -----------------------------------------------------------
  Future<List<AppNotice>> notices() async =>
      (await db.query('notices', orderBy: 'created_at DESC', limit: 300)).map(AppNotice.fromMap).toList();

  /// Inserts unless a notice with the same key exists. Returns the new id or null.
  Future<int?> insertNoticeIfNew(AppNotice n) async {
    final id = await db.insert('notices', Map.of(n.toMap())..remove('id'), conflictAlgorithm: ConflictAlgorithm.ignore);
    return id == 0 ? null : id;
  }

  Future<List<Expense>> expenses() async => (await db.query('expenses', orderBy: 'date')).map(Expense.fromMap).toList();
  Future<int> insertExpense(Expense e) => _insert('expenses', e.toMap());
  Future<void> updateExpense(Expense e) => _update('expenses', e.id!, e.toMap());
  Future<void> deleteExpense(int id) => _delete('expenses', id);

  Future<void> markAllNoticesRead() => db.update('notices', {'read': 1});
  Future<void> markNoticeRead(int id) => db.update('notices', {'read': 1}, where: 'id = ?', whereArgs: [id]);
}
