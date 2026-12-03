import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/store.dart';
import '../../services/backup_service.dart';
import '../../services/settings.dart';
import '../widgets/common.dart';
import 'add_batch_screen.dart';
import 'home_shell.dart';
import 'notifications_screen.dart';
import 'settings_screen.dart';
import 'subject_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final settings = context.watch<AppSettings>();
    final now = DateTime.now();
    final d = store.dashboard(now);

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () => store.checkAlerts(now: DateTime.now(), overdueDays: settings.overdueDays, shopLateDays: settings.shopLateDays),
        child: ListView(
          padding: const EdgeInsets.only(bottom: 120),
          children: [
            _Header(profit: d.monthProfit, now: now),
            Transform.translate(
              offset: const Offset(0, -40),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _StatsGrid(d: d),
                  const SizedBox(height: 18),
                  const _QuickActions(),
                  const SizedBox(height: 18),
                  _ProfitBars(data: store.profitLastMonths(now)),
                  const SizedBox(height: 18),
                  _ProfitDonut(data: store.profitBySubject(now), month: now),
                  const SizedBox(height: 18),
                  const _FollowUps(),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final int profit;
  final DateTime now;
  const _Header({required this.profit, required this.now});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<AppSettings>();
    final store = context.watch<AppStore>();
    final backup = context.watch<BackupService>();
    final name = settings.businessName.isEmpty ? 'أستاذ' : settings.businessName;
    return CurvedHeader(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 62),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          InitialAvatar(name, bg: AppColors.teal, fg: AppColors.navyInk, size: 46),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${greeting(now)} يا ${settings.businessName.isEmpty ? 'أستاذ' : settings.businessName}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w600)),
              Text(dayDate(now), style: const TextStyle(color: AppColors.onNavyMuted, fontSize: 12)),
            ]),
          ),
          RoundIconButton(
            icon: Icons.notifications_none_rounded,
            tooltip: 'الإشعارات',
            badge: store.unreadNotices,
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen())),
          ),
          const SizedBox(width: 8),
          RoundIconButton(
            icon: Icons.tune_rounded,
            tooltip: 'الإعدادات',
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
          ),
        ]),
        const SizedBox(height: 22),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('صافي مكسبك في ${monthName(now.month)}', style: const TextStyle(color: AppColors.onNavyMuted, fontSize: 13)),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: MoneyText(profit, style: const TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w600, height: 1.15)),
              ),
              const SizedBox(height: 4),
              _SyncLine(backup: backup, settings: settings),
            ]),
          ),
          Material(
            color: Colors.white.withValues(alpha: 0.12),
            shape: const CircleBorder(side: BorderSide(color: Colors.white24)),
            child: IconButton(
              tooltip: settings.hideBalances ? 'إظهار الأرصدة' : 'إخفاء الأرصدة',
              onPressed: () => settings.hideBalances = !settings.hideBalances,
              icon: Icon(settings.hideBalances ? Icons.visibility_off_outlined : Icons.visibility_outlined, color: Colors.white),
            ),
          ),
        ]),
      ]),
    );
  }
}

class _SyncLine extends StatelessWidget {
  final BackupService backup;
  final AppSettings settings;
  const _SyncLine({required this.backup, required this.settings});

  @override
  Widget build(BuildContext context) {
    final (IconData icon, Color color, String text) = switch (backup.state) {
      SyncState.off => (Icons.cloud_off_outlined, const Color(0xFFFFC9A8), 'المزامنة مع Drive مقفولة'),
      SyncState.syncing => (Icons.cloud_upload_outlined, AppColors.mint, 'جاري الرفع على Drive...'),
      SyncState.error => (Icons.cloud_off_outlined, const Color(0xFFFFC9A8), 'الرفع وقف، هيحاول تاني لوحده'),
      SyncState.needsSignIn => (Icons.cloud_off_outlined, const Color(0xFFFFC9A8), 'سجل دخول جوجل من الإعدادات'),
      _ => (
          Icons.cloud_done_outlined,
          AppColors.mint,
          settings.lastBackup == null ? 'متصل بـ Google Drive' : 'متزامن مع Drive ${relativeDay(settings.lastBackup!)} ${timeOf(settings.lastBackup!)}'
        ),
    };
    return InkWell(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 6),
        Flexible(child: Text(text, style: TextStyle(color: color, fontSize: 12), overflow: TextOverflow.ellipsis)),
      ]),
    );
  }
}

class _StatsGrid extends StatelessWidget {
  final DashboardStats d;
  const _StatsGrid({required this.d});

  @override
  Widget build(BuildContext context) {
    final diff = d.monthCopies - d.prevMonthCopies;
    final tiles = [
      _Stat('ليك عند المدرسين', d.teacherDue, true, d.teachersOwing == 0 ? 'كله خالص' : '${plural(d.teachersOwing, 'مدرس', 'مدرسين')} عليهم فلوس', 'ج',
          AppColors.tealTint, AppColors.tealDeep, () => HomeShell.switchTab(context, 1)),
      _Stat('عليك للمطبعة', d.shopDue, true, d.shopDue <= 0 ? 'مفيش عليك حاجة' : 'من الإجمالي', 'م', const Color(0xEBFFFFFF), AppColors.blue,
          () => HomeShell.switchTab(context, 2)),
      _Stat('نسخ الشهر', d.monthCopies, false, '${diff >= 0 ? '+' : ''}$diff عن الشهر اللي فات', 'ن', AppColors.skyTint, AppColors.blueDeep,
          () => HomeShell.switchTab(context, 3)),
      _Stat('مواد مفتوحة', d.openSubjects, false, 'بتتقفل لوحدها لما تخلص', 'ك', AppColors.purpleTint, AppColors.purple, () => HomeShell.switchTab(context, 1)),
    ];
    return GridView.count(
      padding: EdgeInsets.zero,
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 1.25,
      children: [for (final t in tiles) t],
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final int value;
  final bool money;
  final String note;
  final String glyph;
  final Color bg;
  final Color ink;
  final VoidCallback onTap;
  const _Stat(this.label, this.value, this.money, this.note, this.glyph, this.bg, this.ink, this.onTap);

  @override
  Widget build(BuildContext context) {
    final hidden = context.select<AppSettings, bool>((s) => s.hideBalances);
    return AppCard(
      color: bg,
      radius: 22,
      onTap: onTap,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.75), borderRadius: BorderRadius.circular(12)),
          alignment: Alignment.center,
          child: Text(glyph, style: TextStyle(color: ink, fontWeight: FontWeight.w700, fontSize: 16)),
        ),
        const Spacer(),
        Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.inkSoft)),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            money ? (hidden ? '••••' : Money.format(value)) : (hidden && money ? '••••' : '$value'),
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w600, height: 1.2),
          ),
        ),
        Text(note, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: ink)),
      ]),
    );
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions();

  @override
  Widget build(BuildContext context) {
    void push(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));
    final actions = [
      ('دفعة تصوير', Icons.note_add_outlined, AppColors.tealTint, AppColors.tealDeep, () => push(const AddBatchScreen())),
      ('تحصيل فلوس', Icons.account_balance_wallet_outlined, AppColors.skyTint, AppColors.blueDeep, () => pickSubjectAndPay(context)),
      ('استلام مطبعة', Icons.inventory_2_outlined, AppColors.purpleTint, AppColors.purple, () => HomeShell.switchTab(context, 2)),
      ('كشف حساب', Icons.query_stats_rounded, AppColors.orangeTint, AppColors.orangeInk, () => HomeShell.switchTab(context, 3)),
      ('المدرسين', Icons.people_outline, AppColors.skyTint, AppColors.blueDeep, () => HomeShell.switchTab(context, 1)),
      ('نسخة احتياطية', Icons.cloud_upload_outlined, AppColors.tealTint, AppColors.tealDeep, () => push(const SettingsScreen())),
    ];
    return AppCard(
      radius: 26,
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
      child: GridView.count(
        padding: EdgeInsets.zero,
        crossAxisCount: 3,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 10,
        childAspectRatio: 1.05,
        children: [
          for (final (label, icon, bg, ink, onTap) in actions)
            InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: onTap,
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
                  child: Icon(icon, color: ink, size: 28),
                ),
                const SizedBox(height: 8),
                Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
              ]),
            ),
        ],
      ),
    );
  }
}

class _ProfitBars extends StatelessWidget {
  final List<(DateTime, int)> data;
  const _ProfitBars({required this.data});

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

class _ProfitDonut extends StatelessWidget {
  final List<(Subject, int)> data;
  final DateTime month;
  const _ProfitDonut({required this.data, required this.month});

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

/// Teachers who are late paying, and batches waiting at the print shop.
class _FollowUps extends StatelessWidget {
  const _FollowUps();

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final settings = context.watch<AppSettings>();
    final now = DateTime.now();
    final items = <Widget>[];

    final late = <(Subject, DateTime)>[];
    for (final s in store.subjects) {
      final since = store.teacherOwesSince(s.id!);
      if (since != null && now.difference(since).inDays >= settings.overdueDays) late.add((s, since));
    }
    late.sort((a, b) => a.$2.compareTo(b.$2));
    for (final (s, since) in late.take(3)) {
      final t = store.teacher(s.teacherId);
      items.add(_FollowTile(
        icon: Icons.schedule_rounded,
        bg: AppColors.redTint,
        fg: AppColors.red,
        title: t?.name ?? '',
        subtitle: 'عليه ${moneyOrHidden(context, store.summary(s.id!).teacherDue)} · ${s.title} · من ${now.difference(since).inDays} يوم',
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SubjectScreen(subjectId: s.id!))),
      ));
    }
    final pending = store.batches.where((b) => b.stage.index < BatchStage.received.index).toList()..sort((a, b) => a.orderedAt.compareTo(b.orderedAt));
    for (final b in pending.take(3)) {
      final s = store.subject(b.subjectId);
      final days = now.difference(b.atShopAt ?? b.orderedAt).inDays;
      items.add(_FollowTile(
        icon: Icons.print_outlined,
        bg: AppColors.purpleSoft,
        fg: AppColors.purple,
        title: '${store.batchLabel(b)} · ${s?.title ?? ''}',
        subtitle: days == 0 ? 'اتبعتت للمطبعة النهارده' : 'في المطبعة من $days يوم',
        onTap: () => HomeShell.switchTab(context, 2),
      ));
    }
    final toDeliver = store.awaitingDelivery();
    for (final b in toDeliver.take(2)) {
      final s = store.subject(b.subjectId);
      items.add(_FollowTile(
        icon: Icons.local_shipping_outlined,
        bg: AppColors.tealSoft,
        fg: AppColors.tealDeep,
        title: 'تسليم ${store.batchLabel(b)} · ${s?.title ?? ''}',
        subtitle: 'استلمتها من المطبعة ومستنية تتسلم للمدرس',
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SubjectScreen(subjectId: b.subjectId))),
      ));
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionTitle('محتاج متابعة',
          trailing: TextButton(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen())), child: const Text('الكل'))),
      const SizedBox(height: 6),
      if (items.isEmpty)
        const AppCard(
          child: Row(children: [
            Icon(Icons.check_circle_outline, color: AppColors.green),
            SizedBox(width: 10),
            Expanded(child: Text('كله تمام، مفيش حاجة متأخرة.')),
          ]),
        )
      else
        for (final w in items) Padding(padding: const EdgeInsets.only(bottom: 10), child: w),
    ]);
  }
}

class _FollowTile extends StatelessWidget {
  final IconData icon;
  final Color bg;
  final Color fg;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  const _FollowTile({required this.icon, required this.bg, required this.fg, required this.title, required this.subtitle, required this.onTap});

  @override
  Widget build(BuildContext context) => AppCard(
        onTap: onTap,
        child: Row(children: [
          Container(width: 44, height: 44, decoration: BoxDecoration(color: bg, shape: BoxShape.circle), child: Icon(icon, color: fg, size: 21)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(subtitle, maxLines: 2, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: fg)),
            ]),
          ),
          const Icon(Icons.chevron_left_rounded, color: AppColors.muted),
        ]),
      );
}
