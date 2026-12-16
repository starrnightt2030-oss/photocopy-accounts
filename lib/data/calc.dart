import 'models.dart';

/// Pure accounting math. Everything here is deterministic and unit-tested;
/// screens only display what these functions return.

class SubjectSummary {
  final int copies;
  final int billed; // حساب المدرس
  final int cost; // حساب المطبعة
  final int teacherPaid;
  final int shopPaid;
  final bool allDelivered;
  final int batchCount;

  const SubjectSummary({
    required this.copies,
    required this.billed,
    required this.cost,
    required this.teacherPaid,
    required this.shopPaid,
    required this.allDelivered,
    required this.batchCount,
  });

  int get profit => billed - cost;
  int get teacherDue => billed - teacherPaid; // الباقي على المدرس (سالب = دافع زيادة)
  int get shopDue => cost - shopPaid; // الباقي للمطبعة

  /// المادة تتقفل لما كل الدفعات تتسلم والحسابين يبقوا صفر.
  bool get settled => batchCount > 0 && allDelivered && teacherDue <= 0 && shopDue <= 0;

  static SubjectSummary of(Iterable<Batch> batches, Iterable<Payment> payments) {
    var copies = 0, billed = 0, cost = 0, tPaid = 0, sPaid = 0, count = 0;
    var delivered = true;
    for (final b in batches) {
      count++;
      copies += b.copies;
      billed += b.total;
      cost += b.cost;
      if (b.stage != BatchStage.delivered) delivered = false;
    }
    for (final p in payments) {
      if (p.party == PaymentParty.teacher) {
        tPaid += p.amount;
      } else {
        sPaid += p.amount;
      }
    }
    return SubjectSummary(
      copies: copies,
      billed: billed,
      cost: cost,
      teacherPaid: tPaid,
      shopPaid: sPaid,
      allDelivered: delivered,
      batchCount: count,
    );
  }
}

/// One line in a running-balance statement.
class LedgerLine {
  final DateTime date;
  final String title;
  final int charge; // + adds to what is owed
  final int payment; // - reduces what is owed
  final int balance; // after this line
  final Batch? batch;
  final Payment? paymentRef;

  const LedgerLine({
    required this.date,
    required this.title,
    required this.charge,
    required this.payment,
    required this.balance,
    this.batch,
    this.paymentRef,
  });
}

String batchTitle(Batch b, int extraNumber) =>
    b.kind == BatchKind.base ? 'الدفعة الأساسية' : 'زيادة ${extraNumber > 0 ? extraNumber : ''}'.trim();

/// Builds a chronological ledger for one party (teacher or shop) on one subject.
/// Charges for the teacher are batch totals; for the shop they are batch costs.
List<LedgerLine> buildLedger({
  required List<Batch> batches,
  required List<Payment> payments,
  required PaymentParty party,
}) {
  final sortedBatches = [...batches]..sort((a, b) => a.orderedAt.compareTo(b.orderedAt));
  final events = <({DateTime date, int order, String title, int charge, int pay, Batch? b, Payment? p})>[];
  var extra = 0;
  for (final b in sortedBatches) {
    if (b.kind == BatchKind.extra) extra++;
    final amount = party == PaymentParty.teacher ? b.total : b.cost;
    events.add((
      date: b.orderedAt,
      order: 0,
      title: '${batchTitle(b, b.kind == BatchKind.extra ? extra : 0)} · ${b.copies} نسخة',
      charge: amount,
      pay: 0,
      b: b,
      p: null,
    ));
  }
  for (final p in payments.where((p) => p.party == party)) {
    events.add((date: p.date, order: 1, title: p.note.isEmpty ? 'دفعة فلوس' : p.note, charge: 0, pay: p.amount, b: null, p: p));
  }
  events.sort((a, b) {
    final c = a.date.compareTo(b.date);
    return c != 0 ? c : a.order.compareTo(b.order);
  });
  var balance = 0;
  return [
    for (final e in events)
      LedgerLine(
        date: e.date,
        title: e.title,
        charge: e.charge,
        payment: e.pay,
        balance: balance += e.charge - e.pay,
        batch: e.b,
        paymentRef: e.p,
      ),
  ];
}

/// Date since which the party has owed money, paying charges oldest-first (FIFO).
/// Returns null when nothing is owed.
DateTime? oldestUnpaidSince(List<({DateTime date, int amount})> charges, int totalPaid) {
  final sorted = [...charges]..sort((a, b) => a.date.compareTo(b.date));
  var remaining = totalPaid;
  for (final c in sorted) {
    if (remaining >= c.amount) {
      remaining -= c.amount;
    } else {
      return c.date;
    }
  }
  return null;
}

/// Profit grouped by calendar month (key = year*100+month), using the batch order date.
Map<int, int> profitByMonth(Iterable<Batch> batches) {
  final out = <int, int>{};
  for (final b in batches) {
    final k = b.orderedAt.year * 100 + b.orderedAt.month;
    out[k] = (out[k] ?? 0) + b.profit;
  }
  return out;
}

/// Where an account stands: nothing paid, part paid, paid in full, or overpaid.
enum PayState { unpaid, partial, paid, overpaid }

PayState payState({required int total, required int paid}) {
  if (paid > total) return PayState.overpaid;
  if (paid >= total) return PayState.paid;
  if (paid > 0) return PayState.partial;
  return PayState.unpaid;
}

String payStateLabel(PayState s) => switch (s) {
      PayState.paid => 'خلص واتدفع',
      PayState.overpaid => 'دفع زيادة',
      PayState.partial => 'دفع جزء',
      PayState.unpaid => 'لسه',
    };

/// Spreads an amount over subjects that still have a due balance, oldest first.
/// Used when the user records one payment for several subjects at once.
Map<int, int> allocatePayment(int amount, List<({int subjectId, int due})> dues) {
  final out = <int, int>{};
  var left = amount;
  for (final d in dues) {
    if (left <= 0) break;
    if (d.due <= 0) continue;
    final take = left < d.due ? left : d.due;
    out[d.subjectId] = take;
    left -= take;
  }
  return out;
}

/// Spreads a full payment amount over [dues] oldest first. Any extra (more
/// than what is due, or nothing due at all) goes on the last subject so the
/// parts always add up to [amount].
Map<int, int> spreadPayment(int amount, List<({int subjectId, int due})> dues) {
  if (amount <= 0 || dues.isEmpty) return {};
  final out = allocatePayment(amount, dues);
  if (out.isEmpty) return {dues.last.subjectId: amount};
  final allocated = out.values.fold(0, (a, b) => a + b);
  if (allocated < amount) {
    final lastKey = out.keys.last;
    out[lastKey] = out[lastKey]! + amount - allocated;
  }
  return out;
}
