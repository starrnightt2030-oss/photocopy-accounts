import 'package:flutter_test/flutter_test.dart';
import 'package:photocopy_accounts/core/money.dart';
import 'package:photocopy_accounts/data/calc.dart';
import 'package:photocopy_accounts/data/models.dart';

Batch batch({int copies = 120, int sheets = 40, int sell = 50, int cost = 35, BatchKind kind = BatchKind.base, DateTime? at, DateTime? delivered}) => Batch(
      subjectId: 1,
      printShopId: 1,
      kind: kind,
      sheets: sheets,
      copies: copies,
      sellPrice: sell,
      costPrice: cost,
      orderedAt: at ?? DateTime(2026, 11, 15),
      deliveredAt: delivered,
    );

Payment pay(int amount, {PaymentParty party = PaymentParty.teacher, DateTime? at}) =>
    Payment(party: party, subjectId: 1, printShopId: party == PaymentParty.shop ? 1 : null, amount: amount, date: at ?? DateTime(2026, 11, 20));

void main() {
  group('Money', () {
    test('formats piasters', () {
      expect(Money.format(125000), '1,250');
      expect(Money.format(125050), '1,250.5');
      expect(Money.format(35), '0.35');
      expect(Money.format(-90000), '-900');
      expect(Money.price(35), '0.35');
      expect(Money.price(50), '0.50');
    });

    test('parses english and arabic digits', () {
      expect(Money.parse('0.35'), 35);
      expect(Money.parse('1,250'), 125000);
      expect(Money.parse('٠٫٣٥'), 35);
      expect(Money.parse('١٢٥٠'), 125000);
      expect(Money.parse(''), isNull);
      expect(Money.parse('abc'), isNull);
      // floating point traps: 0.29 * 100 = 28.999...
      expect(Money.parse('0.29'), 29);
      expect(Money.parse('1.1'), 110);
    });
  });

  group('Batch math', () {
    test('copy price, totals and profit', () {
      final b = batch(); // 40 sheets × 0.50, cost 0.35, 120 copies
      expect(b.copyPrice, 2000); // 20 ج
      expect(b.copyCost, 1400); // 14 ج
      expect(b.total, 240000); // 2,400 ج
      expect(b.cost, 168000); // 1,680 ج
      expect(b.profit, 72000); // 720 ج
    });

    test('stage advance fills skipped dates and can go back', () {
      final b = batch();
      final d = DateTime(2026, 12, 1);
      final delivered = b.advanceTo(BatchStage.delivered, d);
      expect(delivered.stage, BatchStage.delivered);
      expect(delivered.atShopAt, d);
      expect(delivered.receivedAt, d);
      final back = delivered.advanceTo(BatchStage.atShop, DateTime(2026, 12, 5));
      expect(back.stage, BatchStage.atShop);
      expect(back.atShopAt, d); // keeps the original date
      expect(back.receivedAt, isNull);
      expect(back.deliveredAt, isNull);
    });
  });

  group('SubjectSummary', () {
    test('matches the design example (physics 3rd secondary)', () {
      final batches = [
        batch(copies: 120, delivered: DateTime(2026, 11, 20)),
        batch(copies: 30, kind: BatchKind.extra, delivered: DateTime(2026, 11, 27)),
        batch(copies: 20, kind: BatchKind.extra),
      ];
      final payments = [pay(150000), pay(100000), pay(168000, party: PaymentParty.shop)];
      final s = SubjectSummary.of(batches, payments);
      expect(s.copies, 170);
      expect(s.billed, 340000);
      expect(s.cost, 238000);
      expect(s.profit, 102000);
      expect(s.teacherDue, 90000);
      expect(s.shopDue, 70000);
      expect(s.settled, isFalse);
    });

    test('settled only when delivered and both balances are zero', () {
      final d = DateTime(2026, 11, 20);
      final b = [batch(copies: 10, delivered: d)]; // total 200 ج, cost 140 ج
      expect(SubjectSummary.of(b, [pay(20000)]).settled, isFalse); // shop not paid
      expect(SubjectSummary.of(b, [pay(20000), pay(14000, party: PaymentParty.shop)]).settled, isTrue);
      final notDelivered = [batch(copies: 10)];
      expect(SubjectSummary.of(notDelivered, [pay(20000), pay(14000, party: PaymentParty.shop)]).settled, isFalse);
      expect(SubjectSummary.of([], []).settled, isFalse);
    });
  });

  test('ledger keeps a running balance in date order', () {
    final lines = buildLedger(
      batches: [
        batch(copies: 120, at: DateTime(2026, 11, 15)),
        batch(copies: 30, kind: BatchKind.extra, at: DateTime(2026, 11, 24)),
      ],
      payments: [pay(150000, at: DateTime(2026, 11, 20)), pay(50000, party: PaymentParty.shop)],
      party: PaymentParty.teacher,
    );
    expect(lines.map((l) => l.balance).toList(), [240000, 90000, 150000]);
    expect(lines.first.title, contains('الأساسية'));
    expect(lines.last.title, contains('زيادة 1'));
  });

  test('oldest unpaid charge is found FIFO', () {
    final charges = [
      (date: DateTime(2026, 11, 1), amount: 1000),
      (date: DateTime(2026, 11, 10), amount: 500),
    ];
    expect(oldestUnpaidSince(charges, 0), DateTime(2026, 11, 1));
    expect(oldestUnpaidSince(charges, 1000), DateTime(2026, 11, 10));
    expect(oldestUnpaidSince(charges, 1500), isNull);
  });

  test('payment allocation goes oldest first and skips settled subjects', () {
    final out = allocatePayment(1000, [
      (subjectId: 1, due: 0),
      (subjectId: 2, due: 700),
      (subjectId: 3, due: 700),
    ]);
    expect(out, {2: 700, 3: 300});
  });

  test('spread payment covers dues oldest first and keeps any extra on the last', () {
    final dues = [(subjectId: 1, due: 5000), (subjectId: 2, due: 6000)];
    expect(spreadPayment(4000, dues), {1: 4000});
    expect(spreadPayment(8000, dues), {1: 5000, 2: 3000});
    expect(spreadPayment(12000, dues), {1: 5000, 2: 7000});
    expect(spreadPayment(1000, [(subjectId: 1, due: 0), (subjectId: 2, due: 0)]), {2: 1000});
    expect(spreadPayment(1000, const []), isEmpty);
  });

  test('pay state tells unpaid, part paid, paid and overpaid apart', () {
    expect(payState(total: 100, paid: 0), PayState.unpaid);
    expect(payState(total: 100, paid: 40), PayState.partial);
    expect(payState(total: 100, paid: 100), PayState.paid);
    expect(payState(total: 100, paid: 120), PayState.overpaid);
    expect(payStateLabel(PayState.paid), 'خلص واتدفع');
    expect(payStateLabel(PayState.partial), 'دفع جزء');
    expect(payStateLabel(PayState.unpaid), 'لسه');
  });
}
