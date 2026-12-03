import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../core/format.dart';
import '../core/money.dart';
import '../data/models.dart';
import '../data/store.dart';
import 'settings.dart';

class StatementRow {
  final String title;
  final String detail;
  final int copies;
  final int amount;
  const StatementRow(this.title, this.detail, this.copies, this.amount);
}

class StatementPayment {
  final DateTime date;
  final int amount;
  final String note;
  final String subject;
  const StatementPayment(this.date, this.amount, this.note, this.subject);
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
  });

  int get total => rows.fold(0, (a, r) => a + r.amount);
  int get paid => payments.fold(0, (a, p) => a + p.amount);
  int get remaining => total - paid;
  int get copies => rows.fold(0, (a, r) => a + r.copies);
  String get remainingLabel => forShop
      ? (remaining < 0 ? 'دافع زيادة للمطبعة' : 'المتبقي للمطبعة')
      : (remaining < 0 ? 'رصيد للمدرس' : 'المتبقي على المدرس');
  String get scope => subjectTitles.length == 1 ? subjectTitles.first : '${subjectTitles.length} مواد';

  String get whatsappText {
    final b = StringBuffer()
      ..writeln('كشف حساب ${forShop ? '' : 'أ/ '}$partyName'.replaceAll('أ/ أ.', 'أ.'))
      ..writeln(subjectTitles.join('، '))
      ..writeln('الإجمالي: ${Money.format(total)} ج.م')
      ..writeln('المدفوع: ${Money.format(paid)} ج.م')
      ..writeln('$remainingLabel: ${Money.format(remaining.abs())} ج.م');
    if (businessName.isNotEmpty) b.writeln('— $businessName');
    return b.toString();
  }

  static Statement build({
    required AppStore store,
    required AppSettings settings,
    required bool forShop,
    required int partyId,
    required Set<int> subjectIds,
  }) {
    final subjects = store.subjects.where((s) => subjectIds.contains(s.id)).toList()..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final rows = <StatementRow>[];
    final payments = <StatementPayment>[];
    for (final s in subjects) {
      final batches = store.batchesOf(s.id!).where((b) => !forShop || b.printShopId == partyId).toList()
        ..sort((a, b) => a.orderedAt.compareTo(b.orderedAt));
      for (final b in batches) {
        final unit = forShop ? b.costPrice : b.sellPrice;
        rows.add(StatementRow(
          '${s.title} · ${store.batchLabel(b)}',
          '${b.sheets} ورقة × ${Money.price(unit)} = ${Money.format(b.sheets * unit)} ج للنسخة · ${shortDate(b.orderedAt)}',
          b.copies,
          forShop ? b.cost : b.total,
        ));
      }
      for (final p in store.paymentsOf(s.id!, forShop ? PaymentParty.shop : PaymentParty.teacher)) {
        if (forShop && p.printShopId != partyId) continue;
        payments.add(StatementPayment(p.date, p.amount, p.note, s.title));
      }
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

    final doc = pw.Document(theme: pw.ThemeData.withFont(base: regular, bold: bold));
    pw.Widget cell(String t, {bool b = false, pw.TextAlign align = pw.TextAlign.right, PdfColor? color}) => pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
          child: pw.Text(t, textAlign: align, style: pw.TextStyle(fontSize: 10, fontWeight: b ? pw.FontWeight.bold : null, color: color)),
        );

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
              pw.Text(st.businessName.isEmpty ? 'حسابات التصوير' : st.businessName, style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold)),
              if (st.businessPhone.isNotEmpty) pw.Text(st.businessPhone, style: const pw.TextStyle(fontSize: 10, color: muted)),
            ]),
          ),
          pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
            pw.Text('كشف حساب', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: navy)),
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
          pw.Text('السادة / ${st.partyName}', style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
          pw.Text(st.subjectTitles.join('، '), style: const pw.TextStyle(fontSize: 10, color: muted)),
        ]),
        pw.SizedBox(height: 12),
        pw.Table(
          columnWidths: {0: const pw.FlexColumnWidth(5), 1: const pw.FlexColumnWidth(1.2), 2: const pw.FlexColumnWidth(1.8)},
          border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: ground)),
          children: [
            pw.TableRow(decoration: const pw.BoxDecoration(color: ground), children: [
              cell('البند', b: true),
              cell('نسخ', b: true, align: pw.TextAlign.center),
              cell(st.forShop ? 'التكلفة' : 'المبلغ', b: true, align: pw.TextAlign.left),
            ]),
            for (final r in st.rows)
              pw.TableRow(children: [
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                  child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                    pw.Text(r.title, style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
                    pw.Text(r.detail, style: const pw.TextStyle(fontSize: 8.5, color: muted)),
                  ]),
                ),
                cell('${r.copies}', align: pw.TextAlign.center),
                cell(Money.format(r.amount), b: true, align: pw.TextAlign.left),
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
        pw.SizedBox(height: 16),
        pw.Container(
          padding: const pw.EdgeInsets.all(10),
          decoration: pw.BoxDecoration(border: pw.Border.all(color: ground), borderRadius: pw.BorderRadius.circular(6)),
          child: pw.Column(children: [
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
