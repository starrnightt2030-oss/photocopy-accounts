import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/store.dart';
import '../../services/sound_service.dart';
import '../widgets/common.dart';
import 'forms.dart';
import 'reports_screen.dart';
import 'subject_screen.dart';

/// Print shop account: what you owe, what is still being printed, and paying it.
class PrintShopScreen extends StatefulWidget {
  const PrintShopScreen({super.key});

  @override
  State<PrintShopScreen> createState() => _PrintShopScreenState();
}

class _PrintShopScreenState extends State<PrintShopScreen> {
  int? _shopId;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final shopId = store.shops.any((s) => s.id == _shopId) ? _shopId! : store.shops.first.id!;
    final shop = store.shop(shopId)!;
    final sum = store.shopSummary(shopId);
    final pending = store.pendingAtShop(shopId)..sort((a, b) => a.orderedAt.compareTo(b.orderedAt));
    final subjects = store.subjectsAtShop(shopId)
        .map((s) => (s, store.shopSummary(shopId, subjectIds: {s.id!}).due))
        .where((e) => e.$2 != 0)
        .toList()
      ..sort((a, b) => b.$2.compareTo(a.$2));
    final now = DateTime.now();
    var monthCost = 0;
    for (final b in store.batches) {
      if (b.printShopId == shopId && b.orderedAt.year == now.year && b.orderedAt.month == now.month) monthCost += b.cost;
    }

    return Scaffold(
      body: Column(children: [
        CurvedHeader(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const Expanded(child: Text('المطبعة', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w600))),
              RoundIconButton(icon: Icons.local_taxi_outlined, tooltip: 'مصاريف نقل', onPressed: () => showExpenseForm(context)),
              const SizedBox(width: 6),
              RoundIconButton(
                icon: Icons.description_outlined,
                tooltip: 'كشف حساب المطبعة',
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ReportsScreen(initialShopId: shopId))),
              ),
              const SizedBox(width: 6),
              RoundIconButton(icon: Icons.edit_outlined, tooltip: 'تعديل المطبعة', onPressed: () => showShopForm(context, shop: shop)),
            ]),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final s in store.shops)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: ChoiceChip(
                      label: Text(s.name),
                      selected: s.id == shopId,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _shopId = s.id),
                      labelStyle: TextStyle(fontWeight: FontWeight.w600, color: s.id == shopId ? AppColors.navyInk : Colors.white),
                      backgroundColor: Colors.white.withValues(alpha: 0.10),
                      selectedColor: AppColors.teal,
                      side: BorderSide(color: s.id == shopId ? Colors.transparent : Colors.white24),
                    ),
                  ),
                ActionChip(
                  avatar: const Icon(Icons.add, color: Colors.white, size: 18),
                  label: const Text('مطبعة', style: TextStyle(color: Colors.white)),
                  // The theme gives chips a white fill; force the dark-glass look here.
                  color: WidgetStatePropertyAll(Colors.white.withValues(alpha: 0.10)),
                  backgroundColor: Colors.white.withValues(alpha: 0.10),
                  side: const BorderSide(color: Colors.white24),
                  onPressed: () async {
                    final s = await showShopForm(context);
                    if (s != null) setState(() => _shopId = s.id);
                  },
                ),
              ]),
            ),
          ]),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 120),
            children: [
              AppCard(
                radius: 24,
                padding: const EdgeInsets.all(18),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(sum.due < 0 ? 'دافع للمطبعة زيادة' : 'عليك للمطبعة', style: const TextStyle(color: AppColors.muted)),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: MoneyText(sum.due.abs(),
                        style: TextStyle(fontSize: 34, fontWeight: FontWeight.w600, color: sum.due > 0 ? AppColors.red : AppColors.green)),
                  ),
                  const SizedBox(height: 12),
                  Row(children: [
                    _Mini('حساب الشهر', moneyOrHidden(context, monthCost, currency: false)),
                    const SizedBox(width: 8),
                    _Mini('اتدفع كله', moneyOrHidden(context, sum.paid, currency: false)),
                    const SizedBox(width: 8),
                    _Mini('نسخ كلها', '${sum.copies}'),
                  ]),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: AppColors.teal, foregroundColor: AppColors.navyInk),
                    onPressed: () => showSheet<void>(context, _PayShopSheet(shopId: shopId, due: sum.due)),
                    icon: const Icon(Icons.payments_outlined),
                    label: const Text('سداد للمطبعة'),
                  ),
                ]),
              ),
              const SizedBox(height: 18),
              SectionTitle('في المطبعة دلوقتي (${pending.length})'),
              const SizedBox(height: 6),
              if (pending.isEmpty)
                const AppCard(child: Text('مفيش أوردرات مستنية في المطبعة.', style: TextStyle(color: AppColors.muted))),
              for (final b in pending) Padding(padding: const EdgeInsets.only(bottom: 10), child: _PendingCard(batch: b)),
              const SizedBox(height: 8),
              SectionTitle('حساب كل مدرس',
                  trailing: TextButton(
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ReportsScreen(initialShopId: shopId))),
                    child: const Text('تقرير مجمع'),
                  )),
              const SizedBox(height: 6),
              _TeachersAtShop(shopId: shopId),
              const SizedBox(height: 18),
              const SectionTitle('الباقي لكل مادة'),
              const SizedBox(height: 6),
              if (subjects.isEmpty)
                const AppCard(child: Text('كل المواد خالصة مع المطبعة.', style: TextStyle(color: AppColors.muted)))
              else
                AppCard(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  child: Column(children: [
                    for (var i = 0; i < subjects.length; i++) ...[
                      InkWell(
                        onTap: () => showPaymentSheet(context, subject: subjects[i].$1, party: PaymentParty.shop),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(children: [
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(subjects[i].$1.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                                Text(store.teacher(subjects[i].$1.teacherId)?.name ?? '', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                              ]),
                            ),
                            MoneyText(subjects[i].$2, style: const TextStyle(fontWeight: FontWeight.w700)),
                            IconButton(
                              tooltip: 'تقرير المادة',
                              icon: const Icon(Icons.ios_share_rounded, size: 20, color: AppColors.blue),
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ReportsScreen(
                                    initialShopId: shopId,
                                    initialShopTeacherId: subjects[i].$1.teacherId,
                                    initialSubjectIds: {subjects[i].$1.id!},
                                  ),
                                ),
                              ),
                            ),
                          ]),
                        ),
                      ),
                      if (i < subjects.length - 1) const Divider(height: 1, color: AppColors.lineSoft),
                    ],
                  ]),
                ),
              const SizedBox(height: 18),
              const SectionTitle('حركة الحساب'),
              const SizedBox(height: 6),
              _ShopLedger(shopId: shopId),
            ],
          ),
        ),
      ]),
    );
  }
}

class _Mini extends StatelessWidget {
  final String label;
  final String value;
  const _Mini(this.label, this.value);

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          decoration: BoxDecoration(color: AppColors.ground, borderRadius: BorderRadius.circular(14)),
          child: Column(children: [
            Text(label, style: const TextStyle(fontSize: 11, color: AppColors.muted)),
            FittedBox(child: Text(value, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15))),
          ]),
        ),
      );
}

class _PendingCard extends StatelessWidget {
  final Batch batch;
  const _PendingCard({required this.batch});

  @override
  Widget build(BuildContext context) {
    final store = context.read<AppStore>();
    final s = store.subject(batch.subjectId);
    final days = DateTime.now().difference(batch.atShopAt ?? batch.orderedAt).inDays;
    return AppCard(
      borderColor: days >= 3 ? AppColors.teal : null,
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SubjectScreen(subjectId: batch.subjectId))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: AppColors.purpleSoft, borderRadius: BorderRadius.circular(12)),
            child: const Icon(Icons.inventory_2_outlined, color: AppColors.purple),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${s?.title ?? ''} · ${store.batchLabel(batch)} · ${batch.copies} نسخة', style: const TextStyle(fontWeight: FontWeight.w600)),
              Text('${batch.sheets} ورقة · ${moneyOrHidden(context, batch.cost)} · ${days == 0 ? 'من النهارده' : 'من $days يوم'}',
                  style: const TextStyle(fontSize: 12, color: AppColors.muted)),
            ]),
          ),
        ]),
        const SizedBox(height: 10),
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
          onPressed: () async {
            await store.setBatchStage(batch, BatchStage.received);
            if (context.mounted) {
              context.read<SoundService>().play(AppSound.save);
              showMessage(context, 'تمام، اتسجل إنك استلمت ${s?.title ?? ''}');
            }
          },
          icon: const Icon(Icons.check_rounded),
          label: const Text('استلمت المذكرات والمادة تمام'),
        ),
      ]),
    );
  }
}

class _PayShopSheet extends StatefulWidget {
  final int shopId;
  final int due;
  const _PayShopSheet({required this.shopId, required this.due});

  @override
  State<_PayShopSheet> createState() => _PayShopSheetState();
}

class _PayShopSheetState extends State<_PayShopSheet> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  DateTime _date = DateTime.now();
  String? _error;

  @override
  Widget build(BuildContext context) {
    final store = context.read<AppStore>();
    return SheetForm(
      title: 'سداد لـ ${store.shop(widget.shopId)?.name ?? 'المطبعة'}',
      action: 'حفظ السداد',
      onSubmit: () async {
        final v = Money.parse(_amount.text);
        if (v == null || v <= 0) {
          setState(() => _error = 'اكتب المبلغ صح');
          return;
        }
        if (store.subjectsAtShop(widget.shopId).isEmpty) {
          setState(() => _error = 'مفيش مواد اتصورت في المطبعة دي لسه');
          return;
        }
        await store.payShop(widget.shopId, v, _date, note: _note.text.trim());
        if (!context.mounted) return;
        context.read<SoundService>().play(AppSound.cash);
        Navigator.pop(context);
      },
      children: [
        Text('الباقي ${Money.format(widget.due)} ج.م. المبلغ بيتوزع على المواد من الأقدم للأحدث.', style: const TextStyle(color: AppColors.muted)),
        const SizedBox(height: 10),
        TextField(
          controller: _amount,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w600),
          decoration: InputDecoration(labelText: 'المبلغ', suffixText: 'ج.م', errorText: _error),
        ),
        if (widget.due > 0) ...[
          const SizedBox(height: 8),
          OutlinedButton(onPressed: () => _amount.text = Money.format(widget.due).replaceAll(',', ''), child: Text('كل الباقي (${Money.format(widget.due)})')),
        ],
        const SizedBox(height: 12),
        DateField(label: 'التاريخ', value: _date, onChanged: (d) => setState(() => _date = d)),
        const SizedBox(height: 12),
        TextField(controller: _note, decoration: const InputDecoration(labelText: 'ملاحظة')),
      ],
    );
  }
}

/// Every order sent to this shop and every payment to it, newest first, with
/// the balance after each line.
class _ShopLedger extends StatelessWidget {
  final int shopId;
  const _ShopLedger({required this.shopId});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final events = <({DateTime date, int order, String title, String sub, int charge, int pay, Payment? p})>[];
    for (final b in store.batches.where((b) => b.printShopId == shopId)) {
      final s = store.subject(b.subjectId);
      events.add((
        date: b.orderedAt,
        order: 0,
        title: '${store.batchLabel(b)} · ${s?.title ?? ''}',
        sub: '${b.copies} نسخة × ${b.sheets} ورقة · ${shortDate(b.orderedAt)}',
        charge: b.cost,
        pay: 0,
        p: null,
      ));
    }
    for (final p in store.payments.where((p) => p.party == PaymentParty.shop && p.printShopId == shopId)) {
      final s = store.subject(p.subjectId);
      events.add((
        date: p.date,
        order: 1,
        title: p.note.isEmpty ? 'سداد للمطبعة' : p.note,
        sub: '${s?.title ?? ''} · ${shortDate(p.date)}',
        charge: 0,
        pay: p.amount,
        p: p,
      ));
    }
    events.sort((a, b) {
      final c = a.date.compareTo(b.date);
      return c != 0 ? c : a.order.compareTo(b.order);
    });
    var balance = 0;
    final lines = [
      for (final e in events) (e: e, balance: balance += e.charge - e.pay),
    ].reversed.toList();
    if (lines.isEmpty) {
      return const AppCard(child: Text('لسه مفيش حركة مع المطبعة دي.', style: TextStyle(color: AppColors.muted)));
    }
    return Column(children: [
      for (final l in lines)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            onTap: l.e.p == null
                ? null
                : () {
                    final s = store.subject(l.e.p!.subjectId);
                    if (s != null) showPaymentSheet(context, subject: s, party: PaymentParty.shop, editing: l.e.p);
                  },
            child: Row(children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: l.e.charge > 0 ? AppColors.purpleSoft : AppColors.greenTint, borderRadius: BorderRadius.circular(12)),
                child: Icon(l.e.charge > 0 ? Icons.print_outlined : Icons.payments_outlined, color: l.e.charge > 0 ? AppColors.purple : AppColors.green, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(l.e.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                  Text(l.e.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: AppColors.muted)),
                ]),
              ),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                MoneyText(l.e.charge > 0 ? l.e.charge : l.e.pay,
                    prefix: l.e.charge > 0 ? '+' : '−',
                    currency: false,
                    style: TextStyle(fontWeight: FontWeight.w700, color: l.e.charge > 0 ? AppColors.purple : AppColors.green)),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  const Text('الرصيد ', style: TextStyle(fontSize: 11, color: AppColors.muted)),
                  MoneyText(l.balance, currency: false, style: const TextStyle(fontSize: 11, color: AppColors.muted)),
                ]),
              ]),
            ]),
          ),
        ),
    ]);
  }
}

/// One card per teacher: copies printed, cost, paid and what is left, with a
/// button for that teacher's report to share on WhatsApp.
class _TeachersAtShop extends StatelessWidget {
  final int shopId;
  const _TeachersAtShop({required this.shopId});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final byTeacher = <int, Set<int>>{};
    for (final s in store.subjectsAtShop(shopId)) {
      byTeacher.putIfAbsent(s.teacherId, () => {}).add(s.id!);
    }
    if (byTeacher.isEmpty) {
      return const AppCard(child: Text('لسه مفيش أوردرات في المطبعة دي.', style: TextStyle(color: AppColors.muted)));
    }
    final rows = [
      for (final e in byTeacher.entries) (teacher: store.teacher(e.key), ids: e.value, sum: store.shopSummary(shopId, subjectIds: e.value)),
    ]..sort((a, b) => b.sum.due.compareTo(a.sum.due));
    return Column(children: [
      for (final r in rows)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: AppCard(
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => ReportsScreen(initialShopId: shopId, initialShopTeacherId: r.teacher?.id)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                InitialAvatar(r.teacher?.name ?? '', size: 38),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(r.teacher?.name ?? '', style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text('${r.ids.length} ${r.ids.length == 1 ? 'مادة' : 'مواد'} · ${r.sum.copies} نسخة',
                        style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                  ]),
                ),
                const Icon(Icons.ios_share_rounded, size: 20, color: AppColors.blue),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                _Mini('الحساب', moneyOrHidden(context, r.sum.cost, currency: false)),
                const SizedBox(width: 8),
                _Mini('اتدفع', moneyOrHidden(context, r.sum.paid, currency: false)),
                const SizedBox(width: 8),
                _Mini('الباقي', moneyOrHidden(context, r.sum.due, currency: false)),
              ]),
            ]),
          ),
        ),
    ]);
  }
}
