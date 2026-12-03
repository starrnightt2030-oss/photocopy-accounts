import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/calc.dart';
import '../../data/models.dart';
import '../../data/store.dart';
import '../../services/sound_service.dart';
import '../widgets/common.dart';
import 'add_batch_screen.dart';
import 'forms.dart';
import 'reports_screen.dart';

enum _Tab { batches, money, shop }

/// One subject of one teacher: its batches (original + extras), the teacher's
/// money and the print shop's account, each with a running balance.
class SubjectScreen extends StatefulWidget {
  final int subjectId;
  const SubjectScreen({super.key, required this.subjectId});

  @override
  State<SubjectScreen> createState() => _SubjectScreenState();
}

class _SubjectScreenState extends State<SubjectScreen> {
  _Tab _tab = _Tab.batches;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final s = store.subject(widget.subjectId);
    if (s == null) return const Scaffold();
    final t = store.teacher(s.teacherId);
    final sum = store.summary(s.id!);
    final batches = store.batchesOf(s.id!)..sort((a, b) => a.orderedAt.compareTo(b.orderedAt));
    final last = batches.isEmpty ? null : batches.last;

    return Scaffold(
      body: Column(children: [
        CurvedHeader(
          padding: const EdgeInsets.fromLTRB(12, 8, 20, 18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const BackButton(color: Colors.white),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(s.title, style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w600)),
                  Text(
                    [t?.name ?? '', if (last != null) '${last.sheets} ورقة · ${Money.price(last.sellPrice)} ج للورقة', if (s.closed) 'مقفولة'].join(' · '),
                    style: const TextStyle(color: AppColors.onNavyMuted, fontSize: 12.5),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ]),
              ),
              RoundIconButton(
                icon: Icons.share_outlined,
                tooltip: 'كشف حساب المادة',
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ReportsScreen(initialTeacherId: s.teacherId, initialSubjectIds: {s.id!}))),
              ),
              PopupMenuButton<String>(
                iconColor: Colors.white,
                onSelected: (v) async {
                  if (v == 'edit') await showSubjectForm(context, teacherId: s.teacherId, subject: s);
                  if (v == 'delete' && context.mounted) {
                    if (await confirm(context, 'حذف المادة', 'هتتحذف المادة وكل دفعاتها وفلوسها. متأكد؟', ok: 'حذف', danger: true)) {
                      await store.deleteSubject(s.id!);
                      if (context.mounted) Navigator.pop(context);
                    }
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('تعديل المادة')),
                  PopupMenuItem(value: 'delete', child: Text('حذف المادة', style: TextStyle(color: AppColors.red))),
                ],
              ),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              _Box('الحساب', sum.billed),
              const SizedBox(width: 8),
              _Box('دفع', sum.teacherPaid),
              const SizedBox(width: 8),
              _Box(sum.teacherDue < 0 ? 'ليه رصيد' : 'الباقي عليه', sum.teacherDue.abs(), highlight: true),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: Text('${sum.copies} نسخة · تكلفة المطبعة ${moneyOrHidden(context, sum.cost, currency: false)}',
                    style: const TextStyle(color: AppColors.onNavyMuted, fontSize: 12)),
              ),
              MoneyText(sum.profit, prefix: 'مكسبك ', style: const TextStyle(color: AppColors.mint, fontSize: 12.5, fontWeight: FontWeight.w700)),
            ]),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 4),
          child: PillSegments<_Tab>(
            value: _tab,
            onChanged: (v) => setState(() => _tab = v),
            options: const [(_Tab.batches, 'الدفعات'), (_Tab.money, 'حركة الفلوس'), (_Tab.shop, 'المطبعة')],
          ),
        ),
        Expanded(
          child: switch (_tab) {
            _Tab.batches => _BatchesTab(subject: s, batches: batches),
            _Tab.money => _LedgerTab(subject: s, party: PaymentParty.teacher),
            _Tab.shop => _ShopTab(subject: s),
          },
        ),
      ]),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: SizedBox(
          width: double.infinity,
          child: _tab == _Tab.shop
              ? FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: AppColors.teal, foregroundColor: AppColors.navyInk),
                  onPressed: () => showPaymentSheet(context, subject: s, party: PaymentParty.shop),
                  icon: const Icon(Icons.payments_outlined),
                  label: const Text('سداد للمطبعة'),
                )
              : FilledButton.icon(
                  onPressed: () => showPaymentSheet(context, subject: s, party: PaymentParty.teacher),
                  icon: const Icon(Icons.account_balance_wallet_outlined),
                  label: const Text('تسجيل فلوس من المدرس'),
                ),
        ),
      ),
    );
  }
}

class _Box extends StatelessWidget {
  final String label;
  final int value;
  final bool highlight;
  const _Box(this.label, this.value, {this.highlight = false});

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(color: highlight ? AppColors.teal : Colors.white.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(16)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: highlight ? AppColors.navyInk : AppColors.onNavyMuted)),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: MoneyText(value, currency: false, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: highlight ? AppColors.navyInk : Colors.white)),
            ),
          ]),
        ),
      );
}

class _BatchesTab extends StatelessWidget {
  final Subject subject;
  final List<Batch> batches;
  const _BatchesTab({required this.subject, required this.batches});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 110),
      children: [
        if (batches.isEmpty)
          const EmptyState(icon: Icons.print_outlined, title: 'مفيش دفعات لسه', body: 'سجل الدفعة الأساسية للمادة دي.'),
        for (final b in batches) Padding(padding: const EdgeInsets.only(bottom: 10), child: BatchCard(batch: b)),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50), side: const BorderSide(color: Color(0xFF9AA8C0), width: 1.4)),
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AddBatchScreen(subjectId: subject.id))),
          icon: const Icon(Icons.add),
          label: Text(batches.isEmpty ? 'إضافة الدفعة الأساسية' : 'إضافة زيادة على نفس المادة'),
        ),
      ],
    );
  }
}

class BatchCard extends StatelessWidget {
  final Batch batch;
  final bool showSubject;
  const BatchCard({super.key, required this.batch, this.showSubject = false});

  @override
  Widget build(BuildContext context) {
    final store = context.read<AppStore>();
    final b = batch;
    final next = b.stage == BatchStage.delivered ? null : BatchStage.values[b.stage.index + 1];
    final nextLabel = switch (next) {
      BatchStage.atShop => 'اتبعتت للمطبعة',
      BatchStage.received => 'استلمت من المطبعة والمادة تمام',
      BatchStage.delivered => 'اتسلمت للمدرس',
      _ => '',
    };
    final subject = store.subject(b.subjectId);
    return AppCard(
      onTap: () => _actions(context),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(showSubject && subject != null ? '${store.batchLabel(b)} · ${subject.title}' : store.batchLabel(b),
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text('${b.copies} نسخة × ${Money.format(b.copyPrice)} ج = ${moneyOrHidden(context, b.total)}',
                  style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
              Text('${b.sheets} ورقة ${b.doubleSided ? 'وشين' : 'وش واحد'} · بيع ${Money.price(b.sellPrice)} · تكلفة ${Money.price(b.costPrice)} · ${store.shop(b.printShopId)?.name ?? ''}',
                  style: const TextStyle(fontSize: 11.5, color: AppColors.muted)),
            ]),
          ),
          MoneyText(b.profit, prefix: '+', currency: false, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.green)),
        ]),
        const SizedBox(height: 12),
        StageBar(batch: b, dateLabel: shortDate),
        if (next != null) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(backgroundColor: AppColors.tealSoft, side: const BorderSide(color: AppColors.teal), foregroundColor: AppColors.navy),
            onPressed: () async {
              await store.setBatchStage(b, next);
              if (context.mounted) {
                context.read<SoundService>().play(AppSound.save);
                showMessage(context, 'تم: ${batchStageLabels[next]}');
              }
            },
            icon: const Icon(Icons.check_rounded, size: 20),
            label: Text(nextLabel),
          ),
        ],
      ]),
    );
  }

  void _actions(BuildContext context) {
    final store = context.read<AppStore>();
    showModalBottomSheet<void>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: const Text('تعديل الدفعة'),
            onTap: () {
              Navigator.pop(c);
              Navigator.push(context, MaterialPageRoute(builder: (_) => AddBatchScreen(subjectId: batch.subjectId, editing: batch)));
            },
          ),
          for (final s in BatchStage.values)
            if (s != batch.stage)
              ListTile(
                leading: Icon(s.index < batch.stage.index ? Icons.undo_rounded : Icons.flag_outlined),
                title: Text('خليها: ${batchStageLabels[s]}'),
                onTap: () async {
                  Navigator.pop(c);
                  await store.setBatchStage(batch, s);
                },
              ),
          ListTile(
            leading: const Icon(Icons.delete_outline, color: AppColors.red),
            title: const Text('حذف الدفعة', style: TextStyle(color: AppColors.red)),
            onTap: () async {
              Navigator.pop(c);
              if (await confirm(context, 'حذف الدفعة', 'متأكد إنك عايز تحذف ${store.batchLabel(batch)}؟', ok: 'حذف', danger: true)) {
                await store.deleteBatch(batch);
              }
            },
          ),
        ]),
      ),
    );
  }
}

class _LedgerTab extends StatelessWidget {
  final Subject subject;
  final PaymentParty party;
  final bool embedded;
  const _LedgerTab({required this.subject, required this.party, this.embedded = false});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final batches = store.batchesOf(subject.id!);
    final payments = store.paymentsOf(subject.id!, party);
    final lines = buildLedger(batches: batches, payments: payments, party: party).reversed.toList();
    if (lines.isEmpty) {
      return const EmptyState(icon: Icons.receipt_long_outlined, title: 'مفيش حركة لسه');
    }
    return ListView.separated(
      shrinkWrap: embedded,
      physics: embedded ? const NeverScrollableScrollPhysics() : null,
      padding: embedded ? EdgeInsets.zero : const EdgeInsets.fromLTRB(18, 10, 18, 110),
      itemCount: lines.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final l = lines[i];
        final isCharge = l.charge > 0;
        return AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          onTap: l.paymentRef == null ? null : () => showPaymentSheet(context, subject: subject, party: party, editing: l.paymentRef),
          child: Row(children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(color: isCharge ? AppColors.purpleSoft : AppColors.greenTint, borderRadius: BorderRadius.circular(12)),
              child: Icon(isCharge ? Icons.add_rounded : Icons.remove_rounded, color: isCharge ? AppColors.purple : AppColors.green),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l.title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                Text(longDate(l.date), style: const TextStyle(fontSize: 12, color: AppColors.muted)),
              ]),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              MoneyText(isCharge ? l.charge : l.payment,
                  prefix: isCharge ? '+' : '−', currency: false, style: TextStyle(fontWeight: FontWeight.w700, color: isCharge ? AppColors.purple : AppColors.green)),
              Row(mainAxisSize: MainAxisSize.min, children: [
                const Text('الرصيد ', style: TextStyle(fontSize: 11, color: AppColors.muted)),
                MoneyText(l.balance, currency: false, style: const TextStyle(fontSize: 11, color: AppColors.muted)),
              ]),
            ]),
          ]),
        );
      },
    );
  }
}

class _ShopTab extends StatelessWidget {
  final Subject subject;
  const _ShopTab({required this.subject});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final sum = store.summary(subject.id!);
    final shopNames = store.batchesOf(subject.id!).map((b) => store.shop(b.printShopId)?.name).whereType<String>().toSet().join('، ');
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 110),
      children: [
        AppCard(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(shopNames.isEmpty ? 'المطبعة' : shopNames, style: const TextStyle(color: AppColors.muted)),
            const SizedBox(height: 6),
            KVRow('تكلفة ${sum.copies} نسخة', MoneyText(sum.cost)),
            KVRow('اتدفع للمطبعة', MoneyText(sum.shopPaid)),
            const Divider(),
            KVRow(sum.shopDue < 0 ? 'دافع زيادة للمطبعة' : 'باقي للمطبعة',
                MoneyText(sum.shopDue.abs(), style: TextStyle(color: sum.shopDue > 0 ? AppColors.red : AppColors.green, fontWeight: FontWeight.w700)),
                bold: true),
          ]),
        ),
        const SizedBox(height: 14),
        const SectionTitle('حركة حساب المطبعة'),
        const SizedBox(height: 6),
        _LedgerTab(subject: subject, party: PaymentParty.shop, embedded: true),
      ],
    );
  }
}

/// Quick "تحصيل فلوس" from the home screen: pick a subject that has a balance.
Future<void> pickSubjectAndPay(BuildContext context) async {
  final store = context.read<AppStore>();
  final owing = store.subjects.where((s) => store.summary(s.id!).teacherDue > 0).toList()
    ..sort((a, b) => store.summary(b.id!).teacherDue.compareTo(store.summary(a.id!).teacherDue));
  if (owing.isEmpty) {
    showMessage(context, 'مفيش مدرس عليه فلوس دلوقتي');
    return;
  }
  final picked = await showModalBottomSheet<Subject>(
    context: context,
    isScrollControlled: true,
    builder: (c) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      builder: (_, controller) => ListView(controller: controller, padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        const Padding(padding: EdgeInsets.only(bottom: 10), child: Text('مين دفع؟', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600))),
        for (final s in owing)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            leading: InitialAvatar(store.teacher(s.teacherId)?.name ?? ''),
            title: Text(store.teacher(s.teacherId)?.name ?? ''),
            subtitle: Text(s.title),
            trailing: Text('${Money.format(store.summary(s.id!).teacherDue)} ج', style: const TextStyle(color: AppColors.red, fontWeight: FontWeight.w700)),
            onTap: () => Navigator.pop(c, s),
          ),
      ]),
    ),
  );
  if (picked != null && context.mounted) {
    await showPaymentSheet(context, subject: picked, party: PaymentParty.teacher);
  }
}
