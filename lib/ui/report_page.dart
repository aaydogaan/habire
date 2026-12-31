import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:printing/printing.dart';
import '../core/pdf.dart';
import '../core/report.dart';
import 'theme.dart';

/// Raporun ilk cümlesi; ekran ve PDF aynı cümleyi kullanır.
String reportHeadline(WeekReport r) {
  final d = r.change;
  if (d == null) return r.logged == 0 ? 'Bu hafta pek kayıt yok.' : 'Bu hafta ${r.logged} gün yazdın.';
  if (d.abs() < .05) return 'Geçen haftayla aynı kilodasın.';
  final a = d.abs() < 1 ? '${(d.abs() * 10).round() * 100} gram' : '${n1(d.abs())} kilo';
  return d < 0 ? 'Geçen haftaya göre $a azaldın.' : 'Geçen haftaya göre $a arttın. Tek hafta bir şey söylemez.';
}

/// Etiket, bu hafta, önceki hafta. Verisi olmayan satır hiç yazılmaz.
List<(String, String, String?)> reportRows(WeekReport r, WeekReport? b) {
  final out = <(String, String, String?)>[];
  void add<T>(String l, T? a, T? p, String Function(T) f) {
    if (a != null) out.add((l, f(a), p == null ? null : f(p)));
  }
  add('Kilo değişimi', r.change, b?.change, signedKg);
  add('Toplam adım', r.steps, b?.steps, (v) => n0(v));
  add('Günlük ortalama adım', r.avgSteps, b?.avgSteps, (v) => n0(v));
  add('Ortalama su', r.avgWater, b?.avgWater, (v) => '${n1(v / 1000)} L');
  add('Ortalama uyku', r.avgSleep, b?.avgSleep, (v) => '${v.round() ~/ 60} sa ${v.round() % 60} dk');
  add('Ortalama kalori', r.avgKcal, b?.avgKcal, (v) => n0(v));
  add('Ortalama açık', r.avgDeficit, b?.avgDeficit, (v) => '${n0(v)} kcal');
  out.add(('Yemek yazılan gün', '${r.logged}/${r.days}', b == null || b.days == 0 ? null : '${b.logged}/${b.days}'));
  if (r.eatenOut > 0 || (b?.eatenOut ?? 0) > 0) out.add(('Dışarıda yenen öğün', '${r.eatenOut}', b == null ? null : '${b.eatenOut}'));
  if (r.exercise > 0 || (b?.exercise ?? 0) > 0) out.add(('Egzersiz yapılan gün', '${r.exercise}', b == null ? null : '${b.exercise}'));
  return out;
}

class ReportPage extends StatefulWidget {
  const ReportPage({super.key});
  @override
  State<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends State<ReportPage> {
  int i = 0;
  bool compare = false, busy = false;

  Future<void> _pdf(WeekReport r, WeekReport? b) async {
    setState(() => busy = true);
    try {
      final bytes = await reportPdf(name: store.profile.name, r: r, headline: reportHeadline(r), rows: reportRows(r, b));
      await Printing.sharePdf(bytes: bytes, filename: 'habire-${r.week}-hafta.pdf');
    } catch (e) {
      debugPrint('PDF: $e');
      if (mounted) toast(context, 'PDF hazırlanamadı.');
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final days = reportDays(store);
          if (days.isEmpty) {
            return SubPage(children: [
              Text('Haftalık rapor', style: ts(30, w: 800, h: 1.15)),
              const SizedBox(height: 8),
              Text('İlk raporun, başlangıçtan en az üç gün sonraki ilk tartı gününde burada olacak. Ne kadar yazarsan o kadar şey söyler.', style: ts(17, color: c.mute)),
            ]);
          }
          i = i.clamp(0, days.length - 1);
          final r = reportFor(store, days[i]), b = i + 1 < days.length ? reportFor(store, days[i + 1]) : null;
          final f = DateFormat('d MMMM', 'tr'), showB = compare && b != null;
          return SubPage(
            actions: [
              IconBtn(Icons.chevron_left_rounded, 'Önceki hafta', size: 44, bg: c.card, onTap: i + 1 < days.length ? () => setState(() => i++) : null),
              const SizedBox(width: 6),
              IconBtn(Icons.chevron_right_rounded, 'Sonraki hafta', size: 44, bg: c.card, onTap: i > 0 ? () => setState(() => i--) : null),
              const SizedBox(width: 6),
              IconBtn(CupertinoIcons.share, 'PDF olarak paylaş', size: 44, bg: c.card, onTap: busy ? null : () => _pdf(r, b)),
            ],
            children: [
              Text('${r.week}. hafta', style: ts(17, w: 700, color: c.accent)),
              const SizedBox(height: 4),
              Text(reportHeadline(r), style: ts(32, w: 800, h: 1.18)),
              const SizedBox(height: 8),
              Text('${f.format(r.from.isBefore(store.startDay) ? store.startDay : r.from)} ile ${f.format(r.to)} arası', style: ts(16, color: c.mute)),
              const SizedBox(height: 20),
              Panel(
                child: Column(children: [
                  if (showB)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(children: [
                        const Spacer(flex: 5),
                        Expanded(flex: 3, child: Text('Bu hafta', textAlign: TextAlign.right, style: ts(14, w: 650, color: c.mute))),
                        Expanded(flex: 3, child: Text('Önceki', textAlign: TextAlign.right, style: ts(14, w: 650, color: c.mute))),
                      ]),
                    ),
                  for (final (k, x) in reportRows(r, b).indexed)
                    if (!showB)
                      InfoRow(x.$1, x.$2, last: k == reportRows(r, b).length - 1)
                    else
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        decoration: BoxDecoration(border: k == 0 ? null : Border(top: BorderSide(color: c.line))),
                        child: Row(children: [
                          Expanded(flex: 5, child: Text(x.$1, style: ts(15, w: 620, h: 1.3))),
                          Expanded(flex: 3, child: Text(x.$2, textAlign: TextAlign.right, style: ts(15, w: 800, h: 1.3))),
                          Expanded(flex: 3, child: Text(x.$3 ?? 'yok', textAlign: TextAlign.right, style: ts(15, w: 620, h: 1.3, color: c.mute))),
                        ]),
                      ),
                ]),
              ),
              if (b != null) ...[
                const SizedBox(height: 12),
                Align(alignment: Alignment.centerLeft, child: Tag('Önceki haftayla karşılaştır', bg: c.card, on: compare, onTap: () => setState(() => compare = !compare))),
              ],
              if (r.notes.isNotEmpty) ...[
                const SizedBox(height: 28),
                Text('Dikkatimi çekenler', style: ts(21, w: 800)),
                const SizedBox(height: 10),
                for (final n in r.notes) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(n, style: ts(17, w: 600, h: 1.4))),
              ],
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
                decoration: BoxDecoration(color: c.dark ? const Color(0xFF101C58) : navy, borderRadius: BorderRadius.circular(28)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Gelecek haftanın küçük hedefi', style: ts(15.5, w: 650, color: periSoft)),
                  const SizedBox(height: 6),
                  Text(r.next, style: ts(20, w: 750, h: 1.35, color: Colors.white)),
                ]),
              ),
            ],
          );
        },
      );
}
