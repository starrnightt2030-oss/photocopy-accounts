import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/store.dart';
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

/// Profit per subject and in total. The only screen (with Settings) that shows
/// print shop costs next to teacher prices.
class ProfitsScreen extends StatelessWidget {
  const ProfitsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final now = DateTime.now();
    final rows = [
      for (final s in store.subjects)
        if (store.summary(s.id!).batchCount > 0) (s, store.summary(s.id!)),
    ]..sort((a, b) => b.$2.profit.compareTo(a.$2.profit));
    final totalBilled = rows.fold(0, (a, r) => a + r.$2.billed);
    final totalCost = rows.fold(0, (a, r) => a + r.$2.cost);
    final totalExpenses = store.expensesTotal();
    final totalProfit = totalBilled - totalCost - totalExpenses;
    final monthProfit = store.netProfit(month: now);
    final expenses = store.expenses.reversed.toList();

    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          CurvedHeader(
            padding: const EdgeInsets.fromLTRB(12, 8, 20, 22),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Row(children: [
                BackButton(color: Colors.white),
                Text('المكاسب', style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w600)),
              ]),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('صافي المكسب الكلي', style: TextStyle(color: AppColors.onNavyMuted, fontSize: 13)),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: MoneyText(totalProfit, style: const TextStyle(color: Colors.white, fontSize: 36, fontWeight: FontWeight.w600, height: 1.2)),
                  ),
                  const SizedBox(height: 4),
                  Row(children: [
                    Text('مكسب ${monthName(now.month)} ', style: const TextStyle(color: AppColors.onNavyMuted, fontSize: 12.5)),
                    MoneyText(monthProfit, style: const TextStyle(color: AppColors.mint, fontSize: 12.5, fontWeight: FontWeight.w700)),
                  ]),
                ]),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              AppCard(
                child: Column(children: [
                  KVRow('حساب المدرسين', MoneyText(totalBilled)),
                  KVRow('تكلفة المطبعة', MoneyText(totalCost, prefix: '− ')),
                  KVRow('مصاريف النقل', MoneyText(totalExpenses, prefix: '− ')),
                  const Divider(),
                  KVRow('صافي المكسب', MoneyText(totalProfit, style: TextStyle(color: totalProfit >= 0 ? AppColors.green : AppColors.red)), bold: true),
                ]),
              ),
              const SizedBox(height: 18),
              ProfitBars(data: store.profitLastMonths(now)),
              const SizedBox(height: 18),
              ProfitDonut(data: store.profitBySubject(now), month: now),
              const SizedBox(height: 18),
              SectionTitle('مصاريف النقل',
                  trailing: TextButton.icon(onPressed: () => showExpenseForm(context), icon: const Icon(Icons.add), label: const Text('إضافة'))),
              const SizedBox(height: 6),
              if (expenses.isEmpty)
                const AppCard(child: Text('مفيش مصاريف نقل متسجلة. أي مصروف تضيفه بيتخصم من مكسبك.', style: TextStyle(color: AppColors.muted)))
              else
                AppCard(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Column(children: [
                    for (final e in expenses.take(30))
                      ListTile(
                        dense: true,
                        onTap: () => showExpenseForm(context, editing: e),
                        leading: const Icon(Icons.local_taxi_outlined, color: AppColors.orangeInk),
                        title: Text(e.note.isEmpty ? 'مصاريف نقل' : e.note, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text([shortDate(e.date), if (e.subjectId != null) store.subject(e.subjectId!)?.title ?? ''].join(' · ')),
                        trailing: MoneyText(e.amount, prefix: '− ', style: const TextStyle(color: AppColors.red, fontWeight: FontWeight.w700)),
                      ),
                  ]),
                ),
              const SizedBox(height: 18),
              const SectionTitle('مكسب كل مادة'),
              const SizedBox(height: 6),
              if (rows.isEmpty)
                const EmptyState(icon: Icons.savings_outlined, title: 'لسه مفيش دفعات', body: 'أول ما تضيف دفعة تصوير هيظهر مكسبها هنا.')
              else
                for (final (s, sum) in rows)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: AppCard(
                      child: Row(children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(s.title, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
                            Text(store.teacher(s.teacherId)?.name ?? '', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                            const SizedBox(height: 4),
                            Text(
                              [
                                '${sum.copies} نسخة',
                                'حساب ${moneyOrHidden(context, sum.billed, currency: false)}',
                                'تكلفة ${moneyOrHidden(context, sum.cost, currency: false)}',
                                if (store.expensesOf(s.id!) > 0) 'نقل ${moneyOrHidden(context, store.expensesOf(s.id!), currency: false)}',
                              ].join(' · '),
                              style: const TextStyle(fontSize: 11.5, color: AppColors.inkSoft),
                            ),
                          ]),
                        ),
                        const SizedBox(width: 8),
                        MoneyText(sum.profit - store.expensesOf(s.id!),
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: sum.profit - store.expensesOf(s.id!) >= 0 ? AppColors.green : AppColors.red)),
                      ]),
                    ),
                  ),
            ]),
          ),
        ],
      ),
    );
  }
}

class ProfitBars extends StatelessWidget {
  final List<(DateTime, int)> data;
  const ProfitBars({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    final hidden = context.select<AppSettings, bool>((s) => s.hideBalances);
    final maxV = data.map((e) => e.$2).fold(0, (a, b) => b > a ? b : a);
    return AppCard(
      radius: 26,
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Expanded(child: Text('مكسبك آخر 6 شهور', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: AppColors.ground, borderRadius: BorderRadius.circular(13)),
            child: const Text('بالجنيه', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.inkSoft)),
          ),
        ]),
        const SizedBox(height: 14),
        SizedBox(
          height: 150,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (var i = 0; i < data.length; i++)
              Expanded(
                child: Semantics(
                  label: '${monthName(data[i].$1.month)}: ${Money.format(data[i].$2)} جنيه',
                  child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                    FittedBox(
                      child: Text(hidden ? '•' : _short(data[i].$2), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.inkSoft)),
                    ),
                    const SizedBox(height: 4),
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: maxV <= 0 ? 0 : (data[i].$2.clamp(0, maxV) / maxV)),
                      duration: Duration(milliseconds: 500 + i * 80),
                      curve: Curves.easeOutCubic,
                      builder: (_, v, _) => Container(
                        width: 28,
                        height: 4 + 96 * v,
                        decoration: BoxDecoration(color: AppColors.chart[(i + 3) % AppColors.chart.length], borderRadius: const BorderRadius.vertical(top: Radius.circular(10), bottom: Radius.circular(6))),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(monthName(data[i].$1.month).substring(0, 3), style: const TextStyle(fontSize: 11, color: AppColors.muted)),
                  ]),
                ),
              ),
          ]),
        ),
      ]),
    );
  }

  static String _short(int piasters) {
    final pounds = piasters / 100;
    if (pounds.abs() >= 1000) return '${(pounds / 1000).toStringAsFixed(pounds.abs() >= 10000 ? 0 : 1)}k';
    return pounds.toStringAsFixed(0);
  }
}

class ProfitDonut extends StatelessWidget {
  final List<(Subject, int)> data;
  final DateTime month;
  const ProfitDonut({super.key, required this.data, required this.month});

  @override
  Widget build(BuildContext context) {
    final positive = data.where((e) => e.$2 > 0).toList();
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
        Text('المكسب حسب المادة · ${monthName(month.month)}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        if (slices.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Text('لسه مفيش دفعات الشهر ده. أول ما تضيف دفعة هتظهر هنا.', style: TextStyle(color: AppColors.muted)),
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

