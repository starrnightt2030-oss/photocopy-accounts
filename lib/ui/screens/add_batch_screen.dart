import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/store.dart';
import '../../services/settings.dart';
import '../../services/sound_service.dart';
import '../widgets/common.dart';
import 'forms.dart';
import 'subject_screen.dart';

/// New print batch (original or extra) with live calculation of every price.
class AddBatchScreen extends StatefulWidget {
  final int? subjectId;
  final Batch? editing;
  const AddBatchScreen({super.key, this.subjectId, this.editing});

  @override
  State<AddBatchScreen> createState() => _AddBatchScreenState();
}

class _AddBatchScreenState extends State<AddBatchScreen> {
  int? _teacherId;
  int? _subjectId;
  int? _shopId;
  BatchKind _kind = BatchKind.base;
  bool _double = true;
  BatchStage _stage = BatchStage.atShop;
  DateTime _date = DateTime.now();
  final _sheets = TextEditingController();
  final _copies = TextEditingController();
  final _sell = TextEditingController();
  final _cost = TextEditingController();
  final _notes = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    final store = context.read<AppStore>();
    final settings = context.read<AppSettings>();
    final e = widget.editing;
    _shopId = store.shops.first.id;
    if (e != null) {
      _subjectId = e.subjectId;
      _teacherId = store.subject(e.subjectId)?.teacherId;
      _shopId = e.printShopId;
      _kind = e.kind;
      _double = e.doubleSided;
      _stage = e.stage;
      _date = e.orderedAt;
      _sheets.text = '${e.sheets}';
      _copies.text = '${e.copies}';
      _sell.text = Money.price(e.sellPrice);
      _cost.text = Money.price(e.costPrice);
      _notes.text = e.notes;
    } else {
      _sell.text = Money.price(settings.sellDouble);
      _cost.text = Money.price(settings.costDouble);
      if (widget.subjectId != null) _selectSubject(widget.subjectId!);
    }
    for (final c in [_sheets, _copies, _sell, _cost]) {
      c.addListener(() => setState(() {}));
    }
  }

  /// Picking a subject copies the last batch's numbers, so an extra is one tap.
  void _selectSubject(int id) {
    final store = context.read<AppStore>();
    _subjectId = id;
    _teacherId = store.subject(id)?.teacherId;
    final prev = store.batchesOf(id)..sort((a, b) => a.orderedAt.compareTo(b.orderedAt));
    if (prev.isEmpty) {
      _kind = BatchKind.base;
      return;
    }
    final last = prev.last;
    _kind = BatchKind.extra;
    _sheets.text = '${last.sheets}';
    _sell.text = Money.price(last.sellPrice);
    _cost.text = Money.price(last.costPrice);
    _double = last.doubleSided;
    _shopId = last.printShopId;
  }

  void _setSides(bool dbl) {
    final settings = context.read<AppSettings>();
    setState(() {
      _double = dbl;
      _sell.text = Money.price(dbl ? settings.sellDouble : settings.sellSingle);
      _cost.text = Money.price(dbl ? settings.costDouble : settings.costSingle);
    });
  }

  void _step(TextEditingController c, int delta) {
    HapticFeedback.selectionClick();
    final v = (parseCount(c.text) ?? 0) + delta;
    c.text = '${v < 0 ? 0 : v}';
  }

  Future<void> _save() async {
    final store = context.read<AppStore>();
    final sheets = parseCount(_sheets.text) ?? 0;
    final copies = parseCount(_copies.text) ?? 0;
    final sell = Money.parse(_sell.text);
    final cost = Money.parse(_cost.text);
    String? err;
    if (_subjectId == null) err = 'اختار المدرس والمادة';
    if (err == null && sheets <= 0) err = 'اكتب عدد ورق المذكرة';
    if (err == null && copies <= 0) err = 'اكتب عدد النسخ';
    if (err == null && (sell == null || sell <= 0)) err = 'اكتب سعر الورقة للمدرس';
    if (err == null && (cost == null || cost < 0)) err = 'اكتب تكلفة الورقة';
    if (err != null) {
      setState(() => _error = err);
      HapticFeedback.heavyImpact();
      return;
    }
    final now = DateTime.now();
    var batch = Batch(
      id: widget.editing?.id,
      subjectId: _subjectId!,
      printShopId: _shopId!,
      kind: _kind,
      sheets: sheets,
      copies: copies,
      sellPrice: sell!,
      costPrice: cost!,
      doubleSided: _double,
      orderedAt: _date,
      atShopAt: widget.editing?.atShopAt,
      receivedAt: widget.editing?.receivedAt,
      deliveredAt: widget.editing?.deliveredAt,
      notes: _notes.text.trim(),
    );
    batch = batch.advanceTo(_stage, widget.editing == null ? (_date.isAfter(now) ? _date : now) : now);
    if (widget.editing == null) {
      await store.addBatch(batch);
    } else {
      await store.updateBatch(batch);
    }
    if (!mounted) return;
    context.read<SoundService>().play(AppSound.save);
    if (widget.editing == null && widget.subjectId == null) {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => SubjectScreen(subjectId: _subjectId!)));
    } else {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final sheets = parseCount(_sheets.text) ?? 0;
    final copies = parseCount(_copies.text) ?? 0;
    final sell = Money.parse(_sell.text) ?? 0;
    final cost = Money.parse(_cost.text) ?? 0;
    final copyPrice = sheets * sell, copyCost = sheets * cost;
    final total = copyPrice * copies, totalCost = copyCost * copies, profit = total - totalCost;
    final subjects = _teacherId == null ? <Subject>[] : store.subjectsOf(_teacherId!);

    return Scaffold(
      appBar: AppBar(title: Text(widget.editing == null ? 'دفعة تصوير جديدة' : 'تعديل الدفعة')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
        children: [
          if (widget.subjectId == null && widget.editing == null) ...[
            _Picker(
              label: 'المدرس',
              value: _teacherId == null ? null : store.teacher(_teacherId!)?.name,
              placeholder: store.teachers.isEmpty ? 'ضيف أول مدرس' : 'اختار المدرس',
              onTap: () async {
                final id = await _pickTeacher(context, store);
                if (id != null) {
                  setState(() {
                    _teacherId = id;
                    _subjectId = null;
                    final subs = store.subjectsOf(id).where((s) => !s.closed).toList();
                    if (subs.length == 1) _selectSubject(subs.first.id!);
                  });
                }
              },
            ),
            const SizedBox(height: 10),
            if (_teacherId != null)
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final s in subjects)
                  ChoiceChip(
                    label: Text(s.closed ? '${s.title} (مقفولة)' : s.title),
                    selected: _subjectId == s.id,
                    onSelected: (_) => setState(() => _selectSubject(s.id!)),
                    selectedColor: AppColors.skyTint,
                    showCheckmark: false,
                    side: const BorderSide(color: AppColors.line),
                  ),
                ActionChip(
                  avatar: const Icon(Icons.add, size: 18),
                  label: const Text('مادة جديدة'),
                  onPressed: () async {
                    final s = await showSubjectForm(context, teacherId: _teacherId!);
                    if (s != null) setState(() => _selectSubject(s.id!));
                  },
                ),
              ]),
            const SizedBox(height: 14),
          ] else
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: AppCard(
                child: Row(children: [
                  InitialAvatar(store.teacher(_teacherId ?? -1)?.name ?? ''),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(store.teacher(_teacherId ?? -1)?.name ?? '', style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text(store.subject(_subjectId ?? -1)?.title ?? '', style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                    ]),
                  ),
                ]),
              ),
            ),
          Row(children: [
            Expanded(
              child: PillSegments<BatchKind>(
                value: _kind,
                onChanged: (v) => setState(() => _kind = v),
                options: const [(BatchKind.base, 'أساسية'), (BatchKind.extra, 'زيادة')],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: PillSegments<bool>(value: _double, onChanged: _setSides, options: const [(false, 'وش واحد'), (true, 'وشين')]),
            ),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: _Stepper(label: 'عدد ورق المذكرة', controller: _sheets, onStep: (d) => _step(_sheets, d), step: 1)),
            const SizedBox(width: 10),
            Expanded(child: _Stepper(label: 'عدد النسخ', controller: _copies, onStep: (d) => _step(_copies, d), step: 5)),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: _PriceField(label: 'سعر الورقة للمدرس', controller: _sell)),
            const SizedBox(width: 10),
            Expanded(child: _PriceField(label: 'تكلفة الورقة (المطبعة)', controller: _cost)),
          ]),
          const SizedBox(height: 12),
          if (store.shops.length > 1)
            DropdownButtonFormField<int>(
              initialValue: _shopId,
              decoration: const InputDecoration(labelText: 'المطبعة', prefixIcon: Icon(Icons.print_outlined)),
              items: [for (final s in store.shops) DropdownMenuItem(value: s.id, child: Text(s.name))],
              onChanged: (v) => setState(() => _shopId = v),
            )
          else
            Row(children: [
              const Icon(Icons.print_outlined, color: AppColors.blue, size: 20),
              const SizedBox(width: 8),
              Text('هتتصور في ${store.shop(_shopId ?? -1)?.name ?? 'المطبعة'}', style: const TextStyle(color: AppColors.inkSoft)),
            ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: DateField(label: 'تاريخ الطلب', value: _date, onChanged: (d) => setState(() => _date = d))),
            const SizedBox(width: 10),
            Expanded(
              child: DropdownButtonFormField<BatchStage>(
                initialValue: _stage,
                decoration: const InputDecoration(labelText: 'الحالة'),
                items: [for (final s in BatchStage.values) DropdownMenuItem(value: s, child: Text(batchStageLabels[s]!))],
                onChanged: (v) => setState(() => _stage = v ?? _stage),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          TextField(controller: _notes, decoration: const InputDecoration(labelText: 'ملاحظات (اختياري)')),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: AppColors.navy, borderRadius: BorderRadius.circular(22)),
            child: DefaultTextStyle(
              style: const TextStyle(fontFamily: appFont, color: AppColors.onNavyMuted, fontSize: 13),
              child: Column(children: [
                _CalcRow('سعر النسخة ($sheets ورقة × ${_sell.text.isEmpty ? '0' : _sell.text})', '${Money.format(copyPrice)} ج'),
                _CalcRow('تكلفة النسخة عليك', '${Money.format(copyCost)} ج'),
                const Divider(color: Colors.white24, height: 20),
                Row(children: [
                  Expanded(child: Text('حساب المدرس ($copies نسخة)', style: const TextStyle(color: Colors.white, fontSize: 14))),
                  Text('${Money.format(total)} ج', style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w600)),
                ]),
                const SizedBox(height: 6),
                _CalcRow('حساب المطبعة', '${Money.format(totalCost)} ج'),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(color: AppColors.mint.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(12)),
                  child: Row(children: [
                    const Expanded(child: Text('مكسبك من الدفعة', style: TextStyle(color: AppColors.mint, fontWeight: FontWeight.w600, fontSize: 14))),
                    Text('${Money.format(profit)} ج',
                        style: TextStyle(color: profit >= 0 ? AppColors.mint : const Color(0xFFFFB4A9), fontSize: 20, fontWeight: FontWeight.w700)),
                  ]),
                ),
                if (cost >= sell && sell > 0)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text('سعر التكلفة أعلى من أو بيساوي سعر البيع، راجع الأسعار.', style: TextStyle(color: Color(0xFFFFB4A9), fontSize: 12)),
                  ),
              ]),
            ),
          ),
          if (_error != null)
            Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, style: const TextStyle(color: AppColors.red, fontWeight: FontWeight.w600))),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
          child: FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.teal, foregroundColor: AppColors.navyInk, minimumSize: const Size.fromHeight(54)),
            onPressed: _save,
            child: Text(widget.editing == null ? 'حفظ الدفعة' : 'حفظ التعديل'),
          ),
        ),
      ),
    );
  }

  Future<int?> _pickTeacher(BuildContext context, AppStore store) async {
    if (store.teachers.isEmpty) {
      final t = await showTeacherForm(context);
      return t?.id;
    }
    return showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (c) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        builder: (_, controller) => ListView(controller: controller, padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
          ListTile(
            leading: const CircleAvatar(backgroundColor: AppColors.tealTint, child: Icon(Icons.add, color: AppColors.tealDeep)),
            title: const Text('مدرس جديد'),
            onTap: () async {
              final t = await showTeacherForm(c);
              if (c.mounted) Navigator.pop(c, t?.id);
            },
          ),
          for (final t in store.teachers)
            ListTile(leading: InitialAvatar(t.name, size: 40), title: Text(t.name), onTap: () => Navigator.pop(c, t.id)),
        ]),
      ),
    );
  }
}

class _Picker extends StatelessWidget {
  final String label;
  final String? value;
  final String placeholder;
  final VoidCallback onTap;
  const _Picker({required this.label, required this.value, required this.placeholder, required this.onTap});

  @override
  Widget build(BuildContext context) => AppCard(
        onTap: onTap,
        child: Row(children: [
          InitialAvatar(value ?? '+', bg: AppColors.tealSoft),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
              Text(value ?? placeholder, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            ]),
          ),
          const Icon(Icons.chevron_left_rounded, color: AppColors.muted),
        ]),
      );
}

class _Stepper extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final ValueChanged<int> onStep;
  final int step;
  const _Stepper({required this.label, required this.controller, required this.onStep, required this.step});

  @override
  Widget build(BuildContext context) => AppCard(
        padding: const EdgeInsets.all(10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
          Row(children: [
            IconButton.filledTonal(
              tooltip: 'زيادة',
              style: IconButton.styleFrom(backgroundColor: AppColors.tealSoft),
              onPressed: () => onStep(step),
              icon: const Icon(Icons.add, color: AppColors.navy),
            ),
            Expanded(
              child: TextField(
                controller: controller,
                textAlign: TextAlign.center,
                keyboardType: TextInputType.number,
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
                decoration: const InputDecoration(
                    border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false, hintText: '0', isDense: true),
              ),
            ),
            IconButton.filledTonal(
              tooltip: 'نقص',
              style: IconButton.styleFrom(backgroundColor: AppColors.ground),
              onPressed: () => onStep(-step),
              icon: const Icon(Icons.remove, color: AppColors.ink),
            ),
          ]),
        ]),
      );
}

class _PriceField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  const _PriceField({required this.label, required this.controller});

  @override
  Widget build(BuildContext context) => AppCard(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
          TextField(
            controller: controller,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
            decoration: const InputDecoration(
                border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false, suffixText: 'ج', isDense: true),
          ),
        ]),
      );
}

class _CalcRow extends StatelessWidget {
  final String label;
  final String value;
  const _CalcRow(this.label, this.value);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(child: Text(label)),
          Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
        ]),
      );
}
