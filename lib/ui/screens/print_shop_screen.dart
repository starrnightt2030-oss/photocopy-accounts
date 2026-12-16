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
import 'forms.dart';
import 'reports_screen.dart';
import 'subject_screen.dart';

/// One teacher's account with one print shop, with their own subjects.
class _TeacherAccount {
  final int id;
  final Teacher? teacher;
  final List<Subject> subjects;
  final ShopSummary sum;
  const _TeacherAccount({required this.id, required this.teacher, required this.subjects, required this.sum});
  String get name => teacher?.name ?? '';
}

Color _stateColor(PayState s) => switch (s) {
      PayState.paid => AppColors.green,
      PayState.overpaid => AppColors.tealDeep,
      PayState.partial => AppColors.orangeInk,
      PayState.unpaid => AppColors.red,
    };

/// Print shop account: every teacher has their own separate account and
/// subjects, so you know what is paid, what is part paid and what is done.
class PrintShopScreen extends StatefulWidget {
  const PrintShopScreen({super.key});

  @override
  State<PrintShopScreen> createState() => _PrintShopScreenState();
}

class _PrintShopScreenState extends State<PrintShopScreen> {
  int? _shopId;
  int? _ledgerTeacherId;

  List<_TeacherAccount> _accounts(AppStore store, int shopId) {
    final subs = store.subjectsAtShop(shopId);
    final rows = <_TeacherAccount>[];
    for (final id in {for (final s in subs) s.teacherId}) {
      final mine = subs.where((s) => s.teacherId == id).toList()..sort((a, b) => a.createdAt.compareTo(b.createdAt));
      rows.add(_TeacherAccount(
        id: id,
        teacher: store.teacher(id),
        subjects: mine,
        sum: store.shopSummary(shopId, subjectIds: {for (final s in mine) s.id!}),
      ));
    }
    rows.sort((a, b) => b.sum.due.compareTo(a.sum.due));
    return rows;
  }

  void _openTeacherReport(BuildContext context, int shopId, _TeacherAccount a, {Set<int>? subjectIds}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ReportsScreen(
          initialShopId: shopId,
          initialShopTeacherId: a.id,
          initialSubjectIds: subjectIds,
        ),
      ),
    );
  }

  Future<void> _pickTeacherToPay(BuildContext context, int shopId, List<_TeacherAccount> accounts) async {
    final owing = accounts.where((a) => a.sum.due > 0).toList();
    if (owing.isEmpty) {
      showMessage(context, 'كل المدرسين محاسبين مع المطبعة دي');
      return;
    }
    final picked = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: Text('سداد للمطبعة عن مين؟', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
            ),
            for (final a in owing)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                leading: InitialAvatar(a.name, size: 40),
                title: Text(a.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('${a.subjects.length} ${a.subjects.length == 1 ? 'مادة' : 'مواد'} · التكلفة ${Money.format(a.sum.cost)} ج.م'),
                trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text('${Money.format(a.sum.due)} ج.م', style: const TextStyle(color: AppColors.red, fontWeight: FontWeight.w700)),
                  const Text('الباقي', style: TextStyle(fontSize: 10.5, color: AppColors.muted)),
                ]),
                onTap: () => Navigator.pop(c, a.id),
              ),
          ]),
        ),
      ),
    );
    if (picked == null || !context.mounted) return;
    final a = accounts.firstWhere((x) => x.id == picked);
    await showSheet<void>(
      context,
      _PayTeacherShopSheet(shopId: shopId, teacherId: a.id, teacherName: a.name, due: a.sum.due, cost: a.sum.cost, paid: a.sum.paid),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final shopId = store.shops.any((s) => s.id == _shopId) ? _shopId! : store.shops.first.id!;
    final shop = store.shop(shopId)!;
    final sum = store.shopSummary(shopId);
    final pending = store.pendingAtShop(shopId)..sort((a, b) => a.orderedAt.compareTo(b.orderedAt));
    final accounts = _accounts(store, shopId);
    final now = DateTime.now();
    var monthCost = 0;
    for (final b in store.batches) {
      if (b.printShopId == shopId && b.orderedAt.year == now.year && b.orderedAt.month == now.month) monthCost += b.cost;
    }
    var paidSubjects = 0, openSubjects = 0;
    for (final s in store.subjectsAtShop(shopId)) {
      final ss = store.shopSummary(shopId, subjectIds: {s.id!});
      if (ss.due <= 0) {
        paidSubjects++;
      } else {
        openSubjects++;
      }
    }
    final ledgerTeacherId = accounts.isEmpty
        ? null
        : (accounts.any((a) => a.id == _ledgerTeacherId) ? _ledgerTeacherId! : accounts.first.id);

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
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ReportsScreen(
                      initialShopId: shopId,
                      // Open on one teacher's own account first; the combined
                      // report is still available from "تقرير مجمع".
                      initialShopTeacherId: accounts.isEmpty ? null : accounts.first.id,
                    ),
                  ),
                ),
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
                  const SizedBox(height: 8),
                  const Text('كل مدرس ليه حسابه لوحده مع المطبعة.', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: AppColors.teal, foregroundColor: AppColors.navyInk),
                    onPressed: accounts.isEmpty ? null : () => _pickTeacherToPay(context, shopId, accounts),
                    icon: const Icon(Icons.payments_outlined),
                    label: const Text('سداد لمدرس'),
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
              const SizedBox(height: 2),
              Padding(
                padding: const EdgeInsets.only(bottom: 8, right: 4, left: 4),
                child: Text(
                  accounts.isEmpty
                      ? 'لسه مفيش مدرسين ليهم أوردرات في المطبعة دي.'
                      : 'خلص واتدفع: $paidSubjects مادة · لسه عليها: $openSubjects مادة',
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ),
              for (final a in accounts)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _buildTeacherCard(context, store, shopId, a),
                ),
              const SizedBox(height: 18),
              const SectionTitle('حركة الحساب'),
              const SizedBox(height: 6),
              if (accounts.length > 1)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(children: [
                      for (final a in accounts)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 6),
                          child: ChoiceChip(
                            label: Text(a.name),
                            selected: a.id == ledgerTeacherId,
                            showCheckmark: false,
                            selectedColor: AppColors.navy,
                            labelStyle: TextStyle(fontWeight: FontWeight.w600, color: a.id == ledgerTeacherId ? Colors.white : AppColors.ink),
                            side: BorderSide(color: a.id == ledgerTeacherId ? Colors.transparent : AppColors.line),
                            onSelected: (_) => setState(() => _ledgerTeacherId = a.id),
                          ),
                        ),
                    ]),
                  ),
                ),
              _ShopLedger(shopId: shopId, teacherId: ledgerTeacherId),
            ],
          ),
        ),
      ]),
    );
  }

  Widget _buildTeacherCard(BuildContext context, AppStore store, int shopId, _TeacherAccount a) {
    final sum = a.sum;
    final state = sum.state;
    final label = payStateLabel(state);
    final color = _stateColor(state);
    return AppCard(
      borderColor: sum.due > 0 ? null : AppColors.teal.withValues(alpha: 0.45),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          InitialAvatar(a.name, size: 38),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(a.name, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
              Text('${a.subjects.length} ${a.subjects.length == 1 ? 'مادة' : 'مواد'} · ${sum.copies} نسخة',
                  style: const TextStyle(fontSize: 12, color: AppColors.muted)),
            ]),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(12)),
            child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color)),
          ),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          _Mini('التكلفة', moneyOrHidden(context, sum.cost, currency: false)),
          const SizedBox(width: 8),
          _Mini('اتدفع', moneyOrHidden(context, sum.paid, currency: false)),
          const SizedBox(width: 8),
          _Mini('الباقي', moneyOrHidden(context, sum.due, currency: false)),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          if (sum.due > 0)
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.teal,
                  foregroundColor: AppColors.navyInk,
                  minimumSize: const Size.fromHeight(42),
                  textStyle: const TextStyle(fontFamily: appFont, fontSize: 13.5, fontWeight: FontWeight.w700),
                ),
                onPressed: () => showSheet<void>(
                  context,
                  _PayTeacherShopSheet(shopId: shopId, teacherId: a.id, teacherName: a.name, due: sum.due, cost: sum.cost, paid: sum.paid),
                ),
                icon: const Icon(Icons.payments_outlined, size: 18),
                label: const Text('سداد للمدرس'),
              ),
            )
          else
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(42)),
                onPressed: () => _openTeacherReport(context, shopId, a),
                icon: const Icon(Icons.receipt_long_outlined, size: 18),
                label: const Text('كشف حساب المدرس'),
              ),
            ),
          const SizedBox(width: 6),
          if (sum.due > 0)
            IconButton(
              tooltip: 'كشف حساب المدرس',
              onPressed: () => _openTeacherReport(context, shopId, a),
              icon: const Icon(Icons.description_outlined, color: AppColors.blue),
            ),
        ]),
        const Divider(height: 18, color: AppColors.lineSoft),
        for (var i = 0; i < a.subjects.length; i++) ...[
          _buildSubjectRow(context, store, shopId, a, a.subjects[i]),
          if (i < a.subjects.length - 1) const Divider(height: 1, color: AppColors.lineSoft),
        ],
      ]),
    );
  }

  Widget _buildSubjectRow(BuildContext context, AppStore store, int shopId, _TeacherAccount a, Subject s) {
    final ss = store.shopSummary(shopId, subjectIds: {s.id!});
    final allReceived = store.allReceivedAtShop(shopId, s.id!);
    final batches = store.batches.where((b) => b.printShopId == shopId && b.subjectId == s.id).toList();
    final allDelivered = batches.isNotEmpty && batches.every((b) => b.stage == BatchStage.delivered);
    final state = ss.state;
    final color = _stateColor(state);
    final label = payStateLabel(state);
    final delivery = s.closed
        ? 'مقفولة'
        : allDelivered
            ? 'اتسلمت للمدرس'
            : allReceived
                ? 'استلمتها من المطبعة'
                : 'لسه في المطبعة';
    void openReport() => _openTeacherReport(context, shopId, a, subjectIds: {s.id!});
    return InkWell(
      onTap: ss.due > 0
          ? () => showPaymentSheet(context, subject: s, party: PaymentParty.shop)
          : openReport,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
              const SizedBox(height: 3),
              Row(children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(9)),
                  child: Text(label, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: color)),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text('${ss.copies} نسخة · $delivery',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: AppColors.muted)),
                ),
              ]),
            ]),
          ),
          const SizedBox(width: 6),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            MoneyText(ss.due > 0 ? ss.due : ss.paid,
                style: TextStyle(fontWeight: FontWeight.w700, color: ss.due > 0 ? AppColors.red : AppColors.green)),
            Text(ss.due > 0 ? 'الباقي' : 'اتدفع', style: const TextStyle(fontSize: 10.5, color: AppColors.muted)),
          ]),
          IconButton(
            tooltip: 'تقرير المادة',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.ios_share_rounded, size: 20, color: AppColors.blue),
            onPressed: openReport,
          ),
        ]),
      ),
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

/// Pays the print shop for one teacher only. The amount is spread over that
/// teacher's subjects at this shop, oldest first.
class _PayTeacherShopSheet extends StatefulWidget {
  final int shopId;
  final int teacherId;
  final String teacherName;
  final int due;
  final int cost;
  final int paid;
  const _PayTeacherShopSheet({
    required this.shopId,
    required this.teacherId,
    required this.teacherName,
    required this.due,
    required this.cost,
    required this.paid,
  });

  @override
  State<_PayTeacherShopSheet> createState() => _PayTeacherShopSheetState();
}

class _PayTeacherShopSheetState extends State<_PayTeacherShopSheet> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  DateTime _date = DateTime.now();
  String? _error;

  @override
  void initState() {
    super.initState();
    _amount.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.read<AppStore>();
    final value = Money.parse(_amount.text) ?? 0;
    final after = widget.due - value;
    String hint;
    if (value <= 0) {
      hint = widget.due > 0 ? 'الباقي على ${widget.teacherName}: ${Money.format(widget.due)} ج.م' : 'الحساب خالص';
    } else if (after == 0) {
      hint = 'كده حساب ${widget.teacherName} مع المطبعة هيبقى صفر.';
    } else if (after < 0) {
      hint = 'المبلغ أكتر من الباقي بـ ${Money.format(-after)} ج.م (هيتسجل رصيد زيادة للمدرس ده).';
    } else {
      hint = 'الباقي بعد السداد: ${Money.format(after)} ج.م';
    }
    return SheetForm(
      title: 'سداد للمطبعة · ${widget.teacherName}',
      action: 'حفظ السداد',
      onSubmit: () async {
        final v = Money.parse(_amount.text);
        if (v == null || v <= 0) {
          setState(() => _error = 'اكتب المبلغ صح');
          return;
        }
        if (store.subjectsAtShopForTeacher(widget.shopId, widget.teacherId).isEmpty) {
          setState(() => _error = 'مفيش مواد للمدرس ده في المطبعة دي');
          return;
        }
        await store.payShopForTeacher(widget.shopId, widget.teacherId, v, _date, note: _note.text.trim());
        if (!context.mounted) return;
        context.read<SoundService>().play(AppSound.cash);
        Navigator.pop(context);
      },
      children: [
        Row(children: [
          _Mini('التكلفة', Money.format(widget.cost)),
          const SizedBox(width: 8),
          _Mini('اتدفع', Money.format(widget.paid)),
          const SizedBox(width: 8),
          _Mini('الباقي', Money.format(widget.due)),
        ]),
        const SizedBox(height: 12),
        Text('المبلغ بيتوزع على مواد ${widget.teacherName} في المطبعة دي من الأقدم للأحدث.',
            style: const TextStyle(color: AppColors.muted)),
        const SizedBox(height: 10),
        TextField(
          controller: _amount,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w600),
          decoration: InputDecoration(labelText: 'المبلغ', suffixText: 'ج.م', errorText: _error),
        ),
        const SizedBox(height: 8),
        if (widget.due > 0)
          Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => _amount.text = Money.format(widget.due).replaceAll(',', ''),
                child: Text('كل الباقي (${Money.format(widget.due)})'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: () => _amount.text = Money.format((widget.due / 2).round()).replaceAll(',', ''),
                child: const Text('نص الباقي'),
              ),
            ),
          ]),
        const SizedBox(height: 8),
        Text(hint, style: TextStyle(color: after < 0 && value > 0 ? AppColors.orangeInk : AppColors.inkSoft)),
        const SizedBox(height: 12),
        DateField(label: 'التاريخ', value: _date, onChanged: (d) => setState(() => _date = d)),
        const SizedBox(height: 12),
        TextField(controller: _note, decoration: const InputDecoration(labelText: 'ملاحظة (كاش، فودافون كاش...)')),
      ],
    );
  }
}

/// Every order sent to this shop and every payment to it for one teacher,
/// newest first, with that teacher's balance after each line.
class _ShopLedger extends StatelessWidget {
  final int shopId;
  final int? teacherId;
  const _ShopLedger({required this.shopId, this.teacherId});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final subjectIds = {
      for (final s in store.subjectsAtShop(shopId))
        if (teacherId == null || s.teacherId == teacherId) s.id!,
    };
    final events = <({DateTime date, int order, String title, String sub, int charge, int pay, Payment? p})>[];
    for (final b in store.batches.where((b) => b.printShopId == shopId && subjectIds.contains(b.subjectId))) {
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
    for (final p in store.payments.where((p) => p.party == PaymentParty.shop && p.printShopId == shopId && subjectIds.contains(p.subjectId))) {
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
