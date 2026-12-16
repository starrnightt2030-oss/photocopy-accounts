import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../core/format.dart';
import '../core/money.dart';
import '../data/calc.dart';
import '../data/models.dart';
import '../data/store.dart';
import 'settings.dart';

class StatementRow {
  final String title;
  final String detail;
  final int copies;
  final int amount;
  final BatchStage stage;

  /// Where the batch is now, with the date: "اتسلمت للمدرس 3 ديسمبر".
  final String status;

  /// ورق المذكرة (per copy), سعر الورقة (بيع للمدرس أو تكلفة للمطبعة),
  /// وسعر/تكلفة النسخة = sheets × unitPrice.
  final int sheets;
  final int unitPrice;
  final int copyPrice;

  const StatementRow(
    this.title,
    this.detail,
    this.copies,
    this.amount, {
    this.stage = BatchStage.delivered,
    this.status = '',
    this.sheets = 0,
    this.unitPrice = 0,
    this.copyPrice = 0,
  });
}

class StatementPayment {
  final DateTime date;
  final int amount;
  final String note;
  final String subject;
  const StatementPayment(this.date, this.amount, this.note, this.subject);
}

/// One line of a breakdown: per subject, or per teacher in a print shop report.
class StatementGroup {
  final String title;
  final String subtitle;
  final int copies;
  final int total;
  final int paid;
  const StatementGroup(this.title, this.subtitle, this.copies, this.total, this.paid);
  int get remaining => total - paid;
  PayState get state => payState(total: total, paid: paid);
  String get stateLabel => payStateLabel(state);
}

/// Everything a statement (كشف حساب) shows, for a teacher or a print shop.
class Statement {
  final bool forShop;
  final String partyName;
  final String partyPhone;
  final List<String> subjectTitles;
  final List<StatementRow> rows;
  final List<StatementPayment> payments;
  final DateTime date;
  final String businessName;
  final String businessPhone;
  final String logoPath;

  /// Per subject (when there is more than one).
  final List<StatementGroup> bySubject;

  /// Per teacher, in a print shop report that covers more than one teacher.
  final List<StatementGroup> byTeacher;

  /// Shop report limited to one teacher: their name.
  final String teacherName;

  const Statement({
    required this.forShop,
    required this.partyName,
    required this.partyPhone,
    required this.subjectTitles,
    required this.rows,
    required this.payments,
    required this.date,
    required this.businessName,
    required this.businessPhone,
    required this.logoPath,
    this.bySubject = const [],
    this.byTeacher = const [],
    this.teacherName = '',
  });

  int get total => rows.fold(0, (a, r) => a + r.amount);
  int get paid => payments.fold(0, (a, p) => a + p.amount);
  int get remaining => total - paid;
  int get copies => rows.fold(0, (a, r) => a + r.copies);

  /// Total paper printed = sheets per copy × copies, summed over all batches.
  int get totalPrintedSheets => rows.fold(0, (a, r) => a + r.sheets * r.copies);

  int _copiesWhere(bool Function(BatchStage) f) => rows.where((r) => f(r.stage)).fold(0, (a, r) => a + r.copies);

  /// Still being printed (ordered or at the shop).
  int get copiesAtShop => _copiesWhere((s) => s.index < BatchStage.received.index);

  /// Received from the shop (including those already delivered).
  int get copiesReceived => _copiesWhere((s) => s.index >= BatchStage.received.index);

  /// Delivered to the teacher.
  int get copiesDelivered => _copiesWhere((s) => s == BatchStage.delivered);

  String get remainingLabel => forShop
      ? (remaining < 0 ? 'دافع زيادة للمطبعة' : 'المتبقي للمطبعة')
      : (remaining < 0 ? 'رصيد للمدرس' : 'المتبقي على المدرس');
  String get scope {
    final subjects = subjectTitles.length == 1 ? subjectTitles.first : '${subjectTitles.length} مواد';
    return teacherName.isEmpty ? subjects : '$teacherName · $subjects';
  }

  String get whatsappText {
    final b = StringBuffer()
      ..writeln('كشف حساب ${forShop ? '' : 'أ/ '}$partyName'.replaceAll('أ/ أ.', 'أ.'))
      ..writeln(teacherName.isEmpty ? subjectTitles.join('، ') : '$teacherName: ${subjectTitles.join('، ')}')
      ..writeln('النسخ: $copies (اتسلم $copiesReceived، لسه في المطبعة $copiesAtShop)')
      ..writeln('الإجمالي: ${Money.format(total)} ج.م')
      ..writeln('المدفوع: ${Money.format(paid)} ج.م')
      ..writeln('$remainingLabel: ${Money.format(remaining.abs())} ج.م');
    void groups(String title, List<StatementGroup> list) {
      if (list.isEmpty) return;
      b.writeln(title);
      for (final g in list) {
        b.writeln('• ${g.title}${g.subtitle.isEmpty ? '' : ' (${g.subtitle})'}: ${g.copies} نسخة · الحساب ${Money.format(g.total)} · اتدفع ${Money.format(g.paid)} · الباقي ${Money.format(g.remaining)} — ${g.stateLabel}');
      }
    }

    groups('ملخص حسب المدرس:', byTeacher);
    groups('ملخص حسب المادة:', bySubject);
    if (businessName.isNotEmpty) b.writeln('— $businessName');
    return b.toString();
  }

  static String _status(Batch b, bool forShop) {
    final s = b.stage;
    final d = b.dateOf(s);
    final label = switch (s) {
      BatchStage.ordered => 'اتطلبت',
      BatchStage.atShop => 'لسه في المطبعة',
      BatchStage.received => forShop ? 'استلمتها' : 'جاهزة للتسليم',
      BatchStage.delivered => forShop ? 'استلمتها واتسلمت' : 'اتسلمت',
    };
    return d == null ? label : '$label ${shortDate(d)}';
  }

  /// [teacherId] limits a print shop report to one teacher's subjects.
  static Statement build({
    required AppStore store,
    required AppSettings settings,
    required bool forShop,
    required int partyId,
    required Set<int> subjectIds,
    int? teacherId,
  }) {
    final subjects = store.subjects
        .where((s) => subjectIds.contains(s.id) && (teacherId == null || s.teacherId == teacherId))
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final rows = <StatementRow>[];
    final payments = <StatementPayment>[];
    final bySubject = <StatementGroup>[];
    final teacherTotals = <int, ({int copies, int total, int paid, int subjects})>{};
    for (final s in subjects) {
      final batches = store.batchesOf(s.id!).where((b) => !forShop || b.printShopId == partyId).toList()
        ..sort((a, b) => a.orderedAt.compareTo(b.orderedAt));
      var sCopies = 0, sTotal = 0, sPaid = 0;
      for (final b in batches) {
        final unit = forShop ? b.costPrice : b.sellPrice;
        final amount = forShop ? b.cost : b.total;
        rows.add(StatementRow(
          '${s.title} · ${store.batchLabel(b)}',
          'سعر النسخة ${Money.format(b.sheets * unit)} ج · اتطلبت ${shortDate(b.orderedAt)}',
          b.copies,
          amount,
          stage: b.stage,
          status: _status(b, forShop),
          sheets: b.sheets,
          unitPrice: unit,
          copyPrice: b.sheets * unit,
        ));
        sCopies += b.copies;
        sTotal += amount;
      }
      for (final p in store.paymentsOf(s.id!, forShop ? PaymentParty.shop : PaymentParty.teacher)) {
        if (forShop && p.printShopId != partyId) continue;
        payments.add(StatementPayment(p.date, p.amount, p.note, s.title));
        sPaid += p.amount;
      }
      final teacher = store.teacher(s.teacherId);
      bySubject.add(StatementGroup(s.title, forShop ? teacher?.name ?? '' : '', sCopies, sTotal, sPaid));
      final t = teacherTotals[s.teacherId];
      teacherTotals[s.teacherId] = (
        copies: (t?.copies ?? 0) + sCopies,
        total: (t?.total ?? 0) + sTotal,
        paid: (t?.paid ?? 0) + sPaid,
        subjects: (t?.subjects ?? 0) + 1,
      );
    }
    payments.sort((a, b) => a.date.compareTo(b.date));
    final teacher = forShop ? null : store.teacher(partyId);
    final shop = forShop ? store.shop(partyId) : null;
    return Statement(
      forShop: forShop,
      partyName: teacher?.name ?? shop?.name ?? '',
      partyPhone: teacher?.phone ?? shop?.phone ?? '',
      subjectTitles: [for (final s in subjects) s.title],
      rows: rows,
      payments: payments,
      date: DateTime.now(),
      businessName: settings.businessName,
      businessPhone: settings.businessPhone,
      logoPath: settings.logoPath,
      bySubject: bySubject.length > 1 ? bySubject : const [],
      byTeacher: forShop && teacherTotals.length > 1
          ? [
              for (final e in teacherTotals.entries)
                StatementGroup(store.teacher(e.key)?.name ?? '', '${e.value.subjects} ${e.value.subjects == 1 ? 'مادة' : 'مواد'}', e.value.copies,
                    e.value.total, e.value.paid),
            ]
          : const [],
      teacherName: forShop && teacherId != null ? store.teacher(teacherId)?.name ?? '' : '',
    );
  }
}

/// Builds an A4 PDF of a statement with Arabic text, right to left.
class StatementPdf {
  static Future<Uint8List> build(Statement st) async {
    final regular = pw.Font.ttf(await rootBundle.load('assets/fonts/IBMPlexSansArabic-Regular.ttf'));
    final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/IBMPlexSansArabic-Bold.ttf'));
    pw.ImageProvider? logo;
    if (st.logoPath.isNotEmpty && File(st.logoPath).existsSync()) {
      logo = pw.MemoryImage(await File(st.logoPath).readAsBytes());
    }
    const navy = PdfColor.fromInt(0xFF1D2B64);
    const teal = PdfColor.fromInt(0xFF3BB8B2);
    const muted = PdfColor.fromInt(0xFF5A6680);
    const ground = PdfColor.fromInt(0xFFE8EEF5);
    const green = PdfColor.fromInt(0xFF1E9E6A);
    const orange = PdfColor.fromInt(0xFFB4570F);
    const red = PdfColor.fromInt(0xFFC0392B);

    pw.Widget cell(String t, {bool b = false, pw.TextAlign align = pw.TextAlign.right, PdfColor? color, double size = 10}) => pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 5),
          child: pw.Text(t, textAlign: align, style: pw.TextStyle(fontSize: size, fontWeight: b ? pw.FontWeight.bold : null, color: color)),
        );

    PdfColor stateColor(PayState s) => switch (s) {
          PayState.paid || PayState.overpaid => green,
          PayState.partial => orange,
          PayState.unpaid => red,
        };

    pw.Widget groupTable(String title, List<StatementGroup> groups) {
      final copies = groups.fold(0, (a, g) => a + g.copies);
      final total = groups.fold(0, (a, g) => a + g.total);
      final paid = groups.fold(0, (a, g) => a + g.paid);
      pw.TableRow line(String a, String b, int c, int t, int p, PayState state, {bool bold = false}) => pw.TableRow(
            decoration: bold ? const pw.BoxDecoration(color: ground) : null,
            children: [
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
                child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  pw.Text(a, style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold)),
                  if (b.isNotEmpty) pw.Text(b, style: const pw.TextStyle(fontSize: 8, color: muted)),
                ]),
              ),
              cell(bold ? '' : payStateLabel(state), align: pw.TextAlign.center, b: true, color: stateColor(state), size: 8.5),
              cell('$c', align: pw.TextAlign.center, b: bold, size: 9),
              cell(Money.format(t), align: pw.TextAlign.left, b: bold, size: 9),
              cell(Money.format(p), align: pw.TextAlign.left, b: bold, color: green, size: 9),
              cell(Money.format(t - p), align: pw.TextAlign.left, b: true, size: 9),
            ],
          );
      return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.SizedBox(height: 14),
        pw.Text(title, style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 4),
        pw.Table(
          border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: ground)),
          columnWidths: {
            0: const pw.FlexColumnWidth(3.0),
            1: const pw.FlexColumnWidth(1.15),
            2: const pw.FlexColumnWidth(0.65),
            3: const pw.FlexColumnWidth(1.3),
            4: const pw.FlexColumnWidth(1.3),
            5: const pw.FlexColumnWidth(1.3),
          },
          children: [
            pw.TableRow(decoration: const pw.BoxDecoration(color: ground), children: [
              cell('البند', b: true, size: 9),
              cell('الحالة', b: true, align: pw.TextAlign.center, size: 9),
              cell('نسخ', b: true, align: pw.TextAlign.center, size: 9),
              cell('الحساب', b: true, align: pw.TextAlign.left, size: 9),
              cell('اتدفع', b: true, align: pw.TextAlign.left, size: 9),
              cell('الباقي', b: true, align: pw.TextAlign.left, size: 9),
            ]),
            for (final g in groups) line(g.title, g.subtitle, g.copies, g.total, g.paid, g.state),
            line('الإجمالي', '', copies, total, paid, payState(total: total, paid: paid), bold: true),
          ],
        ),
      ]);
    }

    final doc = pw.Document(theme: pw.ThemeData.withFont(base: regular, bold: bold));
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      textDirection: pw.TextDirection.rtl,
      margin: const pw.EdgeInsets.all(32),
      header: (_) => pw.Container(
        padding: const pw.EdgeInsets.only(bottom: 10),
        margin: const pw.EdgeInsets.only(bottom: 12),
        decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: navy, width: 2))),
        child: pw.Row(children: [
          if (logo != null) pw.Container(width: 44, height: 44, margin: const pw.EdgeInsets.only(left: 10), child: pw.Image(logo)),
          pw.Expanded(
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text(st.businessName.isEmpty ? 'Printora' : st.businessName, style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold)),
              if (st.businessPhone.isNotEmpty) pw.Text(st.businessPhone, style: const pw.TextStyle(fontSize: 10, color: muted)),
            ]),
          ),
          pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
            pw.Text(st.forShop ? 'كشف حساب المطبعة' : 'كشف حساب', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: navy)),
            pw.Text(longDate(st.date), style: const pw.TextStyle(fontSize: 10, color: muted)),
          ]),
        ]),
      ),
      footer: (c) => pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        pw.Text('شكراً لتعاملكم معنا', style: const pw.TextStyle(fontSize: 9, color: muted)),
        pw.Text('صفحة ${c.pageNumber} من ${c.pagesCount}', style: const pw.TextStyle(fontSize: 9, color: muted)),
      ]),
      build: (_) => [
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          pw.Text('${st.forShop ? 'المطبعة' : 'السادة'} / ${st.partyName}', style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
          pw.Text(st.scope, style: const pw.TextStyle(fontSize: 10, color: muted)),
        ]),
        pw.SizedBox(height: 12),
        pw.Table(
          columnWidths: {
            0: const pw.FlexColumnWidth(3.1),
            1: const pw.FlexColumnWidth(0.75),
            2: const pw.FlexColumnWidth(1.15),
            3: const pw.FlexColumnWidth(0.75),
            4: const pw.FlexColumnWidth(1.35),
          },
          border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: ground)),
          children: [
            pw.TableRow(decoration: const pw.BoxDecoration(color: ground), children: [
              cell('البند', b: true, size: 9),
              cell('ورق', b: true, align: pw.TextAlign.center, size: 9),
              cell(st.forShop ? 'سعر التكلفة' : 'سعر البيع', b: true, align: pw.TextAlign.center, size: 9),
              cell('نسخ', b: true, align: pw.TextAlign.center, size: 9),
              cell('الإجمالي', b: true, align: pw.TextAlign.left, size: 9),
            ]),
            for (final r in st.rows)
              pw.TableRow(children: [
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 5),
                  child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                    pw.Text(r.title, style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold)),
                    pw.Text(r.detail, style: const pw.TextStyle(fontSize: 8, color: muted)),
                    if (r.status.isNotEmpty)
                      pw.Text(r.status,
                          style: pw.TextStyle(
                            fontSize: 8,
                            fontWeight: pw.FontWeight.bold,
                            color: r.stage.index >= BatchStage.received.index ? green : orange,
                          )),
                  ]),
                ),
                cell('${r.sheets}', align: pw.TextAlign.center, size: 9),
                cell(Money.price(r.unitPrice), align: pw.TextAlign.center, b: true, size: 9),
                cell('${r.copies}', align: pw.TextAlign.center, size: 9),
                cell(Money.format(r.amount), b: true, align: pw.TextAlign.left, size: 9.5),
              ]),
            pw.TableRow(decoration: const pw.BoxDecoration(color: ground), children: [
              cell('الإجمالي العام · ${st.copies} نسخة · ${st.totalPrintedSheets} ورقة مطبوعة', b: true, size: 9),
              cell('', size: 9),
              cell('', size: 9),
              cell('', size: 9),
              cell(Money.format(st.total), b: true, align: pw.TextAlign.left, size: 10),
            ]),
          ],
        ),
        if (st.payments.isNotEmpty) ...[
          pw.SizedBox(height: 14),
          pw.Text('المدفوعات', style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 4),
          pw.Table(
            border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: ground)),
            columnWidths: {0: const pw.FlexColumnWidth(2), 1: const pw.FlexColumnWidth(4), 2: const pw.FlexColumnWidth(2)},
            children: [
              for (final p in st.payments)
                pw.TableRow(children: [
                  cell(longDate(p.date)),
                  cell([p.subject, if (p.note.isNotEmpty) p.note].join(' · '), color: muted),
                  cell(Money.format(p.amount), b: true, align: pw.TextAlign.left),
                ]),
            ],
          ),
        ],
        if (st.byTeacher.isNotEmpty) groupTable('ملخص حسب المدرس', st.byTeacher),
        if (st.bySubject.isNotEmpty) groupTable('ملخص حسب المادة', st.bySubject),
        pw.SizedBox(height: 16),
        pw.Text(
          'اتصور ${st.copies} نسخة · ${st.totalPrintedSheets} ورقة مطبوعة · ${st.forShop ? 'استلمت ${st.copiesReceived} · لسه في المطبعة ${st.copiesAtShop}' : 'اتسلم ${st.copiesDelivered} · لسه متسلمش ${st.copies - st.copiesDelivered}'}',
          style: const pw.TextStyle(fontSize: 10, color: muted),
        ),
        pw.SizedBox(height: 6),
        pw.Container(
          padding: const pw.EdgeInsets.all(10),
          decoration: pw.BoxDecoration(border: pw.Border.all(color: ground), borderRadius: pw.BorderRadius.circular(6)),
          child: pw.Column(children: [
            _sumRow('إجمالي الورق المطبوع', '${st.totalPrintedSheets} ورقة'),
            _sumRow('الإجمالي (${st.copies} نسخة)', '${Money.format(st.total)} ج.م'),
            _sumRow('المدفوع', '${Money.format(st.paid)} ج.م'),
            pw.SizedBox(height: 6),
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: pw.BoxDecoration(color: navy, borderRadius: pw.BorderRadius.circular(6)),
              child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
                pw.Text(st.remainingLabel, style: pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold)),
                pw.Text('${Money.format(st.remaining.abs())} ج.م', style: pw.TextStyle(color: teal, fontWeight: pw.FontWeight.bold, fontSize: 14)),
              ]),
            ),
          ]),
        ),
      ],
    ));
    return doc.save();
  }

  static pw.Widget _sumRow(String a, String b) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 2),
        child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          pw.Text(a, style: const pw.TextStyle(fontSize: 11)),
          pw.Text(b, style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
        ]),
      );

  static Future<File> saveTemp(Uint8List bytes, String name) async {
    final f = File('${(await getTemporaryDirectory()).path}/$name');
    await f.writeAsBytes(bytes, flush: true);
    return f;
  }
}
