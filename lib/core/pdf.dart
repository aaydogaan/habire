import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'report.dart';

/// Haftalık raporun tek sayfalık PDF hali.
Future<Uint8List> reportPdf({required String name, required WeekReport r, required String headline, required List<(String, String, String?)> rows}) async {
  final medium = pw.Font.ttf(await rootBundle.load('assets/fonts/Manrope-Medium.ttf'));
  final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/Manrope-ExtraBold.ttf'));
  const navy = PdfColor.fromInt(0xFF030C35), mute = PdfColor.fromInt(0xFF555C8C), line = PdfColor.fromInt(0xFFDFE2F8), soft = PdfColor.fromInt(0xFFF2F3FF);
  pw.TextStyle t(double s, {bool b = false, PdfColor color = navy}) => pw.TextStyle(font: b ? bold : medium, fontSize: s, color: color, lineSpacing: 2);
  // Yazı tipinde bulunmayan eksi işareti yerine kısa çizgi.
  String x(String s) => s.replaceAll('−', '-');
  final f = DateFormat('d MMMM y', 'tr'), before = rows.any((e) => e.$3 != null);
  final doc = pw.Document(title: 'Habire ${r.week}. hafta', author: 'Habire');
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(48),
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    footer: (_) => pw.Text('Kalori ve açık değerleri tahmindir.', style: t(9, color: mute)),
    build: (_) => [
      pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        pw.Text('habire', style: t(20, b: true)),
        pw.Text('${name.isEmpty ? '' : '$name, '}${r.week}. hafta', style: t(11, color: mute)),
      ]),
      pw.SizedBox(height: 30),
      pw.Text(x(headline), style: t(26, b: true)),
      pw.SizedBox(height: 8),
      pw.Text('${f.format(r.from)} ile ${f.format(r.to)} arası', style: t(11, color: mute)),
      pw.SizedBox(height: 24),
      pw.Table(
        border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: line)),
        columnWidths: {0: const pw.FlexColumnWidth(3), 1: const pw.FlexColumnWidth(2), if (before) 2: const pw.FlexColumnWidth(2)},
        children: [
          pw.TableRow(children: [
            for (final h in ['', 'Bu hafta', if (before) 'Önceki hafta'])
              pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 8), child: pw.Text(h, textAlign: h.isEmpty ? pw.TextAlign.left : pw.TextAlign.right, style: t(10, color: mute))),
          ]),
          for (final e in rows)
            pw.TableRow(children: [
              pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 7), child: pw.Text(e.$1, style: t(12))),
              pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 7), child: pw.Text(x(e.$2), textAlign: pw.TextAlign.right, style: t(12, b: true))),
              if (before) pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 7), child: pw.Text(x(e.$3 ?? 'yok'), textAlign: pw.TextAlign.right, style: t(12, color: mute))),
            ]),
        ],
      ),
      if (r.notes.isNotEmpty) ...[
        pw.SizedBox(height: 26),
        pw.Text('Dikkatimi çekenler', style: t(15, b: true)),
        pw.SizedBox(height: 8),
        for (final n in r.notes) pw.Padding(padding: const pw.EdgeInsets.only(bottom: 6), child: pw.Text(x(n), style: t(12))),
      ],
      pw.SizedBox(height: 20),
      pw.Container(
        width: double.infinity,
        padding: const pw.EdgeInsets.all(18),
        decoration: const pw.BoxDecoration(color: soft, borderRadius: pw.BorderRadius.all(pw.Radius.circular(14))),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text('Gelecek haftanın küçük hedefi', style: t(10.5, color: mute)),
          pw.SizedBox(height: 5),
          pw.Text(x(r.next), style: t(14, b: true)),
        ]),
      ),
    ],
  ));
  return doc.save();
}
