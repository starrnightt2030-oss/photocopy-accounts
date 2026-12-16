import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme.dart';
import '../../data/store.dart';
import '../widgets/common.dart';
import 'forms.dart';
import 'reports_screen.dart';
import 'subject_screen.dart';

/// One teacher: their subjects with balances.
class TeacherScreen extends StatefulWidget {
  final int teacherId;

  /// Right after adding a new teacher: ask for their subjects straight away.
  final bool askForSubjects;
  const TeacherScreen({super.key, required this.teacherId, this.askForSubjects = false});

  @override
  State<TeacherScreen> createState() => _TeacherScreenState();
}

class _TeacherScreenState extends State<TeacherScreen> {
  int get teacherId => widget.teacherId;

  @override
  void initState() {
    super.initState();
    if (widget.askForSubjects) WidgetsBinding.instance.addPostFrameCallback((_) => _addSubjects());
  }

  /// Adds a subject, then offers to add another one, until the user says no.
  Future<void> _addSubjects() async {
    while (true) {
      if (!mounted) return;
      final s = await showSubjectForm(context, teacherId: teacherId);
      if (s == null || !mounted) return;
      final more = await confirm(context, 'اتضافت المادة', 'تضيف مادة تانية للمدرس ده؟', ok: 'مادة تانية');
      if (!more) return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final t = store.teacher(teacherId);
    if (t == null) return const Scaffold();
    final subjects = store.subjectsOf(teacherId)..sort((a, b) => a.closed == b.closed ? b.createdAt.compareTo(a.createdAt) : (a.closed ? 1 : -1));
    var billed = 0, paid = 0;
    for (final s in subjects) {
      final sum = store.summary(s.id!);
      billed += sum.billed;
      paid += sum.teacherPaid;
    }

    return Scaffold(
      body: Column(children: [
        CurvedHeader(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const BackButton(color: Colors.white),
              Expanded(child: Text(t.name, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w600))),
              if (t.phone.isNotEmpty)
                RoundIconButton(icon: Icons.call_outlined, tooltip: 'اتصال', onPressed: () => launchUrl(Uri.parse('tel:${t.phone}'))),
              const SizedBox(width: 6),
              RoundIconButton(
                icon: Icons.description_outlined,
                tooltip: 'كشف حساب المدرس',
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ReportsScreen(initialTeacherId: teacherId))),
              ),
              const SizedBox(width: 6),
              PopupMenuButton<String>(
                iconColor: Colors.white,
                onSelected: (v) async {
                  if (v == 'edit') await showTeacherForm(context, teacher: t);
                  if (v == 'delete' && context.mounted) {
                    if (await confirm(context, 'حذف المدرس', 'هيتحذف ${t.name} وكل مواده ودفعاته وفلوسه. متأكد؟', ok: 'حذف', danger: true)) {
                      await store.deleteTeacher(teacherId);
                      if (context.mounted) Navigator.pop(context);
                    }
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('تعديل البيانات')),
                  PopupMenuItem(value: 'delete', child: Text('حذف المدرس', style: TextStyle(color: AppColors.red))),
                ],
              ),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              _HeaderStat('الحساب', billed),
              const SizedBox(width: 8),
              _HeaderStat('دفع', paid),
              const SizedBox(width: 8),
              _HeaderStat('الباقي عليه', billed - paid, highlight: true),
            ]),
          ]),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 110),
            children: [
              SectionTitle('المواد',
                  trailing: TextButton.icon(
                    onPressed: _addSubjects,
                    icon: const Icon(Icons.add),
                    label: const Text('مادة جديدة'),
                  )),
              const SizedBox(height: 6),
              if (subjects.isEmpty)
                const EmptyState(icon: Icons.menu_book_outlined, title: 'مفيش مواد لسه', body: 'ضيف المادة والصف، وبعدها سجل أول دفعة تصوير.'),
              for (final s in subjects)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: AppCard(
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SubjectScreen(subjectId: s.id!))),
                    child: Row(children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(color: s.closed ? AppColors.lineSoft : AppColors.tealTint, borderRadius: BorderRadius.circular(14)),
                        child: Icon(s.closed ? Icons.lock_outline : Icons.menu_book_outlined, color: s.closed ? AppColors.muted : AppColors.tealDeep),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(s.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                          Text('${store.summary(s.id!).copies} نسخة · ${store.summary(s.id!).batchCount} دفعة${s.closed ? ' · مقفولة' : ''}',
                              style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                        ]),
                      ),
                      Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        MoneyText(store.summary(s.id!).teacherDue,
                            style: TextStyle(fontWeight: FontWeight.w700, color: store.summary(s.id!).teacherDue > 0 ? AppColors.red : AppColors.green)),
                        const Text('الباقي', style: TextStyle(fontSize: 11, color: AppColors.muted)),
                      ]),
                    ]),
                  ),
                ),
              if (t.notes.isNotEmpty) ...[
                const SizedBox(height: 8),
                AppCard(child: Text(t.notes, style: const TextStyle(color: AppColors.inkSoft))),
              ],
            ],
          ),
        ),
      ]),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: subjects.isEmpty
          ? null
          : Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => showTeacherPaymentSheet(context, teacherId: teacherId),
                  icon: const Icon(Icons.account_balance_wallet_outlined),
                  label: const Text('تسجيل فلوس من المدرس'),
                ),
              ),
            ),
    );
  }
}

class _HeaderStat extends StatelessWidget {
  final String label;
  final int value;
  final bool highlight;
  const _HeaderStat(this.label, this.value, {this.highlight = false});

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(color: highlight ? AppColors.teal : Colors.white.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(16)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: highlight ? AppColors.navyInk : AppColors.onNavyMuted)),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: MoneyText(value, currency: false, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: highlight ? AppColors.navyInk : Colors.white)),
            ),
          ]),
        ),
      );
}
