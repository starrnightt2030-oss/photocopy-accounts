// Plain data classes. Money fields are piasters (see core/money.dart).

DateTime? _date(Object? v) => v == null ? null : DateTime.fromMillisecondsSinceEpoch(v as int);
int? _ms(DateTime? d) => d?.millisecondsSinceEpoch;

class Teacher {
  final int? id;
  final String name;
  final String phone;
  final String notes;
  final DateTime createdAt;

  const Teacher({this.id, required this.name, this.phone = '', this.notes = '', required this.createdAt});

  Teacher copyWith({int? id, String? name, String? phone, String? notes}) =>
      Teacher(id: id ?? this.id, name: name ?? this.name, phone: phone ?? this.phone, notes: notes ?? this.notes, createdAt: createdAt);

  Map<String, Object?> toMap() => {'id': id, 'name': name, 'phone': phone, 'notes': notes, 'created_at': _ms(createdAt)};

  factory Teacher.fromMap(Map<String, Object?> m) => Teacher(
        id: m['id'] as int?,
        name: m['name'] as String,
        phone: (m['phone'] as String?) ?? '',
        notes: (m['notes'] as String?) ?? '',
        createdAt: _date(m['created_at'])!,
      );
}

class PrintShop {
  final int? id;
  final String name;
  final String phone;
  final DateTime createdAt;

  const PrintShop({this.id, required this.name, this.phone = '', required this.createdAt});

  PrintShop copyWith({int? id, String? name, String? phone}) =>
      PrintShop(id: id ?? this.id, name: name ?? this.name, phone: phone ?? this.phone, createdAt: createdAt);

  Map<String, Object?> toMap() => {'id': id, 'name': name, 'phone': phone, 'created_at': _ms(createdAt)};

  factory PrintShop.fromMap(Map<String, Object?> m) => PrintShop(
        id: m['id'] as int?,
        name: m['name'] as String,
        phone: (m['phone'] as String?) ?? '',
        createdAt: _date(m['created_at'])!,
      );
}

/// A subject a teacher orders notes for: name + grade (e.g. فيزياء · 3 ثانوي).
class Subject {
  final int? id;
  final int teacherId;
  final String name;
  final String grade;
  final String term;
  final String notes;
  final bool closed;
  final DateTime createdAt;
  final DateTime? closedAt;

  const Subject({
    this.id,
    required this.teacherId,
    required this.name,
    required this.grade,
    this.term = '',
    this.notes = '',
    this.closed = false,
    required this.createdAt,
    this.closedAt,
  });

  String get title => grade.isEmpty ? name : '$name · $grade';

  Subject copyWith({int? id, String? name, String? grade, String? term, String? notes, bool? closed, DateTime? closedAt, bool clearClosedAt = false}) => Subject(
        id: id ?? this.id,
        teacherId: teacherId,
        name: name ?? this.name,
        grade: grade ?? this.grade,
        term: term ?? this.term,
        notes: notes ?? this.notes,
        closed: closed ?? this.closed,
        createdAt: createdAt,
        closedAt: clearClosedAt ? null : (closedAt ?? this.closedAt),
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'teacher_id': teacherId,
        'name': name,
        'grade': grade,
        'term': term,
        'notes': notes,
        'closed': closed ? 1 : 0,
        'created_at': _ms(createdAt),
        'closed_at': _ms(closedAt),
      };

  factory Subject.fromMap(Map<String, Object?> m) => Subject(
        id: m['id'] as int?,
        teacherId: m['teacher_id'] as int,
        name: m['name'] as String,
        grade: (m['grade'] as String?) ?? '',
        term: (m['term'] as String?) ?? '',
        notes: (m['notes'] as String?) ?? '',
        closed: (m['closed'] as int? ?? 0) == 1,
        createdAt: _date(m['created_at'])!,
        closedAt: _date(m['closed_at']),
      );
}

enum BatchKind { base, extra }

/// Stages a print batch goes through, in order.
enum BatchStage { ordered, atShop, received, delivered }

const batchStageLabels = {
  BatchStage.ordered: 'اتطلبت',
  BatchStage.atShop: 'في المطبعة',
  BatchStage.received: 'استلمتها',
  BatchStage.delivered: 'اتسلمت للمدرس',
};

/// One print run for a subject: the original order or an extra (زيادة).
class Batch {
  final int? id;
  final int subjectId;
  final int printShopId;
  final BatchKind kind;
  final int sheets; // ورق المذكرة
  final int copies; // عدد النسخ
  final int sellPrice; // سعر الورقة للمدرس (piasters)
  final int costPrice; // تكلفة الورقة من المطبعة (piasters)
  final bool doubleSided;
  final DateTime orderedAt;
  final DateTime? atShopAt;
  final DateTime? receivedAt;
  final DateTime? deliveredAt;
  final String notes;

  const Batch({
    this.id,
    required this.subjectId,
    required this.printShopId,
    required this.kind,
    required this.sheets,
    required this.copies,
    required this.sellPrice,
    required this.costPrice,
    this.doubleSided = true,
    required this.orderedAt,
    this.atShopAt,
    this.receivedAt,
    this.deliveredAt,
    this.notes = '',
  });

  /// سعر النسخة للمدرس
  int get copyPrice => sheets * sellPrice;

  /// تكلفة النسخة عليك
  int get copyCost => sheets * costPrice;

  /// حساب المدرس لهذه الدفعة
  int get total => copyPrice * copies;

  /// حساب المطبعة لهذه الدفعة
  int get cost => copyCost * copies;

  int get profit => total - cost;

  BatchStage get stage {
    if (deliveredAt != null) return BatchStage.delivered;
    if (receivedAt != null) return BatchStage.received;
    if (atShopAt != null) return BatchStage.atShop;
    return BatchStage.ordered;
  }

  DateTime? dateOf(BatchStage s) => switch (s) {
        BatchStage.ordered => orderedAt,
        BatchStage.atShop => atShopAt,
        BatchStage.received => receivedAt,
        BatchStage.delivered => deliveredAt,
      };

  /// Moves the batch to [s], filling any skipped earlier stages with [when].
  Batch advanceTo(BatchStage s, DateTime when) => copyWith(
        atShopAt: s.index >= BatchStage.atShop.index ? (atShopAt ?? when) : null,
        receivedAt: s.index >= BatchStage.received.index ? (receivedAt ?? when) : null,
        deliveredAt: s.index >= BatchStage.delivered.index ? (deliveredAt ?? when) : null,
        resetStages: true,
      );

  Batch copyWith({
    int? id,
    int? printShopId,
    BatchKind? kind,
    int? sheets,
    int? copies,
    int? sellPrice,
    int? costPrice,
    bool? doubleSided,
    DateTime? orderedAt,
    DateTime? atShopAt,
    DateTime? receivedAt,
    DateTime? deliveredAt,
    String? notes,
    bool resetStages = false,
  }) =>
      Batch(
        id: id ?? this.id,
        subjectId: subjectId,
        printShopId: printShopId ?? this.printShopId,
        kind: kind ?? this.kind,
        sheets: sheets ?? this.sheets,
        copies: copies ?? this.copies,
        sellPrice: sellPrice ?? this.sellPrice,
        costPrice: costPrice ?? this.costPrice,
        doubleSided: doubleSided ?? this.doubleSided,
        orderedAt: orderedAt ?? this.orderedAt,
        atShopAt: resetStages ? atShopAt : (atShopAt ?? this.atShopAt),
        receivedAt: resetStages ? receivedAt : (receivedAt ?? this.receivedAt),
        deliveredAt: resetStages ? deliveredAt : (deliveredAt ?? this.deliveredAt),
        notes: notes ?? this.notes,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'subject_id': subjectId,
        'print_shop_id': printShopId,
        'kind': kind.name,
        'sheets': sheets,
        'copies': copies,
        'sell_price': sellPrice,
        'cost_price': costPrice,
        'double_sided': doubleSided ? 1 : 0,
        'ordered_at': _ms(orderedAt),
        'at_shop_at': _ms(atShopAt),
        'received_at': _ms(receivedAt),
        'delivered_at': _ms(deliveredAt),
        'notes': notes,
      };

  factory Batch.fromMap(Map<String, Object?> m) => Batch(
        id: m['id'] as int?,
        subjectId: m['subject_id'] as int,
        printShopId: m['print_shop_id'] as int,
        kind: BatchKind.values.byName(m['kind'] as String),
        sheets: m['sheets'] as int,
        copies: m['copies'] as int,
        sellPrice: m['sell_price'] as int,
        costPrice: m['cost_price'] as int,
        doubleSided: (m['double_sided'] as int? ?? 1) == 1,
        orderedAt: _date(m['ordered_at'])!,
        atShopAt: _date(m['at_shop_at']),
        receivedAt: _date(m['received_at']),
        deliveredAt: _date(m['delivered_at']),
        notes: (m['notes'] as String?) ?? '',
      );
}

/// Who the money moved with: a teacher paying you, or you paying a print shop.
enum PaymentParty { teacher, shop }

class Payment {
  final int? id;
  final PaymentParty party;
  final int subjectId;
  final int? printShopId; // set when party == shop
  final int amount; // piasters, always positive
  final DateTime date;
  final String note;

  const Payment({
    this.id,
    required this.party,
    required this.subjectId,
    this.printShopId,
    required this.amount,
    required this.date,
    this.note = '',
  });

  Payment copyWith({int? id, int? amount, DateTime? date, String? note}) => Payment(
        id: id ?? this.id,
        party: party,
        subjectId: subjectId,
        printShopId: printShopId,
        amount: amount ?? this.amount,
        date: date ?? this.date,
        note: note ?? this.note,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'party': party.name,
        'subject_id': subjectId,
        'print_shop_id': printShopId,
        'amount': amount,
        'date': _ms(date),
        'note': note,
      };

  factory Payment.fromMap(Map<String, Object?> m) => Payment(
        id: m['id'] as int?,
        party: PaymentParty.values.byName(m['party'] as String),
        subjectId: m['subject_id'] as int,
        printShopId: m['print_shop_id'] as int?,
        amount: m['amount'] as int,
        date: _date(m['date'])!,
        note: (m['note'] as String?) ?? '',
      );
}

enum NoticeType { overdueTeacher, lateAtShop, subjectClosed, backup, payment }

class AppNotice {
  final int? id;
  final NoticeType type;
  final String title;
  final String body;
  final DateTime createdAt;
  final bool read;

  /// Stable key so the same alert is not added twice.
  final String key;
  final int? subjectId;

  const AppNotice({
    this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.createdAt,
    this.read = false,
    required this.key,
    this.subjectId,
  });

  AppNotice copyWith({bool? read}) => AppNotice(
        id: id,
        type: type,
        title: title,
        body: body,
        createdAt: createdAt,
        read: read ?? this.read,
        key: key,
        subjectId: subjectId,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'type': type.name,
        'title': title,
        'body': body,
        'created_at': _ms(createdAt),
        'read': read ? 1 : 0,
        'key': key,
        'subject_id': subjectId,
      };

  factory AppNotice.fromMap(Map<String, Object?> m) => AppNotice(
        id: m['id'] as int?,
        type: NoticeType.values.byName(m['type'] as String),
        title: m['title'] as String,
        body: m['body'] as String,
        createdAt: _date(m['created_at'])!,
        read: (m['read'] as int? ?? 0) == 1,
        key: m['key'] as String,
        subjectId: m['subject_id'] as int?,
      );
}

/// Money spent that is not a print shop cost, e.g. transport (مصاريف نقل).
/// It comes off profit. [subjectId] is optional: a trip can serve one subject
/// or several.
class Expense {
  final int? id;
  final DateTime date;
  final int amount; // piasters
  final String note;
  final int? subjectId;

  const Expense({this.id, required this.date, required this.amount, this.note = '', this.subjectId});

  Expense copyWith({int? id, DateTime? date, int? amount, String? note, int? subjectId, bool clearSubject = false}) => Expense(
        id: id ?? this.id,
        date: date ?? this.date,
        amount: amount ?? this.amount,
        note: note ?? this.note,
        subjectId: clearSubject ? null : (subjectId ?? this.subjectId),
      );

  Map<String, Object?> toMap() => {'id': id, 'date': _ms(date), 'amount': amount, 'note': note, 'subject_id': subjectId};

  factory Expense.fromMap(Map<String, Object?> m) => Expense(
        id: m['id'] as int?,
        date: _date(m['date'])!,
        amount: m['amount'] as int,
        note: (m['note'] as String?) ?? '',
        subjectId: m['subject_id'] as int?,
      );
}
