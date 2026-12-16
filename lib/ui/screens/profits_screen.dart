import 'dart:ui' as ui;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/format.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/calc.dart';
import '../../data/models.dart';
import '../../data/store.dart';
import '../../services/gallery_service.dart';
import '../../services/report_service.dart';
import '../../services/settings.dart';
import '../widgets/common.dart';
import 'forms.dart';
import 'lock_screen.dart';

/// Opens المكاسب after the PIN or fingerprint, so profit and costs stay
/// private even when someone else is looking at the phone.
Future<void> openProfits(BuildContext context) => Navigator.push(
      context,
      MaterialPageRoute(
        builder: (c) => LockScreen(
          onUnlocked: () => Navigator.pushReplacement(c, MaterialPageRoute(builder: (_) => const ProfitsScreen())),
        ),
      ),
    );

/// Profit of one subject, all time, after its own transport expenses.
class SubjectProfit {
  final Subject subject;
  final String teacher;
  final SubjectSummary sum;
  final int transport;
  const SubjectProfit(this.subject, this.teacher, this.sum, this.transport);

  int get gross => sum.profit;
  int get net => sum.profit - transport;

  /// Net profit as a share of what the teacher is billed, in percent.
  double get margin => sum.billed == 0 ? 0 : net * 100 / sum.billed;

  /// Net profit per copy, in piasters.
  int get perCopy => sum.copies == 0 ? 0 : (net / sum.copies).round();
}

/// Profit of one teacher across all their subjects: total cost price,
/// total selling price, profit, and net after their transport expenses.
class TeacherProfit {
  final int teacherId;
  final String name;
  final List<SubjectProfit> subjects;
  const TeacherProfit({required this.teacherId, required this.name, required this.subjects});

  int get copies => subjects.fold(0, (a, p) => a + p.sum.copies);
  int get billed => subjects.fold(0, (a, p) => a + p.sum.billed);
  int get cost => subjects.fold(0, (a, p) => a + p.sum.cost);
  int get gross => billed - cost;
  int get transport => subjects.fold(0, (a, p) => a + p.transport);
  int get net => gross - transport;
  double get margin => billed == 0 ? 0 : net * 100 / billed;
}

/// All the numbers the profits screen and its report show.
class ProfitsData {
  final List<SubjectProfit> subjects; // highest net first
  final List<TeacherProfit> teachers; // highest net first
  final int billed;
  final int cost;
  final int transport; // all transport expenses
  final int generalTransport; // not tied to a subject
  final int copies;
  final int monthNet;
  final int collected; // paid by teachers so far
  final List<Expense> expenses;

  const ProfitsData({
    required this.subjects,
    required this.teachers,
    required this.billed,
    required this.cost,
    required this.transport,
    required this.generalTransport,
    required this.copies,
    required this.monthNet,
    required this.collected,
    required this.expenses,
  });

  int get gross => billed - cost;
  int get net => gross - transport;
  double get margin => billed == 0 ? 0 : net * 100 / billed;
  int get perCopy => copies == 0 ? 0 : (net / copies).round();
  SubjectProfit? get best => subjects.isEmpty ? null : subjects.first;
  SubjectProfit? get worst => subjects.length < 2 ? null : subjects.last;

  static ProfitsData of(AppStore store, DateTime now) {
    final list = [
      for (final s in store.subjects)
        if (store.summary(s.id!).batchCount > 0)
          SubjectProfit(s, store.teacher(s.teacherId)?.name ?? '', store.summary(s.id!), store.expensesOf(s.id!)),
    ]..sort((a, b) => b.net.compareTo(a.net));
    final byTeacher = <int, List<SubjectProfit>>{};
    for (final p in list) {
      byTeacher.putIfAbsent(p.subject.teacherId, () => []).add(p);
    }
    final teachers = [
      for (final e in byTeacher.entries)
        TeacherProfit(
          teacherId: e.key,
          name: store.teacher(e.key)?.name ?? '',
          subjects: e.value,
        ),
    ]..sort((a, b) => b.net.compareTo(a.net));
    final transport = store.expensesTotal();
    final tied = store.expenses.where((e) => e.subjectId != null && store.subject(e.subjectId!) != null).fold(0, (a, e) => a + e.amount);
    return ProfitsData(
      subjects: list,
      teachers: teachers,
      billed: list.fold(0, (a, r) => a + r.sum.billed),
      cost: list.fold(0, (a, r) => a + r.sum.cost),
      transport: transport,
      generalTransport: transport - tied,
      copies: list.fold(0, (a, r) => a + r.sum.copies),
      monthNet: store.netProfit(month: now),
      collected: list.fold(0, (a, r) => a + r.sum.teacherPaid),
      expenses: store.expenses.reversed.toList(),
    );
  }
}

String _pct(double v) => '${v.toStringAsFixed(v.abs() >= 10 ? 0 : 1)}%';

/// Profit per subject and in total. The only screen (with Settings) that shows
/// print shop costs next to teacher prices.
class ProfitsScreen extends StatelessWidget {
  const ProfitsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final now = DateTime.now();
    final d = ProfitsData.of(store, now);

    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          CurvedHeader(
            padding: const EdgeInsets.fromLTRB(12, 8, 20, 22),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const BackButton(color: Colors.white),
                const Expanded(child: Text('المكاسب', style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w600))),
                RoundIconButton(
                  icon: Icons.ios_share_rounded,
                  tooltip: 'تقرير المكاسب',
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfitsReportScreen())),
                ),
              ]),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('صافي المكسب الكلي', style: TextStyle(color: AppColors.onNavyMuted, fontSize: 13)),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: MoneyText(d.net, style: const TextStyle(color: Colors.white, fontSize: 36, fontWeight: FontWeight.w600, height: 1.2)),
                  ),
                  const SizedBox(height: 4),
                  Wrap(spacing: 14, runSpacing: 4, children: [
                    _HeaderBit('قبل المواصلات', moneyOrHidden(context, d.gross)),
                    _HeaderBit('المواصلات', '− ${moneyOrHidden(context, d.transport)}', color: const Color(0xFFFFC9A8)),
                    _HeaderBit(monthName(now.month), moneyOrHidden(context, d.monthNet), color: AppColors.mint),
                  ]),
                ]),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              GridView.count(
                padding: EdgeInsets.zero,
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.9,
                children: [
                  _Kpi('حساب المدرسين', moneyOrHidden(context, d.billed, currency: false), 'اتحصل ${moneyOrHidden(context, d.collected, currency: false)}',
                      AppColors.skyTint, AppColors.blueDeep),
                  _Kpi('تكلفة المطبعة', moneyOrHidden(context, d.cost, currency: false), '${d.copies} نسخة', AppColors.purpleTint, AppColors.purple),
                  _Kpi('هامش الربح', _pct(d.margin), 'من حساب المدرسين', AppColors.tealTint, AppColors.tealDeep),
                  _Kpi('مكسب النسخة', moneyOrHidden(context, d.perCopy), 'في المتوسط بعد المواصلات', AppColors.orangeTint, AppColors.orangeInk),
                ],
              ),
              const SizedBox(height: 12),
              _GrandTotalCard(d: d),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(44)),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfitsReportScreen())),
                icon: const Icon(Icons.receipt_long_outlined, size: 19),
                label: const Text('تقرير الأرباح — طباعة أو حفظ كصورة'),
              ),
              if (d.best != null) ...[
                const SizedBox(height: 18),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: _Rank(label: 'أعلى مادة مكسب', icon: Icons.emoji_events_outlined, color: AppColors.green, p: d.best!)),
                  if (d.worst != null) ...[
                    const SizedBox(width: 10),
                    Expanded(child: _Rank(label: 'أقل مادة مكسب', icon: Icons.trending_down_rounded, color: AppColors.orangeInk, p: d.worst!)),
                  ],
                ]),
              ],
              const SizedBox(height: 18),
              SubjectProfitChart(data: d.subjects),
              const SizedBox(height: 18),
              ProfitDonut(data: [for (final p in d.subjects) (p.subject, p.net)], title: 'نصيب كل مادة من المكسب'),
              const SizedBox(height: 18),
              _TransportCard(d: d),
              const SizedBox(height: 18),
              const SectionTitle('الأرباح حسب المدرس'),
              const SizedBox(height: 6),
              if (d.teachers.isEmpty)
                const AppCard(child: Text('لسه مفيش مواد ليها دفعات.', style: TextStyle(color: AppColors.muted)))
              else
                for (final t in d.teachers) Padding(padding: const EdgeInsets.only(bottom: 10), child: _TeacherProfitCard(t: t)),
              const SizedBox(height: 8),
              const SectionTitle('تفاصيل كل مادة'),
              const SizedBox(height: 6),
              if (d.subjects.isEmpty)
                const EmptyState(icon: Icons.savings_outlined, title: 'لسه مفيش دفعات', body: 'أول ما تضيف دفعة تصوير هيظهر مكسبها هنا.')
              else
                for (var i = 0; i < d.subjects.length; i++)
                  Padding(padding: const EdgeInsets.only(bottom: 10), child: _SubjectCard(rank: i + 1, p: d.subjects[i])),
              const DeveloperCredit(),
            ]),
          ),
        ],
      ),
    );
  }
}

class _HeaderBit extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _HeaderBit(this.label, this.value, {this.color = Colors.white});

  @override
  Widget build(BuildContext context) => Text.rich(TextSpan(children: [
        TextSpan(text: '$label ', style: const TextStyle(color: AppColors.onNavyMuted, fontSize: 12)),
        TextSpan(text: value, style: TextStyle(color: color, fontSize: 12.5, fontWeight: FontWeight.w700)),
      ]));
}

class _Kpi extends StatelessWidget {
  final String label;
  final String value;
  final String note;
  final Color bg;
  final Color ink;
  const _Kpi(this.label, this.value, this.note, this.bg, this.ink);

  @override
  Widget build(BuildContext context) => AppCard(
        color: bg,
        radius: 20,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.inkSoft)),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(value, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700, height: 1.25)),
          ),
          Text(note, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: ink)),
        ]),
      );
}

class _GrandTotalCard extends StatelessWidget {
  final ProfitsData d;
  const _GrandTotalCard({required this.d});

  @override
  Widget build(BuildContext context) {
    String m(int v) => moneyOrHidden(context, v, currency: false);
    Widget row(String label, String value, {Color? color, bool bold = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            Expanded(
              child: Text(label,
                  style: TextStyle(
                      fontSize: 12.5, fontWeight: bold ? FontWeight.w700 : FontWeight.w500, color: AppColors.inkSoft)),
            ),
            Text(value, style: TextStyle(fontSize: 13, fontWeight: bold ? FontWeight.w700 : FontWeight.w600, color: color)),
          ]),
        );
    return AppCard(
      radius: 24,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: AppColors.tealTint, borderRadius: BorderRadius.circular(12)),
            child: const Icon(Icons.summarize_outlined, color: AppColors.tealDeep, size: 20),
          ),
          const SizedBox(width: 10),
          const Expanded(child: Text('الإجمالي العام', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600))),
          Text('${d.copies} نسخة', style: const TextStyle(fontSize: 11.5, color: AppColors.muted)),
        ]),
        const SizedBox(height: 8),
        row('إجمالي سعر التكلفة (المطبعة)', '${m(d.cost)} ج.م'),
        row('إجمالي سعر البيع (حساب المدرسين)', '${m(d.billed)} ج.م', color: AppColors.blueDeep),
        const Divider(height: 16, color: AppColors.lineSoft),
        row('إجمالي المكسب قبل المواصلات', '${m(d.gross)} ج.م', color: AppColors.green, bold: true),
        row('مصاريف المواصلات', '− ${m(d.transport)} ج.م', color: AppColors.red),
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(color: AppColors.navy, borderRadius: BorderRadius.circular(14)),
          child: Row(children: [
            const Expanded(child: Text('صافي المكسب النهائي', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600))),
            Text('${m(d.net)} ج.م', style: const TextStyle(color: AppColors.teal, fontSize: 18, fontWeight: FontWeight.w700)),
          ]),
        ),
      ]),
    );
  }
}

class _TeacherProfitCard extends StatelessWidget {
  final TeacherProfit t;
  const _TeacherProfitCard({required this.t});

  @override
  Widget build(BuildContext context) {
    String m(int v) => moneyOrHidden(context, v, currency: false);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          InitialAvatar(t.name, size: 36),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
              Text('${t.subjects.length} ${t.subjects.length == 1 ? 'مادة' : 'مواد'} · ${t.copies} نسخة',
                  style: const TextStyle(fontSize: 11.5, color: AppColors.muted)),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            MoneyText(t.net, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: t.net >= 0 ? AppColors.green : AppColors.red)),
            const Text('صافي المكسب', style: TextStyle(fontSize: 10.5, color: AppColors.muted)),
          ]),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          _Cell('سعر التكلفة', m(t.cost)),
          _Cell('سعر البيع', m(t.billed)),
          _Cell('المكسب', m(t.gross)),
        ]),
      ]),
    );
  }
}

class _Rank extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final SubjectProfit p;
  const _Rank({required this.label, required this.icon, required this.color, required this.p});

  @override
  Widget build(BuildContext context) => AppCard(
        borderColor: color.withValues(alpha: 0.35),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(icon, color: color, size: 18),
            const SizedBox(width: 6),
            Expanded(child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color))),
          ]),
          const SizedBox(height: 6),
          Text(p.subject.title, maxLines: 2, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
          Text(p.teacher, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: AppColors.muted)),
          const SizedBox(height: 4),
          MoneyText(p.net, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: p.net >= 0 ? AppColors.green : AppColors.red)),
          Text('هامش ${_pct(p.margin)}', style: const TextStyle(fontSize: 11, color: AppColors.inkSoft)),
        ]),
      );
}

/// Horizontal bars: net profit per subject, highest first.
class SubjectProfitChart extends StatelessWidget {
  final List<SubjectProfit> data;
  const SubjectProfitChart({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    final hidden = context.select<AppSettings, bool>((s) => s.hideBalances);
    final shown = data.take(10).toList();
    final maxAbs = shown.fold(1, (a, p) => p.net.abs() > a ? p.net.abs() : a);
    return AppCard(
      radius: 26,
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Expanded(child: Text('المكسب حسب المادة', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: AppColors.ground, borderRadius: BorderRadius.circular(13)),
            child: const Text('صافي بالجنيه', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.inkSoft)),
          ),
        ]),
        const SizedBox(height: 12),
        if (shown.isEmpty)
          const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('لسه مفيش مواد ليها دفعات.', style: TextStyle(color: AppColors.muted))),
        for (var i = 0; i < shown.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Semantics(
              label: '${shown[i].subject.title}: ${Money.format(shown[i].net)} جنيه',
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(
                    child: Text('${shown[i].subject.title} · ${shown[i].teacher}',
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                  ),
                  Text(hidden ? '••••' : Money.format(shown[i].net),
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: shown[i].net >= 0 ? AppColors.ink : AppColors.red)),
                ]),
                const SizedBox(height: 4),
                LayoutBuilder(
                  builder: (_, c) => Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: shown[i].net.abs() / maxAbs),
                      duration: Duration(milliseconds: 450 + i * 60),
                      curve: Curves.easeOutCubic,
                      builder: (_, v, _) => Container(
                        width: 6 + (c.maxWidth - 6) * v,
                        height: 12,
                        decoration: BoxDecoration(
                          color: shown[i].net < 0 ? AppColors.red : AppColors.chart[i % AppColors.chart.length],
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        if (data.length > shown.length)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('و${data.length - shown.length} مواد تانية في التفاصيل تحت', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
          ),
      ]),
    );
  }
}

/// Share of the total profit per subject.
class ProfitDonut extends StatelessWidget {
  final List<(Subject, int)> data;
  final String title;
  const ProfitDonut({super.key, required this.data, required this.title});

  @override
  Widget build(BuildContext context) {
    final positive = data.where((e) => e.$2 > 0).toList()..sort((a, b) => b.$2.compareTo(a.$2));
    final top = positive.take(4).toList();
    final rest = positive.skip(4).fold(0, (a, e) => a + e.$2);
    final total = positive.fold(0, (a, e) => a + e.$2);
    final slices = [
      for (var i = 0; i < top.length; i++) (top[i].$1.title, top[i].$2, AppColors.chart[i]),
      if (rest > 0) ('مواد تانية', rest, const Color(0xFFB9C4D6)),
    ];
    return AppCard(
      radius: 26,
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        if (slices.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Text('أول ما يبقى في مكسب هيظهر هنا.', style: TextStyle(color: AppColors.muted)),
          )
        else
          Row(children: [
            SizedBox(
              width: 128,
              height: 128,
              child: Stack(alignment: Alignment.center, children: [
                PieChart(PieChartData(
                  sectionsSpace: 2,
                  centerSpaceRadius: 38,
                  startDegreeOffset: -90,
                  sections: [for (final s in slices) PieChartSectionData(value: s.$2.toDouble(), color: s.$3, radius: 24, showTitle: false)],
                )),
                Column(mainAxisSize: MainAxisSize.min, children: [
                  MoneyText(total, currency: false, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                  const Text('ج.م', style: TextStyle(fontSize: 10, color: AppColors.muted)),
                ]),
              ]),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(children: [
                for (final s in slices)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(children: [
                      Container(width: 10, height: 10, decoration: BoxDecoration(color: s.$3, shape: BoxShape.circle)),
                      const SizedBox(width: 8),
                      Expanded(child: Text(s.$1, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
                      Text('${(s.$2 * 100 / total).round()}%', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.inkSoft)),
                    ]),
                  ),
              ]),
            ),
          ]),
      ]),
    );
  }
}

class _TransportCard extends StatelessWidget {
  final ProfitsData d;
  const _TransportCard({required this.d});

  @override
  Widget build(BuildContext context) {
    final store = context.read<AppStore>();
    final share = d.gross <= 0 ? 0.0 : d.transport * 100 / d.gross;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionTitle('مصاريف المواصلات', trailing: TextButton.icon(onPressed: () => showExpenseForm(context), icon: const Icon(Icons.add), label: const Text('إضافة'))),
      const SizedBox(height: 6),
      AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: AppColors.orangeTint, borderRadius: BorderRadius.circular(14)),
              child: const Icon(Icons.local_taxi_outlined, color: AppColors.orangeInk),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('اتصرف واتخصم من المكسب', style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
                MoneyText(d.transport, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.orangeInk)),
              ]),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(_pct(share), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              const Text('من المكسب', style: TextStyle(fontSize: 11, color: AppColors.muted)),
            ]),
          ]),
          if (d.transport > 0) ...[
            const SizedBox(height: 10),
            KVRow('على مواد معينة', MoneyText(d.transport - d.generalTransport)),
            KVRow('مصاريف عامة', MoneyText(d.generalTransport)),
            const Divider(),
            for (final e in d.expenses.take(20))
              InkWell(
                onTap: () => showExpenseForm(context, editing: e),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(e.note.isEmpty ? 'مواصلات' : e.note, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                        Text([shortDate(e.date), e.subjectId == null ? 'عامة' : store.subject(e.subjectId!)?.title ?? ''].join(' · '),
                            style: const TextStyle(fontSize: 11.5, color: AppColors.muted)),
                      ]),
                    ),
                    MoneyText(e.amount, prefix: '− ', style: const TextStyle(color: AppColors.red, fontWeight: FontWeight.w700)),
                  ]),
                ),
              ),
            if (d.expenses.length > 20) Text('و${d.expenses.length - 20} مصاريف أقدم', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
          ] else
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('مفيش مصاريف متسجلة. أي مصروف تضيفه بيتخصم من مكسبك.', style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
            ),
        ]),
      ),
    ]);
  }
}

class _SubjectCard extends StatelessWidget {
  final int rank;
  final SubjectProfit p;
  const _SubjectCard({required this.rank, required this.p});

  @override
  Widget build(BuildContext context) {
    String m(int v) => moneyOrHidden(context, v, currency: false);
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: rank == 1 ? AppColors.teal : AppColors.ground, borderRadius: BorderRadius.circular(10)),
            child: Text('$rank', style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.subject.title, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
              Text('${p.teacher} · ${p.sum.copies} نسخة · هامش ${_pct(p.margin)}',
                  style: const TextStyle(fontSize: 11.5, color: AppColors.muted)),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            MoneyText(p.net, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: p.net >= 0 ? AppColors.green : AppColors.red)),
            const Text('صافي المكسب', style: TextStyle(fontSize: 10.5, color: AppColors.muted)),
          ]),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          _Cell('سعر التكلفة', m(p.sum.cost)),
          _Cell('سعر البيع', m(p.sum.billed)),
          _Cell('المكسب', m(p.gross)),
        ]),
        const SizedBox(height: 6),
        Row(children: [
          _Cell('مواصلات', m(p.transport)),
          _Cell('مكسب النسخة', moneyOrHidden(context, p.perCopy, currency: false)),
          _Cell('على المدرس', m(p.sum.teacherDue)),
        ]),
      ]),
    );
  }
}

class _Cell extends StatelessWidget {
  final String label;
  final String value;
  const _Cell(this.label, this.value);

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 3),
          padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
          decoration: BoxDecoration(color: AppColors.ground, borderRadius: BorderRadius.circular(12)),
          child: Column(children: [
            Text(label, style: const TextStyle(fontSize: 10.5, color: AppColors.muted)),
            FittedBox(child: Text(value, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5))),
          ]),
        ),
      );
}

// ---------------------------------------------------------------------------

/// A paper-like profits report to share as an image or PDF, or print.
class ProfitsReportScreen extends StatefulWidget {
  const ProfitsReportScreen({super.key});

  @override
  State<ProfitsReportScreen> createState() => _ProfitsReportScreenState();
}

class _ProfitsReportScreenState extends State<ProfitsReportScreen> {
  final _key = GlobalKey();
  bool _busy = false;

  Future<Uint8List> _png() async {
    final boundary = _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final img = await boundary.toImage(pixelRatio: 3);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  }

  /// One PDF page sized to the report, so it reads exactly like the image.
  Future<Uint8List> _pdf() async {
    final png = await _png();
    final image = pw.MemoryImage(png);
    final size = _key.currentContext!.size!;
    const width = 595.0; // A4 width in points
    final height = width * size.height / size.width;
    final doc = pw.Document();
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat(width, height + 40, marginAll: 20),
      build: (_) => pw.Image(image, fit: pw.BoxFit.contain),
    ));
    return doc.save();
  }

  Future<void> _saveImage(String name) async {
    final png = await _png();
    await GalleryService.saveImage(png, name);
    if (mounted) showMessage(context, 'اتحفظت الصورة في الاستوديو — ألبوم Printora');
  }

  Future<void> _run(Future<void> Function() task) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await task();
    } catch (e) {
      if (mounted) showMessage(context, 'حصلت مشكلة: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final settings = context.watch<AppSettings>();
    final d = ProfitsData.of(store, DateTime.now());
    final name = 'تقرير-المكاسب-${DateTime.now().toIso8601String().substring(0, 10)}';
    return Scaffold(
      appBar: AppBar(title: const Text('تقرير المكاسب')),
      body: ListView(padding: const EdgeInsets.fromLTRB(14, 4, 14, 24), children: [
        RepaintBoundary(key: _key, child: _ProfitsPaper(d: d, businessName: settings.businessName)),
      ]),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: AppColors.line))),
          child: Row(children: [
            _Btn(Icons.download_outlined, 'حفظ صورة', true, () => _run(() => _saveImage(name))),
            _Btn(Icons.share_outlined, 'مشاركة', false, () => _run(() async {
                  final f = await StatementPdf.saveTemp(await _png(), '$name.png');
                  await SharePlus.instance.share(ShareParams(files: [XFile(f.path)]));
                })),
            _Btn(Icons.picture_as_pdf_outlined, 'PDF', false, () => _run(() async {
                  final f = await StatementPdf.saveTemp(await _pdf(), '$name.pdf');
                  await SharePlus.instance.share(ShareParams(files: [XFile(f.path)]));
                })),
            _Btn(Icons.print_outlined, 'طباعة', false, () => _run(() async {
                  final bytes = await _pdf();
                  await Printing.layoutPdf(name: name, onLayout: (_) async => bytes);
                })),
          ]),
        ),
      ),
    );
  }
}

class _Btn extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool primary;
  final VoidCallback onTap;
  const _Btn(this.icon, this.label, this.primary, this.onTap);

  @override
  Widget build(BuildContext context) => Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Material(
            color: primary ? AppColors.navy : AppColors.ground,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: onTap,
              child: SizedBox(
                height: 56,
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(icon, color: primary ? Colors.white : AppColors.ink, size: 21),
                  const SizedBox(height: 3),
                  Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: primary ? Colors.white : AppColors.ink)),
                ]),
              ),
            ),
          ),
        ),
      );
}

class _ProfitsPaper extends StatelessWidget {
  final ProfitsData d;
  final String businessName;
  const _ProfitsPaper({required this.d, required this.businessName});

  @override
  Widget build(BuildContext context) {
    const small = TextStyle(fontSize: 10.5, color: AppColors.muted);
    const head = TextStyle(fontSize: 10, fontWeight: FontWeight.w700);
    const cell = TextStyle(fontSize: 10);
    Widget num(String t, {TextStyle style = cell, double w = 44}) => SizedBox(
          width: w,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(t, style: style),
          ),
        );
    final now = DateTime.now();
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), boxShadow: cardShadow),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.only(bottom: 10),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.navy, width: 2))),
          child: Row(children: [
            const AppLogo(size: 44),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(businessName.isEmpty ? appName : businessName, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                const Text('تقرير المكاسب', style: TextStyle(fontSize: 12, color: AppColors.navy, fontWeight: FontWeight.w600)),
              ]),
            ),
            Text(longDate(now), style: small),
          ]),
        ),
        const SizedBox(height: 12),
        Row(children: [
          _PaperBox('صافي المكسب', Money.format(d.net), AppColors.green),
          const SizedBox(width: 6),
          _PaperBox('هامش الربح', _pct(d.margin), AppColors.navy),
          const SizedBox(width: 6),
          _PaperBox('مكسب ${monthName(now.month)}', Money.format(d.monthNet), AppColors.tealDeep),
        ]),
        const SizedBox(height: 10),
        _Line('إجمالي سعر البيع (${d.copies} نسخة)', '${Money.format(d.billed)} ج.م'),
        _Line('إجمالي سعر التكلفة', '${Money.format(d.cost)} ج.م'),
        _Line('إجمالي المكسب قبل المواصلات', '${Money.format(d.gross)} ج.م', bold: true, color: AppColors.green),
        _Line('مصاريف المواصلات', '− ${Money.format(d.transport)} ج.م', color: AppColors.red),
        _Line('صافي المكسب', '${Money.format(d.net)} ج.م', bold: true, color: AppColors.green),
        if (d.best != null) ...[
          const SizedBox(height: 8),
          Text('أعلى مادة: ${d.best!.subject.title} (${d.best!.teacher}) · ${Money.format(d.best!.net)} ج.م', style: const TextStyle(fontSize: 11, color: AppColors.green, fontWeight: FontWeight.w600)),
          if (d.worst != null)
            Text('أقل مادة: ${d.worst!.subject.title} (${d.worst!.teacher}) · ${Money.format(d.worst!.net)} ج.م',
                style: const TextStyle(fontSize: 11, color: AppColors.orangeInk, fontWeight: FontWeight.w600)),
        ],
        const SizedBox(height: 12),
        const Text('الأرباح حسب المادة', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Container(
          color: AppColors.ground,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Row(children: [
            const Expanded(child: Text('المادة / المدرس', style: head)),
            num('التكلفة', style: head),
            num('البيع', style: head),
            num('المكسب', style: head),
            num('الصافي', style: head, w: 48),
          ]),
        ),
        for (final p in d.subjects)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.lineSoft))),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.subject.title, style: cell.copyWith(fontWeight: FontWeight.w600)),
                  Text('${p.teacher} · ${p.sum.copies} نسخة · نقل ${Money.format(p.transport)}',
                      style: const TextStyle(fontSize: 9, color: AppColors.muted)),
                ]),
              ),
              num(Money.format(p.sum.cost)),
              num(Money.format(p.sum.billed)),
              num(Money.format(p.gross), style: cell.copyWith(fontWeight: FontWeight.w700, color: p.gross >= 0 ? AppColors.green : AppColors.red)),
              num(Money.format(p.net), style: cell.copyWith(fontWeight: FontWeight.w700, color: p.net >= 0 ? AppColors.green : AppColors.red), w: 48),
            ]),
          ),
        if (d.generalTransport > 0)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.lineSoft))),
            child: Row(children: [
              const Expanded(child: Text('مواصلات عامة', style: TextStyle(fontSize: 10, color: AppColors.muted))),
              num(''),
              num(''),
              num(''),
              num('− ${Money.format(d.generalTransport)}', style: cell.copyWith(color: AppColors.red), w: 48),
            ]),
          ),
        Container(
          color: AppColors.ground,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Row(children: [
            Expanded(child: Text('الإجمالي العام · ${d.copies} نسخة', style: cell.copyWith(fontWeight: FontWeight.w700))),
            num(Money.format(d.cost), style: head),
            num(Money.format(d.billed), style: head),
            num(Money.format(d.gross), style: head.copyWith(color: AppColors.green)),
            num(Money.format(d.net), style: head.copyWith(color: AppColors.green), w: 48),
          ]),
        ),
        if (d.teachers.isNotEmpty) ...[
          const SizedBox(height: 12),
          const Text('الأرباح حسب المدرس', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Container(
            color: AppColors.ground,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: Row(children: [
              const Expanded(child: Text('المدرس', style: head)),
              num('التكلفة', style: head),
              num('البيع', style: head),
              num('المكسب', style: head),
              num('الصافي', style: head, w: 48),
            ]),
          ),
          for (final t in d.teachers)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.lineSoft))),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t.name, style: cell.copyWith(fontWeight: FontWeight.w600)),
                    Text('${t.subjects.length} ${t.subjects.length == 1 ? 'مادة' : 'مواد'} · ${t.copies} نسخة · هامش ${_pct(t.margin)}',
                        style: const TextStyle(fontSize: 9, color: AppColors.muted)),
                  ]),
                ),
                num(Money.format(t.cost)),
                num(Money.format(t.billed)),
                num(Money.format(t.gross), style: cell.copyWith(fontWeight: FontWeight.w700, color: t.gross >= 0 ? AppColors.green : AppColors.red)),
                num(Money.format(t.net), style: cell.copyWith(fontWeight: FontWeight.w700, color: t.net >= 0 ? AppColors.green : AppColors.red), w: 48),
              ]),
            ),
        ],
        if (d.expenses.isNotEmpty) ...[
          const SizedBox(height: 12),
          const Text('مصاريف المواصلات', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          for (final e in d.expenses.take(25))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 6),
              child: Row(children: [
                Expanded(child: Text('${shortDate(e.date)} · ${e.note.isEmpty ? 'مواصلات' : e.note}', style: const TextStyle(fontSize: 10.5))),
                Text('− ${Money.format(e.amount)}', style: const TextStyle(fontSize: 10.5, color: AppColors.red, fontWeight: FontWeight.w600)),
              ]),
            ),
        ],
        const SizedBox(height: 12),
        const Text('$appName · Developed by $developerName', textAlign: TextAlign.center, textDirection: TextDirection.ltr, style: small),
      ]),
    );
  }
}

class _PaperBox extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _PaperBox(this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          decoration: BoxDecoration(color: AppColors.ground, borderRadius: BorderRadius.circular(8)),
          child: Column(children: [
            Text(label, style: const TextStyle(fontSize: 10, color: AppColors.muted)),
            FittedBox(child: Text(value, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: color))),
          ]),
        ),
      );
}

class _Line extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;
  final Color? color;
  const _Line(this.label, this.value, {this.bold = false, this.color});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2.5, horizontal: 2),
        child: Row(children: [
          Expanded(child: Text(label, style: TextStyle(fontSize: 12, fontWeight: bold ? FontWeight.w700 : FontWeight.w400))),
          Text(value, style: TextStyle(fontSize: 12, fontWeight: bold ? FontWeight.w700 : FontWeight.w600, color: color)),
        ]),
      );
}
