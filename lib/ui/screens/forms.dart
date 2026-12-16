import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/calc.dart';
import '../../data/models.dart';
import '../../data/store.dart';
import '../../services/sound_service.dart';
import '../widgets/common.dart';

/// Bottom-sheet scaffold with a title and a primary button.
class SheetForm extends StatelessWidget {
  final String title;
  final List<Widget> children;
  final String action;
  final VoidCallback onSubmit;
  final Widget? extraAction;
  const SheetForm({super.key, required this.title, required this.children, required this.action, required this.onSubmit, this.extraAction});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
          const SizedBox(height: 16),
          ...children,
          const SizedBox(height: 18),
          FilledButton(onPressed: onSubmit, child: Text(action)),
          if (extraAction != null) ...[const SizedBox(height: 8), extraAction!],
        ]),
      ),
    );
  }
}

Future<T?> showSheet<T>(BuildContext context, Widget child) =>
    showModalBottomSheet<T>(context: context, isScrollControlled: true, useSafeArea: true, builder: (_) => child);

const _gap = SizedBox(height: 12);

// ---------------------------------------------------------------------------

Future<Teacher?> showTeacherForm(BuildContext context, {Teacher? teacher}) =>
    showSheet<Teacher>(context, _TeacherForm(teacher: teacher));

class _TeacherForm extends StatefulWidget {
  final Teacher? teacher;
  const _TeacherForm({this.teacher});

  @override
  State<_TeacherForm> createState() => _TeacherFormState();
}

class _TeacherFormState extends State<_TeacherForm> {
  late final _name = TextEditingController(text: widget.teacher?.name ?? 'أ. ');
  late final _phone = TextEditingController(text: widget.teacher?.phone ?? '');
  late final _notes = TextEditingController(text: widget.teacher?.notes ?? '');
  String? _error;

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty || name == 'أ.') {
      setState(() => _error = 'اكتب اسم المدرس');
      return;
    }
    final store = context.read<AppStore>();
    Teacher saved;
    if (widget.teacher == null) {
      saved = await store.addTeacher(name, phone: _phone.text, notes: _notes.text);
    } else {
      saved = widget.teacher!.copyWith(name: name, phone: _phone.text.trim(), notes: _notes.text.trim());
      await store.updateTeacher(saved);
    }
    if (!mounted) return;
    context.read<SoundService>().play(AppSound.save);
    Navigator.pop(context, saved);
  }

  @override
  Widget build(BuildContext context) => SheetForm(
        title: widget.teacher == null ? 'مدرس جديد' : 'تعديل بيانات المدرس',
        action: 'حفظ',
        onSubmit: _save,
        children: [
          TextField(controller: _name, autofocus: true, decoration: InputDecoration(labelText: 'اسم المدرس', errorText: _error), textInputAction: TextInputAction.next),
          _gap,
          TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'رقم الموبايل (للواتساب)'), textDirection: TextDirection.ltr),
          _gap,
          TextField(controller: _notes, decoration: const InputDecoration(labelText: 'ملاحظات (اختياري)')),
        ],
      );
}

// ---------------------------------------------------------------------------

/// Grades the app works with: secondary school only.
const commonGrades = ['الأول الثانوي', 'الثاني الثانوي', 'الثالث الثانوي'];

/// New subject: pick one grade or more (one subject is made per grade).
/// Editing: exactly one grade. Returns the first subject saved.
Future<Subject?> showSubjectForm(BuildContext context, {required int teacherId, Subject? subject}) =>
    showSheet<Subject>(context, _SubjectForm(teacherId: teacherId, subject: subject));

class _SubjectForm extends StatefulWidget {
  final int teacherId;
  final Subject? subject;
  const _SubjectForm({required this.teacherId, this.subject});

  @override
  State<_SubjectForm> createState() => _SubjectFormState();
}

class _SubjectFormState extends State<_SubjectForm> {
  late final _name = TextEditingController(text: widget.subject?.name ?? '');
  late final _term = TextEditingController(text: widget.subject?.term ?? '');
  late final Set<String> _grades = {if (widget.subject != null && widget.subject!.grade.isNotEmpty) widget.subject!.grade};
  String? _error;

  bool get _editing => widget.subject != null;

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'اكتب اسم المادة');
      return;
    }
    if (_grades.isEmpty) {
      setState(() => _error = 'اختار الصف');
      return;
    }
    final store = context.read<AppStore>();
    Subject saved;
    if (!_editing) {
      final made = <Subject>[];
      for (final g in commonGrades.where(_grades.contains)) {
        made.add(await store.addSubject(widget.teacherId, _name.text, g, term: _term.text));
      }
      saved = made.first;
    } else {
      saved = widget.subject!.copyWith(name: _name.text.trim(), grade: _grades.first, term: _term.text.trim());
      await store.updateSubject(saved);
    }
    if (!mounted) return;
    context.read<SoundService>().play(AppSound.save);
    Navigator.pop(context, saved);
  }

  @override
  Widget build(BuildContext context) {
    final grades = [...commonGrades, ..._grades.where((g) => !commonGrades.contains(g))];
    return SheetForm(
      title: _editing ? 'تعديل المادة' : 'مادة جديدة',
      action: 'حفظ',
      onSubmit: _save,
      children: [
        TextField(controller: _name, autofocus: true, decoration: const InputDecoration(labelText: 'المادة (مثلاً فيزياء)')),
        _gap,
        Text(_editing ? 'الصف' : 'الصف (تقدر تختار أكتر من صف)', style: const TextStyle(color: AppColors.muted, fontSize: 13)),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final g in grades)
            FilterChip(
              label: Text(g),
              selected: _grades.contains(g),
              showCheckmark: !_editing,
              selectedColor: AppColors.skyTint,
              side: const BorderSide(color: AppColors.line),
              onSelected: (on) => setState(() {
                _error = null;
                if (_editing) _grades.clear();
                on ? _grades.add(g) : _grades.remove(g);
              }),
            ),
        ]),
        if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: const TextStyle(color: AppColors.red, fontSize: 12.5))),
        _gap,
        TextField(controller: _term, decoration: const InputDecoration(labelText: 'الترم أو السنة (اختياري)')),
      ],
    );
  }
}

// ---------------------------------------------------------------------------

Future<PrintShop?> showShopForm(BuildContext context, {PrintShop? shop}) => showSheet<PrintShop>(context, _ShopForm(shop: shop));

class _ShopForm extends StatefulWidget {
  final PrintShop? shop;
  const _ShopForm({this.shop});

  @override
  State<_ShopForm> createState() => _ShopFormState();
}

class _ShopFormState extends State<_ShopForm> {
  late final _name = TextEditingController(text: widget.shop?.name ?? '');
  late final _phone = TextEditingController(text: widget.shop?.phone ?? '');
  String? _error;

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'اكتب اسم المطبعة');
      return;
    }
    final store = context.read<AppStore>();
    PrintShop saved;
    if (widget.shop == null) {
      saved = await store.addShop(_name.text, phone: _phone.text);
    } else {
      saved = widget.shop!.copyWith(name: _name.text.trim(), phone: _phone.text.trim());
      await store.updateShop(saved);
    }
    if (mounted) Navigator.pop(context, saved);
  }

  @override
  Widget build(BuildContext context) => SheetForm(
        title: widget.shop == null ? 'مطبعة جديدة' : 'تعديل المطبعة',
        action: 'حفظ',
        onSubmit: _save,
        children: [
          TextField(controller: _name, autofocus: true, decoration: InputDecoration(labelText: 'اسم المطبعة', errorText: _error)),
          _gap,
          TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'رقم الموبايل'), textDirection: TextDirection.ltr),
        ],
      );
}

// ---------------------------------------------------------------------------

/// Records money received from a teacher, or paid to a print shop.
Future<bool?> showPaymentSheet(BuildContext context, {required Subject subject, required PaymentParty party, Payment? editing}) =>
    showSheet<bool>(context, _PaymentSheet(subject: subject, party: party, editing: editing));

class _PaymentSheet extends StatefulWidget {
  final Subject subject;
  final PaymentParty party;
  final Payment? editing;
  const _PaymentSheet({required this.subject, required this.party, this.editing});

  @override
  State<_PaymentSheet> createState() => _PaymentSheetState();
}

class _PaymentSheetState extends State<_PaymentSheet> {
  late final _amount = TextEditingController(text: widget.editing == null ? '' : Money.format(widget.editing!.amount).replaceAll(',', ''));
  late final _note = TextEditingController(text: widget.editing?.note ?? '');
  late DateTime _date = widget.editing?.date ?? DateTime.now();
  late int? _shopId;
  String? _error;

  @override
  void initState() {
    super.initState();
    final store = context.read<AppStore>();
    final shopIds = store.batchesOf(widget.subject.id!).map((b) => b.printShopId).toSet();
    _shopId = widget.editing?.printShopId ?? (shopIds.isNotEmpty ? shopIds.first : store.shops.first.id);
    _amount.addListener(() => setState(() {}));
  }

  int _due(AppStore store) {
    final sum = store.summary(widget.subject.id!);
    var due = widget.party == PaymentParty.teacher ? sum.teacherDue : sum.shopDue;
    if (widget.editing != null) due += widget.editing!.amount;
    return due;
  }

  Future<void> _save() async {
    final value = Money.parse(_amount.text);
    if (value == null || value <= 0) {
      setState(() => _error = 'اكتب المبلغ صح');
      return;
    }
    final store = context.read<AppStore>();
    if (widget.editing != null) {
      await store.updatePayment(widget.editing!.copyWith(amount: value, date: _date, note: _note.text.trim()));
    } else {
      await store.addPayment(Payment(
        party: widget.party,
        subjectId: widget.subject.id!,
        printShopId: widget.party == PaymentParty.shop ? _shopId : null,
        amount: value,
        date: _date,
        note: _note.text.trim(),
      ));
    }
    if (!mounted) return;
    context.read<SoundService>().play(AppSound.cash);
    HapticFeedback.mediumImpact();
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final teacher = store.teacher(widget.subject.teacherId);
    final due = _due(store);
    final value = Money.parse(_amount.text) ?? 0;
    final after = due - value;
    final isTeacher = widget.party == PaymentParty.teacher;
    final title = isTeacher ? '${teacher?.name ?? 'المدرس'} دفع كام؟' : 'دفعت للمطبعة كام؟';
    String hint;
    if (value <= 0) {
      hint = due > 0 ? 'الباقي ${Money.format(due)} ج.م' : 'الحساب خالص';
    } else if (after == 0) {
      hint = 'كده الحساب هيبقى صفر.';
    } else if (after < 0) {
      hint = 'المبلغ أكتر من الباقي بـ ${Money.format(-after)} ج.م (هيتسجل رصيد ليه).';
    } else {
      hint = 'الباقي بعد الدفعة دي: ${Money.format(after)} ج.م';
    }

    return SheetForm(
      title: title,
      action: widget.editing == null ? 'حفظ الدفعة' : 'حفظ التعديل',
      onSubmit: _save,
      extraAction: widget.editing == null
          ? null
          : TextButton(
              onPressed: () async {
                if (!await confirm(context, 'حذف الدفعة', 'متأكد إنك عايز تحذف الدفعة دي؟', ok: 'حذف', danger: true)) return;
                await store.deletePayment(widget.editing!);
                if (context.mounted) Navigator.pop(context, true);
              },
              child: const Text('حذف الدفعة', style: TextStyle(color: AppColors.red)),
            ),
      children: [
        Text(widget.subject.title, style: const TextStyle(color: AppColors.muted)),
        const SizedBox(height: 10),
        TextField(
          controller: _amount,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w600),
          decoration: InputDecoration(labelText: 'المبلغ بالجنيه', errorText: _error, suffixText: 'ج.م'),
        ),
        const SizedBox(height: 10),
        if (due > 0)
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: () => _amount.text = Money.format(due).replaceAll(',', ''), child: Text('كل الباقي (${Money.format(due)})'))),
            const SizedBox(width: 8),
            Expanded(child: OutlinedButton(onPressed: () => _amount.text = Money.format((due / 2).round()).replaceAll(',', ''), child: const Text('نص الباقي'))),
          ]),
        const SizedBox(height: 8),
        Text(hint, style: TextStyle(color: after < 0 && value > 0 ? AppColors.orangeInk : AppColors.inkSoft)),
        if (!isTeacher && store.shops.length > 1) ...[
          _gap,
          DropdownButtonFormField<int>(
            initialValue: _shopId,
            decoration: const InputDecoration(labelText: 'المطبعة'),
            items: [for (final s in store.shops) DropdownMenuItem(value: s.id, child: Text(s.name))],
            onChanged: (v) => setState(() => _shopId = v),
          ),
        ],
        _gap,
        DateField(label: 'التاريخ', value: _date, onChanged: (d) => setState(() => _date = d)),
        _gap,
        TextField(controller: _note, decoration: const InputDecoration(labelText: 'ملاحظة (كاش، فودافون كاش...)')),
      ],
    );
  }
}

/// Records money received from a teacher. All the teacher's subjects and their
/// balances are shown, so one total amount can be entered and split over them.
Future<bool?> showTeacherPaymentSheet(BuildContext context, {required int teacherId}) =>
    showSheet<bool>(context, _TeacherPaymentSheet(teacherId: teacherId));

class _TeacherPaymentSheet extends StatefulWidget {
  final int teacherId;
  const _TeacherPaymentSheet({required this.teacherId});

  @override
  State<_TeacherPaymentSheet> createState() => _TeacherPaymentSheetState();
}

class _TeacherPaymentSheetState extends State<_TeacherPaymentSheet> {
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

  Future<void> _save() async {
    final value = Money.parse(_amount.text);
    if (value == null || value <= 0) {
      setState(() => _error = 'اكتب المبلغ صح');
      return;
    }
    final store = context.read<AppStore>();
    if (store.subjectsOf(widget.teacherId).isEmpty) {
      setState(() => _error = 'المدرس ده ملوش مواد لسه');
      return;
    }
    await store.payTeacher(widget.teacherId, value, _date, note: _note.text.trim());
    if (!mounted) return;
    context.read<SoundService>().play(AppSound.cash);
    HapticFeedback.mediumImpact();
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final name = store.teacher(widget.teacherId)?.name ?? 'المدرس';
    final subjects = store.subjectsOf(widget.teacherId)
      ..sort((a, b) {
        final c = a.createdAt.compareTo(b.createdAt);
        return c != 0 ? c : (a.id ?? 0).compareTo(b.id ?? 0);
      });
    final dues = <({int subjectId, int due})>[
      for (final s in subjects) (subjectId: s.id!, due: store.summary(s.id!).teacherDue),
    ];
    final totalDue = store.teacherOutstanding(widget.teacherId);
    final value = Money.parse(_amount.text) ?? 0;
    final alloc = spreadPayment(value, dues);
    final after = totalDue - value;
    String hint;
    if (value <= 0) {
      hint = totalDue > 0 ? 'إجمالي الباقي على $name: ${Money.format(totalDue)} ج.م' : 'الحساب خالص';
    } else if (after == 0) {
      hint = 'كده حساب $name هيبقى صفر.';
    } else if (after < 0) {
      hint = 'المبلغ أكتر من الباقي بـ ${Money.format(-after)} ج.م (هيتسجل رصيد زيادة).';
    } else {
      hint = 'الباقي بعد الدفعة دي: ${Money.format(after)} ج.م';
    }

    return SheetForm(
      title: '$name دفع كام؟',
      action: 'حفظ الدفعة',
      onSubmit: _save,
      children: [
        Text(
          subjects.isEmpty
              ? 'المدرس ده ملوش مواد لسه'
              : 'كل شغل $name (${subjects.length} ${subjects.length == 1 ? 'مادة' : 'مواد'})${totalDue > 0 ? ' · إجمالي الباقي ${Money.format(totalDue)} ج.م' : ''}',
          style: const TextStyle(color: AppColors.muted),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _amount,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w600),
          decoration: InputDecoration(labelText: 'إجمالي المبلغ بالجنيه', errorText: _error, suffixText: 'ج.م'),
        ),
        const SizedBox(height: 10),
        if (totalDue > 0)
          Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => _amount.text = Money.format(totalDue).replaceAll(',', ''),
                child: Text('كل الباقي (${Money.format(totalDue)})', maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: () => _amount.text = Money.format((totalDue / 2).round()).replaceAll(',', ''),
                child: const Text('نص الباقي'),
              ),
            ),
          ]),
        const SizedBox(height: 8),
        Text(hint, style: TextStyle(color: after < 0 && value > 0 ? AppColors.orangeInk : AppColors.inkSoft)),
        if (subjects.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('توزيع الدفعة على مواد $name من الأقدم للأحدث',
              style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
          const SizedBox(height: 6),
          Container(
            decoration: BoxDecoration(color: AppColors.ground, borderRadius: BorderRadius.circular(16)),
            child: Column(children: [
              for (var i = 0; i < subjects.length; i++) ...[
                if (i > 0) const Divider(height: 1, color: AppColors.lineSoft),
                _SubjectDueRow(title: subjects[i].title, due: dues[i].due, part: alloc[subjects[i].id] ?? 0),
              ],
            ]),
          ),
        ],
        _gap,
        DateField(label: 'التاريخ', value: _date, onChanged: (d) => setState(() => _date = d)),
        _gap,
        TextField(controller: _note, decoration: const InputDecoration(labelText: 'ملاحظة (كاش، فودافون كاش...)')),
      ],
    );
  }
}

/// One subject inside the teacher payment sheet: what is due and how much of
/// the entered amount will go to it.
class _SubjectDueRow extends StatelessWidget {
  final String title;
  final int due;
  final int part;
  const _SubjectDueRow({required this.title, required this.due, required this.part});

  @override
  Widget build(BuildContext context) {
    final String status;
    final Color color;
    if (due > 0) {
      status = 'عليه ${Money.format(due)} ج.م';
      color = AppColors.red;
    } else if (due < 0) {
      status = 'ليه رصيد ${Money.format(-due)} ج.م';
      color = AppColors.green;
    } else {
      status = 'خالص';
      color = AppColors.green;
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text(status, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: color)),
          ]),
        ),
        if (part > 0)
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('− ${Money.format(part)} ج.م', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.green)),
            Text(part >= due && due > 0 ? 'هيبقى خالص' : 'من الدفعة', style: const TextStyle(fontSize: 10.5, color: AppColors.muted)),
          ]),
      ]),
    );
  }
}

class DateField extends StatelessWidget {
  final String label;
  final DateTime value;
  final ValueChanged<DateTime> onChanged;
  const DateField({super.key, required this.label, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () async {
          final d = await showDatePicker(context: context, initialDate: value, firstDate: DateTime(2020), lastDate: DateTime.now().add(const Duration(days: 365)));
          if (d != null) onChanged(DateTime(d.year, d.month, d.day, value.hour, value.minute));
        },
        child: InputDecorator(
          decoration: InputDecoration(labelText: label, suffixIcon: const Icon(Icons.calendar_today_outlined, size: 20)),
          child: Text(longDate(value)),
        ),
      );
}

// ---------------------------------------------------------------------------

/// Transport and other expenses (مصاريف نقل) that come off profit.
Future<void> showExpenseForm(BuildContext context, {Expense? editing, int? subjectId}) =>
    showSheet<void>(context, _ExpenseForm(editing: editing, subjectId: subjectId));

class _ExpenseForm extends StatefulWidget {
  final Expense? editing;
  final int? subjectId;
  const _ExpenseForm({this.editing, this.subjectId});

  @override
  State<_ExpenseForm> createState() => _ExpenseFormState();
}

class _ExpenseFormState extends State<_ExpenseForm> {
  late final _amount = TextEditingController(text: widget.editing == null ? '' : Money.format(widget.editing!.amount).replaceAll(',', ''));
  late final _note = TextEditingController(text: widget.editing?.note ?? 'نقل');
  late DateTime _date = widget.editing?.date ?? DateTime.now();
  late int? _subjectId = widget.editing?.subjectId ?? widget.subjectId;
  String? _error;

  Future<void> _save() async {
    final value = Money.parse(_amount.text);
    if (value == null || value <= 0) {
      setState(() => _error = 'اكتب المبلغ صح');
      return;
    }
    final store = context.read<AppStore>();
    final e = Expense(id: widget.editing?.id, date: _date, amount: value, note: _note.text.trim(), subjectId: _subjectId);
    widget.editing == null ? await store.addExpense(e) : await store.updateExpense(e);
    if (!mounted) return;
    context.read<SoundService>().play(AppSound.save);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final subjects = [...store.subjects]..sort((a, b) => a.title.compareTo(b.title));
    return SheetForm(
      title: widget.editing == null ? 'مصاريف نقل' : 'تعديل المصروف',
      action: 'حفظ',
      onSubmit: _save,
      extraAction: widget.editing == null
          ? null
          : TextButton(
              onPressed: () async {
                if (!await confirm(context, 'حذف المصروف', 'متأكد إنك عايز تحذفه؟', ok: 'حذف', danger: true)) return;
                await store.deleteExpense(widget.editing!);
                if (context.mounted) Navigator.pop(context);
              },
              child: const Text('حذف', style: TextStyle(color: AppColors.red)),
            ),
      children: [
        const Text('بيتخصم من مكسبك، ومش بيظهر لأي مدرس.', style: TextStyle(color: AppColors.muted, fontSize: 13)),
        const SizedBox(height: 10),
        TextField(
          controller: _amount,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w600),
          decoration: InputDecoration(labelText: 'المبلغ بالجنيه', errorText: _error, suffixText: 'ج.م'),
        ),
        _gap,
        DropdownButtonFormField<int?>(
          initialValue: _subjectId,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'تخص مادة معينة؟'),
          items: [
            const DropdownMenuItem<int?>(value: null, child: Text('مصاريف عامة')),
            for (final s in subjects)
              DropdownMenuItem<int?>(value: s.id, child: Text('${s.title} · ${store.teacher(s.teacherId)?.name ?? ''}', overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (v) => setState(() => _subjectId = v),
        ),
        _gap,
        DateField(label: 'التاريخ', value: _date, onChanged: (d) => setState(() => _date = d)),
        _gap,
        TextField(controller: _note, decoration: const InputDecoration(labelText: 'البيان (مثلاً تاكسي للمطبعة)')),
      ],
    );
  }
}
