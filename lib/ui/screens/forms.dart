import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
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

const commonGrades = ['1 إعدادي', '2 إعدادي', '3 إعدادي', '1 ثانوي', '2 ثانوي', '3 ثانوي'];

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
  late final _grade = TextEditingController(text: widget.subject?.grade ?? '');
  late final _term = TextEditingController(text: widget.subject?.term ?? '');
  String? _error;

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'اكتب اسم المادة');
      return;
    }
    final store = context.read<AppStore>();
    Subject saved;
    if (widget.subject == null) {
      saved = await store.addSubject(widget.teacherId, _name.text, _grade.text, term: _term.text);
    } else {
      saved = widget.subject!.copyWith(name: _name.text.trim(), grade: _grade.text.trim(), term: _term.text.trim());
      await store.updateSubject(saved);
    }
    if (!mounted) return;
    context.read<SoundService>().play(AppSound.save);
    Navigator.pop(context, saved);
  }

  @override
  Widget build(BuildContext context) => SheetForm(
        title: widget.subject == null ? 'مادة جديدة' : 'تعديل المادة',
        action: 'حفظ',
        onSubmit: _save,
        children: [
          TextField(controller: _name, autofocus: true, decoration: InputDecoration(labelText: 'المادة (مثلاً فيزياء)', errorText: _error)),
          _gap,
          TextField(controller: _grade, decoration: const InputDecoration(labelText: 'الصف الدراسي')),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final g in commonGrades)
              ActionChip(
                label: Text(g),
                onPressed: () => setState(() => _grade.text = g),
                backgroundColor: _grade.text == g ? AppColors.skyTint : Colors.white,
                side: const BorderSide(color: AppColors.line),
              ),
          ]),
          _gap,
          TextField(controller: _term, decoration: const InputDecoration(labelText: 'الترم أو السنة (اختياري)')),
        ],
      );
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
