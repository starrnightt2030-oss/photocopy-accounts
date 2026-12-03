import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/store.dart';
import '../widgets/common.dart';
import 'settings_screen.dart';
import 'subject_screen.dart';

enum _NFilter { all, money, shop, other }

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  _NFilter _filter = _NFilter.all;

  bool _match(AppNotice n) => switch (_filter) {
        _NFilter.all => true,
        _NFilter.money => n.type == NoticeType.overdueTeacher || n.type == NoticeType.payment || n.type == NoticeType.subjectClosed,
        _NFilter.shop => n.type == NoticeType.lateAtShop,
        _NFilter.other => n.type == NoticeType.backup,
      };

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final list = store.notices.where(_match).toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('الإشعارات'),
        actions: [if (store.unreadNotices > 0) TextButton(onPressed: store.markAllRead, child: const Text('قراءة الكل'))],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
          child: FilterChips<_NFilter>(
            value: _filter,
            onChanged: (v) => setState(() => _filter = v),
            options: const [(_NFilter.all, 'الكل'), (_NFilter.money, 'الفلوس'), (_NFilter.shop, 'المطبعة'), (_NFilter.other, 'النسخ الاحتياطي')],
          ),
        ),
        Expanded(
          child: list.isEmpty
              ? const EmptyState(icon: Icons.notifications_none_rounded, title: 'مفيش إشعارات هنا')
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
                    final n = list[i];
                    final (IconData icon, Color bg, Color fg) = switch (n.type) {
                      NoticeType.overdueTeacher => (Icons.schedule_rounded, AppColors.redTint, AppColors.red),
                      NoticeType.lateAtShop => (Icons.print_outlined, AppColors.purpleSoft, AppColors.purple),
                      NoticeType.subjectClosed => (Icons.task_alt_rounded, AppColors.tealSoft, AppColors.tealDeep),
                      NoticeType.backup => (Icons.cloud_done_outlined, AppColors.skyTint, AppColors.blueDeep),
                      NoticeType.payment => (Icons.payments_outlined, AppColors.greenTint, AppColors.green),
                    };
                    return AppCard(
                      color: n.read ? const Color(0xFFF2F6FA) : Colors.white,
                      onTap: () {
                        store.markRead(n);
                        if (n.type == NoticeType.backup) {
                          Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen()));
                        } else if (n.subjectId != null && store.subject(n.subjectId!) != null) {
                          Navigator.push(context, MaterialPageRoute(builder: (_) => SubjectScreen(subjectId: n.subjectId!)));
                        }
                      },
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Container(width: 40, height: 40, decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)), child: Icon(icon, color: fg, size: 20)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              Expanded(child: Text(n.title, style: const TextStyle(fontWeight: FontWeight.w600))),
                              Text(relativeDay(n.createdAt), style: const TextStyle(fontSize: 11, color: AppColors.muted)),
                            ]),
                            const SizedBox(height: 3),
                            Text(n.body, style: const TextStyle(fontSize: 13, color: AppColors.inkSoft, height: 1.5)),
                          ]),
                        ),
                        if (!n.read)
                          Container(margin: const EdgeInsetsDirectional.only(start: 8, top: 6), width: 8, height: 8, decoration: const BoxDecoration(color: AppColors.red, shape: BoxShape.circle)),
                      ]),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}
