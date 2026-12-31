import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../core/calorie.dart';
import '../core/journey.dart';
import '../core/report.dart';
import 'body_photos.dart';
import 'report_page.dart';
import 'theme.dart';

/// Kilo kaydedilince açılır: önce sonuç, altında not.
class WeighResultPage extends StatefulWidget {
  const WeighResultPage({super.key});
  @override
  State<WeighResultPage> createState() => _WeighResultPageState();
}

class _WeighResultPageState extends State<WeighResultPage> {
  late final note = TextEditingController(text: store.weighNotes[dayKey(store.now())]);

  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  void _close() {
    store.setNote(store.weighNotes, store.now(), note.text);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final j = Journey(store), name = store.profile.name, h = store.now().hour;
    final week = j.around(7), prev = week ?? j.previous;
    final d = prev == null ? null : j.now - prev.$2;
    final since = week != null ? 'geçen haftaya' : (prev == null ? '' : '${DateFormat('d MMMM', 'tr').format(prev.$1)} tartısına');
    final (big, line) = d == null
        ? (n1(j.now), 'İlk tartın yazıldı. Karşılaştırma bir sonraki tartıda başlar.')
        : d.abs() < .05
            ? ('Aynı', '${since[0].toUpperCase()}${since.substring(1)} göre değişmemiş. Sabit kalmak da bir sonuç.')
            : d < 0
                ? (signedKg(d), '${since[0].toUpperCase()}${since.substring(1)} göre ${_amount(d)} azaldın.')
                : (signedKg(d), '${since[0].toUpperCase()}${since.substring(1)} göre ${_amount(d)} fazla. Su ve tuz bunu tek başına yapabilir, asıl eğilime bak.');
    final reports = reportDays(store);
    final fresh = reports.isNotEmpty && daysBetween(reports.first, store.now()) == 0;
    return PopScope(
      onPopInvokedWithResult: (done, _) {
        if (done && note.text != (store.weighNotes[dayKey(store.now())] ?? '')) store.setNote(store.weighNotes, store.now(), note.text);
      },
      child: SubPage(
        bottom: Row(children: [
          if (fresh) ...[
            Expanded(child: Btn('Haftanın raporu', primary: false, onTap: () => go(context, const ReportPage()))),
            const SizedBox(width: 10),
          ],
          Expanded(child: Btn('Tamam', onTap: _close)),
        ]),
        children: [
          Text('${h < 12 ? 'Günaydın' : (h < 18 ? 'Merhaba' : 'İyi akşamlar')}${name.isEmpty ? '' : ' $name'}', style: ts(18, w: 700, color: c.mute)),
          const SizedBox(height: 14),
          FittedBox(alignment: Alignment.centerLeft, fit: BoxFit.scaleDown, child: Text(big, style: ts(72, w: 800, h: 1.02, ls: -4))),
          const SizedBox(height: 8),
          Text(line, style: ts(18, w: 600, h: 1.4)),
          const SizedBox(height: 24),
          Panel(
            child: Column(children: [
              if (prev != null) InfoRow(week != null ? 'Geçen hafta' : DateFormat('d MMMM', 'tr').format(prev.$1), '${n1(prev.$2)} kg'),
              InfoRow('Bugün', '${n1(j.now)} kg'),
              if (d != null) InfoRow(week != null ? 'Haftalık değişim' : 'Değişim', signedKg(d)),
              InfoRow('Toplam değişim', signedKg(-j.lost)),
              InfoRow('Hedefe kalan', '${n1(j.left)} kg', last: true),
            ]),
          ),
          const SizedBox(height: 22),
          Text('Bu tartıya not', style: ts(17, w: 800)),
          const SizedBox(height: 8),
          TextField(controller: note, minLines: 1, maxLines: 4, maxLength: 300, textCapitalization: TextCapitalization.sentences, style: ts(16),
              decoration: field('Dün geç yedim, az uyudum...').copyWith(fillColor: c.card, counterText: '')),
          if (store.photoDue) ...[
            const SizedBox(height: 16),
            Panel(child: InfoRow('Bu ayın fotoğrafı', 'Çek', last: true, onTap: () => go(context, const BodyPhotosPage()))),
          ],
        ],
      ),
    );
  }

  static String _amount(double d) => d.abs() < 1 ? '${(d.abs() * 1000 / 100).round() * 100} gram' : '${n1(d.abs())} kilo';
}
