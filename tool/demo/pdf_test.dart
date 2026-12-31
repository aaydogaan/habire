import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:habire/core/pdf.dart';
import 'package:habire/core/report.dart';
import 'package:habire/ui/report_page.dart';
import 'package:intl/date_symbol_data_local.dart';
import '../../test/journey_test.dart' show full;

/// Örnek raporu gözle bakmak için yazar: flutter test tool/demo/pdf_test.dart
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('örnek PDF', () async {
    await initializeDateFormatting('tr');
    final s = full(), d = reportDays(s), r = reportFor(s, d.first);
    final out = File('build/ornek-rapor.pdf');
    await out.writeAsBytes(await reportPdf(name: 'Deneme', r: r, headline: reportHeadline(r), rows: reportRows(r, reportFor(s, d[1]))));
  });
}
