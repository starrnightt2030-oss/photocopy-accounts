import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/store.dart';
import '../widgets/common.dart';
import 'forms.dart';
import 'teacher_screen.dart';

enum _Filter { all, owing, clear }

class TeachersScreen extends StatefulWidget {
  const TeachersScreen({super.key});

  @override
  State<TeachersScreen> createState() => _TeachersScreenState();
}

class _TeachersScreenState extends State<TeachersScreen> {
  _Filter _filter = _Filter.all;
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final total = store.teachers.fold(0, (a, t) => a + store.teacherDue(t.id!).clamp(0, 1 << 40));
    final list = store.teachers.where((t) {
      final due = store.teacherDue(t.id!);
      if (_filter == _Filter.owing && due <= 0) return false;
      if (_filter == _Filter.clear && due > 0) return false;
      if (_q.isEmpty) return true;
      final hay = [t.name, t.phone, for (final s in store.subjectsOf(t.id!)) s.title].join(' ');
      return hay.contains(_q);
    }).toList()
      ..sort((a, b) => store.teacherDue(b.id!).compareTo(store.teacherDue(a.id!)));

    return Scaffold(
      body: Column(children: [
        CurvedHeader(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('المدرسين', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w600)),
                  Row(children: [
                    Text('${store.teachers.length} مدرس · ليك عندهم ', style: const TextStyle(color: AppColors.onNavyMuted, fontSize: 13)),
                    MoneyText(total, style: const TextStyle(color: AppColors.onNavyMuted, fontSize: 13)),
                  ]),
                ]),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.teal, foregroundColor: AppColors.navyInk, minimumSize: const Size(0, 44)),
                onPressed: () async {
                  final t = await showTeacherForm(context);
                  if (t != null && context.mounted) {
                    Navigator.push(context, MaterialPageRoute(builder: (_) => TeacherScreen(teacherId: t.id!, askForSubjects: true)));
                  }
                },
                icon: const Icon(Icons.add),
                label: const Text('مدرس جديد'),
              ),
            ]),
            const SizedBox(height: 14),
            TextField(
              onChanged: (v) => setState(() => _q = v.trim()),
              decoration: const InputDecoration(
                hintText: 'دور بالاسم أو المادة أو الصف',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(16)), borderSide: BorderSide.none),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(16)), borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: 12),
            FilterChips<_Filter>(
              onDark: true,
              value: _filter,
              onChanged: (f) => setState(() => _filter = f),
              options: const [(_Filter.all, 'الكل'), (_Filter.owing, 'عليهم فلوس'), (_Filter.clear, 'خالصين')],
            ),
          ]),
        ),
        Expanded(
          child: store.teachers.isEmpty
              ? EmptyState(
                  icon: Icons.people_outline,
                  title: 'لسه مفيش مدرسين',
                  body: 'ضيف أول مدرس، وبعدين ضيف له المادة وأول دفعة تصوير.',
                  action: FilledButton(
                      style: FilledButton.styleFrom(minimumSize: const Size(180, 48)), onPressed: () async {
                        final t = await showTeacherForm(context);
                        if (t != null && context.mounted) {
                          Navigator.push(context, MaterialPageRoute(builder: (_) => TeacherScreen(teacherId: t.id!, askForSubjects: true)));
                        }
                      },
                      child: const Text('إضافة مدرس')),
                )
              : list.isEmpty
                  ? const EmptyState(icon: Icons.search_off, title: 'مفيش نتايج')
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(18, 16, 18, 120),
                      itemCount: list.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (_, i) => _TeacherCard(teacher: list[i]),
                    ),
        ),
      ]),
    );
  }
}

class _TeacherCard extends StatelessWidget {
  final Teacher teacher;
  const _TeacherCard({required this.teacher});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final subjects = store.subjectsOf(teacher.id!);
    final due = store.teacherDue(teacher.id!);
    return AppCard(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TeacherScreen(teacherId: teacher.id!))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          InitialAvatar(teacher.name, bg: due > 0 ? AppColors.skyTint : AppColors.lineSoft),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(teacher.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              due > 0
                  ? MoneyText(due, prefix: 'عليه ', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.red))
                  : Text(due < 0 ? 'ليه رصيد ${Money.format(-due)} ج.م' : 'الحساب خالص',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.green)),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${store.teacherCopies(teacher.id!)}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            const Text('نسخة', style: TextStyle(fontSize: 11, color: AppColors.muted)),
          ]),
        ]),
        if (subjects.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final s in subjects)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: s.closed ? AppColors.lineSoft : AppColors.purpleSoft, borderRadius: BorderRadius.circular(13)),
                child: Text(s.closed ? '${s.title} · مقفولة' : s.title,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: s.closed ? AppColors.muted : AppColors.purple)),
              ),
          ]),
        ],
      ]),
    );
  }
}
