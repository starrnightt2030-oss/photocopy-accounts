import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/format.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/calc.dart';
import '../../data/models.dart';
import '../../data/store.dart';
import '../../services/report_service.dart';
import '../../services/settings.dart';
import '../widgets/common.dart';

/// Statements (كشف حساب) for a teacher or a print shop, for one or more
/// subjects, shown as a preview and shared as image / PDF / print / WhatsApp.
class ReportsScreen extends StatefulWidget {
  final int? initialTeacherId;
  final Set<int>? initialSubjectIds;
  final int? initialShopId;

  /// Print shop report for one teacher only.
  final int? initialShopTeacherId;
  const ReportsScreen({super.key, this.initialTeacherId, this.initialSubjectIds, this.initialShopId, this.initialShopTeacherId});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  late final bool _forShop = widget.initialShopId != null;
  int? _teacherId;
  int? _shopId;
  int? _shopTeacherId; // null = all teachers
  Set<int>? _selected;
  final _previewKey = GlobalKey();
  bool _busy = false;

  bool get _standalone => widget.initialTeacherId != null || widget.initialShopId != null;

  @override
  void initState() {
    super.initState();
    _teacherId = widget.initialTeacherId;
    _shopId = widget.initialShopId;
    _shopTeacherId = widget.initialShopTeacherId;
    _selected = widget.initialSubjectIds == null ? null : {...widget.initialSubjectIds!};
  }

  List<int> _availableSubjects(AppStore store) {
    if (_forShop) {
      final id = _shopId ?? store.shops.first.id!;
      return [
        for (final s in store.subjectsAtShop(id))
          if (_shopTeacherId == null || s.teacherId == _shopTeacherId) s.id!,
      ];
    }
    if (_teacherId == null) return [];
    return [for (final s in store.subjectsOf(_teacherId!)) s.id!];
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

  Future<File> _image(Statement st) async {
    final boundary = _previewKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final img = await boundary.toImage(pixelRatio: 3);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    return StatementPdf.saveTemp(data!.buffer.asUint8List(), 'كشف-${st.partyName}.png');
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final settings = context.watch<AppSettings>();
    final available = _availableSubjects(store);
    final selected = (_selected ?? available.toSet()).intersection(available.toSet());
    final partyId = _forShop ? (_shopId ?? store.shops.first.id!) : _teacherId;
    final st = partyId == null || selected.isEmpty
        ? null
        : Statement.build(
            store: store,
            settings: settings,
            forShop: _forShop,
            partyId: partyId,
            subjectIds: selected,
            teacherId: _forShop ? _shopTeacherId : null,
          );

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: _standalone,
        // A print shop statement shows costs, so it opens only from the
        // print shop tab (which needs the PIN), never from this tab.
        title: Text(_forShop ? 'كشف حساب المطبعة' : 'كشف حساب'),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 4, 16, _standalone ? 24 : 120),
        children: [
          if (!_forShop)
            DropdownButtonFormField<int>(
              initialValue: _teacherId,
              hint: const Text('اختار المدرس'),
              decoration: const InputDecoration(prefixIcon: Icon(Icons.person_outline)),
              items: [for (final t in store.teachers) DropdownMenuItem(value: t.id, child: Text(t.name))],
              onChanged: (v) => setState(() {
                _teacherId = v;
                _selected = null;
              }),
            )
          else ...[
            if (store.shops.length > 1) ...[
              DropdownButtonFormField<int>(
                initialValue: partyId,
                decoration: const InputDecoration(prefixIcon: Icon(Icons.print_outlined)),
                items: [for (final s in store.shops) DropdownMenuItem(value: s.id, child: Text(s.name))],
                onChanged: (v) => setState(() {
                  _shopId = v;
                  _selected = null;
                }),
              ),
              const SizedBox(height: 10),
            ],
            DropdownButtonFormField<int?>(
              initialValue: _shopTeacherId,
              decoration: const InputDecoration(prefixIcon: Icon(Icons.person_outline)),
              items: [
                const DropdownMenuItem<int?>(value: null, child: Text('كل المدرسين (تقرير مجمع)')),
                for (final t in store.teachers)
                  if (store.subjectsAtShop(partyId!).any((s) => s.teacherId == t.id)) DropdownMenuItem<int?>(value: t.id, child: Text(t.name)),
              ],
              onChanged: (v) => setState(() {
                _shopTeacherId = v;
                _selected = null;
              }),
            ),
          ],
          const SizedBox(height: 10),
          if (available.isNotEmpty)
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final id in available)
                FilterChip(
                  label: Text(_forShop
                      ? '${store.subject(id)!.title} · ${store.teacher(store.subject(id)!.teacherId)?.name ?? ''}'
                      : store.subject(id)!.title),
                  selected: selected.contains(id),
                  selectedColor: AppColors.tealSoft,
                  checkmarkColor: AppColors.navy,
                  side: BorderSide(color: selected.contains(id) ? AppColors.blue : AppColors.line),
                  onSelected: (on) => setState(() {
                    final next = {...selected};
                    on ? next.add(id) : next.remove(id);
                    _selected = next;
                  }),
                ),
            ]),
          const SizedBox(height: 14),
          if (st == null)
            EmptyState(
              icon: Icons.description_outlined,
              title: _forShop ? 'مفيش مواد في المطبعة دي' : (_teacherId == null ? 'اختار المدرس' : 'اختار مادة واحدة على الأقل'),
              body: 'الكشف هيظهر هنا بالشكل اللي هيتبعت.',
            )
          else
            RepaintBoundary(key: _previewKey, child: StatementView(statement: st)),
        ],
      ),
      bottomNavigationBar: st == null
          ? null
          : SafeArea(
              child: Container(
                margin: EdgeInsets.only(bottom: _standalone ? 0 : 80),
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: AppColors.line))),
                child: Row(children: [
                  _ShareBtn(
                    icon: Icons.chat_outlined,
                    label: 'واتساب',
                    primary: true,
                    onTap: () => _run(() async {
                      final img = await _image(st);
                      await SharePlus.instance.share(ShareParams(files: [XFile(img.path)], text: st.whatsappText));
                    }),
                  ),
                  _ShareBtn(
                    icon: Icons.image_outlined,
                    label: 'صورة',
                    onTap: () => _run(() async {
                      final img = await _image(st);
                      await SharePlus.instance.share(ShareParams(files: [XFile(img.path)]));
                    }),
                  ),
                  _ShareBtn(
                    icon: Icons.picture_as_pdf_outlined,
                    label: 'PDF',
                    onTap: () => _run(() async {
                      final bytes = await StatementPdf.build(st);
                      final f = await StatementPdf.saveTemp(bytes, 'كشف-${st.partyName}.pdf');
                      await SharePlus.instance.share(ShareParams(files: [XFile(f.path)], text: st.whatsappText));
                    }),
                  ),
                  _ShareBtn(
                    icon: Icons.print_outlined,
                    label: 'طباعة',
                    onTap: () => _run(() => Printing.layoutPdf(name: 'كشف ${st.partyName}', onLayout: (_) => StatementPdf.build(st))),
                  ),
                  if (st.partyPhone.isNotEmpty)
                    _ShareBtn(
                      icon: Icons.send_outlined,
                      label: 'رسالة',
                      onTap: () => _run(() async {
                        var phone = st.partyPhone.replaceAll(RegExp(r'[^0-9]'), '');
                        if (phone.startsWith('0')) phone = '2$phone';
                        await launchUrl(Uri.parse('https://wa.me/$phone?text=${Uri.encodeComponent(st.whatsappText)}'), mode: LaunchMode.externalApplication);
                      }),
                    ),
                ]),
              ),
            ),
    );
  }
}

class _ShareBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool primary;
  const _ShareBtn({required this.icon, required this.label, required this.onTap, this.primary = false});

  @override
  Widget build(BuildContext context) => Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Material(
            color: primary ? AppColors.whatsapp : AppColors.ground,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: onTap,
              child: SizedBox(
                height: 60,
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

/// The paper-like statement shown on screen and captured as an image.
class StatementView extends StatelessWidget {
  final Statement statement;
  const StatementView({super.key, required this.statement});

  @override
  Widget build(BuildContext context) {
    final st = statement;
    const small = TextStyle(fontSize: 10.5, color: AppColors.muted);
    const headStyle = TextStyle(fontSize: 11, fontWeight: FontWeight.w600);
    const cellStyle = TextStyle(fontSize: 11);
    final hasLogo = st.logoPath.isNotEmpty && File(st.logoPath).existsSync();
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), boxShadow: cardShadow),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.only(bottom: 12),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.navy, width: 2))),
          child: Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: AppColors.navy, borderRadius: BorderRadius.circular(10)),
              clipBehavior: Clip.antiAlias,
              child: hasLogo
                  ? Image.file(File(st.logoPath), fit: BoxFit.cover)
                  : const Icon(Icons.print_outlined, color: AppColors.teal, size: 22),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(st.businessName.isEmpty ? 'Printora' : st.businessName, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                if (st.businessPhone.isNotEmpty) Text(st.businessPhone, style: small, textDirection: TextDirection.ltr),
              ]),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(st.forShop ? 'كشف حساب المطبعة' : 'كشف حساب', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.navy)),
              Text(longDate(st.date), style: small),
            ]),
          ]),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Text(st.forShop ? 'المطبعة / ' : 'السادة / ', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
          Expanded(child: Text(st.partyName, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700))),
          if (st.teacherName.isEmpty) Text(st.scope, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
        ]),
        if (st.teacherName.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(st.scope, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.blueDeep)),
          ),
        const SizedBox(height: 10),
        Container(
          color: AppColors.ground,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
          child: Row(children: [
            const Expanded(child: Text('البند', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600))),
            SizedBox(width: 28, child: Text('ورق', textAlign: TextAlign.center, style: headStyle)),
            SizedBox(width: 56, child: Text(st.forShop ? 'سعر التكلفة' : 'سعر البيع', textAlign: TextAlign.center, style: headStyle)),
            SizedBox(width: 28, child: Text('نسخ', textAlign: TextAlign.center, style: headStyle)),
            SizedBox(width: 62, child: Text('الإجمالي', textAlign: TextAlign.left, style: headStyle)),
          ]),
        ),
        for (final r in st.rows)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.lineSoft))),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(r.title, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                  Text('سعر النسخة ${Money.format(r.copyPrice)} ج · ${r.detail}', style: small),
                  if (r.status.isNotEmpty)
                    Text(r.status,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: r.stage.index >= BatchStage.received.index ? AppColors.green : AppColors.orangeInk,
                        )),
                ]),
              ),
              SizedBox(width: 28, child: Text('${r.sheets}', textAlign: TextAlign.center, style: cellStyle)),
              SizedBox(width: 56, child: Text(Money.price(r.unitPrice), textAlign: TextAlign.center, style: cellStyle.copyWith(fontWeight: FontWeight.w600))),
              SizedBox(width: 28, child: Text('${r.copies}', textAlign: TextAlign.center, style: cellStyle)),
              SizedBox(width: 62, child: Text(Money.format(r.amount), textAlign: TextAlign.left, style: cellStyle.copyWith(fontWeight: FontWeight.w600))),
            ]),
          ),
        Container(
          color: AppColors.ground,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
          child: Row(children: [
            Expanded(
              child: Text('الإجمالي العام · ${st.copies} نسخة · ${st.totalPrintedSheets} ورقة مطبوعة',
                  style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700)),
            ),
            SizedBox(width: 62, child: Text(Money.format(st.total), textAlign: TextAlign.left, style: cellStyle.copyWith(fontWeight: FontWeight.w700))),
          ]),
        ),
        if (st.payments.isNotEmpty) ...[
          const SizedBox(height: 12),
          const Text('المدفوعات', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          for (final p in st.payments)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 6),
              child: Row(children: [
                Expanded(child: Text('${shortDate(p.date)} · ${p.subject}${p.note.isEmpty ? '' : ' · ${p.note}'}', style: const TextStyle(fontSize: 11))),
                Text(Money.format(p.amount), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.green)),
              ]),
            ),
        ],
        if (st.byTeacher.isNotEmpty) _GroupTable(title: 'ملخص حسب المدرس', groups: st.byTeacher),
        if (st.bySubject.isNotEmpty) _GroupTable(title: 'ملخص حسب المادة', groups: st.bySubject),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          decoration: BoxDecoration(color: AppColors.ground, borderRadius: BorderRadius.circular(8)),
          child: Row(children: [
            _Count('اتصور', st.copies),
            _Count(st.forShop ? 'استلمته' : 'اتسلم', st.forShop ? st.copiesReceived : st.copiesDelivered),
            _Count(st.forShop ? 'لسه في المطبعة' : 'لسه متسلمش', st.forShop ? st.copiesAtShop : st.copies - st.copiesDelivered),
            _Count('ورق مطبوع', st.totalPrintedSheets, unit: 'ورقة'),
          ]),
        ),
        const SizedBox(height: 8),
        _Sum('الإجمالي العام (${st.copies} نسخة · ${st.totalPrintedSheets} ورقة)', '${Money.format(st.total)} ج.م'),
        _Sum('المدفوع', '${Money.format(st.paid)} ج.م', color: AppColors.green),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(color: AppColors.navy, borderRadius: BorderRadius.circular(10)),
          child: Row(children: [
            Expanded(child: Text(st.remainingLabel, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600))),
            Text('${Money.format(st.remaining.abs())} ج.م', style: const TextStyle(color: AppColors.teal, fontSize: 17, fontWeight: FontWeight.w700)),
          ]),
        ),
        const SizedBox(height: 10),
        const Text('شكراً لتعاملكم معنا', textAlign: TextAlign.center, style: small),
      ]),
    );
  }
}

class _Sum extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;
  const _Sum(this.label, this.value, {this.color});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 2),
        child: Row(children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 12.5))),
          Text(value, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: color)),
        ]),
      );
}

class _Count extends StatelessWidget {
  final String label;
  final int value;
  final String unit;
  const _Count(this.label, this.value, {this.unit = 'نسخة'});

  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(children: [
          Text('$value', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
          Text('$label ($unit)', textAlign: TextAlign.center, style: const TextStyle(fontSize: 9.5, color: AppColors.muted)),
        ]),
      );
}

/// Breakdown table: one line per subject or per teacher, with a total line.
class _GroupTable extends StatelessWidget {
  final String title;
  final List<StatementGroup> groups;
  const _GroupTable({required this.title, required this.groups});

  @override
  Widget build(BuildContext context) {
    const head = TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600);
    const cell = TextStyle(fontSize: 10.5);
    Widget num(String t, {TextStyle style = cell, double w = 56}) => SizedBox(width: w, child: Text(t, textAlign: TextAlign.left, style: style));
    Widget line(String a, String b, int copies, int total, int paid, {bool bold = false}) {
      final st = bold ? head : cell;
      final rem = total - paid;
      final state = payState(total: total, paid: paid);
      final stateColor = switch (state) {
        PayState.paid || PayState.overpaid => AppColors.green,
        PayState.partial => AppColors.orangeInk,
        PayState.unpaid => AppColors.red,
      };
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        decoration: BoxDecoration(
          color: bold ? AppColors.ground : null,
          border: const Border(bottom: BorderSide(color: AppColors.lineSoft)),
        ),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(a, style: st.copyWith(fontWeight: FontWeight.w600)),
              if (b.isNotEmpty || !bold)
                Row(children: [
                  if (b.isNotEmpty) Flexible(child: Text(b, style: const TextStyle(fontSize: 9.5, color: AppColors.muted))),
                  if (!bold) ...[
                    if (b.isNotEmpty) const Text(' · ', style: TextStyle(fontSize: 9.5, color: AppColors.muted)),
                    Text(payStateLabel(state), style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: stateColor)),
                  ],
                ]),
            ]),
          ),
          num('$copies', style: st, w: 34),
          num(Money.format(total), style: st),
          num(Money.format(paid), style: st.copyWith(color: AppColors.green)),
          num(Money.format(rem), style: st.copyWith(fontWeight: FontWeight.w700, color: rem > 0 ? AppColors.red : AppColors.green)),
        ]),
      );
    }

    final copies = groups.fold(0, (a, g) => a + g.copies);
    final total = groups.fold(0, (a, g) => a + g.total);
    final paid = groups.fold(0, (a, g) => a + g.paid);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 12),
      Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
      const SizedBox(height: 4),
      Container(
        color: AppColors.ground,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Row(children: [
          const Expanded(child: Text('البند', style: head)),
          num('نسخ', style: head, w: 34),
          num('الإجمالي', style: head),
          num('اتدفع', style: head),
          num('الباقي', style: head),
        ]),
      ),
      for (final g in groups) line(g.title, g.subtitle, g.copies, g.total, g.paid),
      line('الإجمالي العام', '', copies, total, paid, bold: true),
    ]);
  }
}
