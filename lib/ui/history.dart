import 'dart:math';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../core/calorie.dart';
import '../core/journey.dart';
import 'quantity.dart';
import 'theme.dart';

/// Aralık seçilen kilo grafiği. Parmakla gezince o tartının tarihi, kilosu ve notu okunur.
class WeightHistory extends StatefulWidget {
  WeightHistory({super.key});
  @override
  State<WeightHistory> createState() => _WeightHistoryState();
}

class _WeightHistoryState extends State<WeightHistory> {
  int? range = 90;
  int? picked;

  @override
  Widget build(BuildContext context) {
    final j = Journey(store), l = j.within(range);
    final sel = picked != null && picked! < l.length ? l[picked!] : null;
    final f = DateFormat('d MMMM', 'tr');
    final lo = l.isEmpty ? null : l.reduce((a, b) => a.$2 <= b.$2 ? a : b), hi = l.isEmpty ? null : l.reduce((a, b) => a.$2 >= b.$2 ? a : b);
    final week = j.change(7), month = j.change(30), rate = j.weekly(range);
    final note = sel == null ? null : store.weighNotes[dayKey(sel.$1)];
    return Panel(
      title: 'Kilo grafiği',
      note: sel == null
          ? (l.length < 2 ? 'Bu aralıkta ikinci tartıdan sonra çizgi oluşur.' : 'Çizgi genel eğilim, noktalar tartıların.')
          : '${f.format(sel.$1)}: ${n1(sel.$2)} kg${note == null ? '' : '. $note'}',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          for (final (t, v) in const [('1 ay', 30), ('3 ay', 90), ('6 ay', 182), ('Tümü', null)])
            Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 2.5), child: Tag(t, pad: 0, min: 0, on: range == v, onTap: () => setState(() {
              range = v;
              picked = null;
            })))),
        ]),
        const SizedBox(height: 14),
        LayoutBuilder(builder: (_, b) {
          final size = Size(b.maxWidth, 210);
          void pick(Offset o) {
            if (l.isEmpty) return;
            final x = _HistoryPainter.xs(l, size);
            var best = 0;
            for (var i = 1; i < x.length; i++) {
              if ((x[i] - o.dx).abs() < (x[best] - o.dx).abs()) best = i;
            }
            if (best != picked) {
              HapticFeedback.selectionClick();
              setState(() => picked = best);
            }
          }
          return Semantics(
            label: l.isEmpty ? 'Kilo grafiği, tartı yok' : 'Kilo grafiği, ${l.length} tartı, en düşük ${n1(lo!.$2)}, en yüksek ${n1(hi!.$2)}',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => pick(d.localPosition),
              onHorizontalDragUpdate: (d) => pick(d.localPosition),
              child: CustomPaint(size: size, painter: _HistoryPainter(l, weightTrend({for (final x in l) x.$1: x.$2}), j.start, j.goal, range == null, picked, c)),
            ),
          );
        }),
        const SizedBox(height: 8),
        InfoRow('Haftalık değişim', week == null ? 'veri az' : signedKg(week), strong: week != null),
        InfoRow('Aylık değişim', month == null ? 'veri az' : signedKg(month), strong: month != null),
        InfoRow('Haftalık ortalama', rate == null ? 'veri az' : signedKg(rate), strong: rate != null),
        if (lo != null) InfoRow('En düşük', '${n1(lo.$2)} kg, ${f.format(lo.$1)}'),
        if (hi != null) InfoRow('En yüksek', '${n1(hi.$2)} kg, ${f.format(hi.$1)}', last: true),
      ]),
    );
  }
}

class _HistoryPainter extends CustomPainter {
  final List<(DateTime, double)> l;
  final Map<DateTime, double> trend;
  final double start, goal;
  final bool all;
  final int? picked;
  final Palette pal;
  _HistoryPainter(this.l, this.trend, this.start, this.goal, this.all, this.picked, this.pal);

  static List<double> xs(List<(DateTime, double)> l, Size s) {
    final span = max(1, daysBetween(l.first.$1, l.last.$1));
    return [for (final x in l) l.length == 1 ? s.width / 2 : 8 + (s.width - 16) * daysBetween(l.first.$1, x.$1) / span];
  }

  @override
  void paint(Canvas canvas, Size s) {
    void label(String t, Offset o, {double align = 0, Color? color, double size = 13}) {
      final tp = TextPainter(text: TextSpan(text: t, style: ts(size, w: 700, h: 1.2, color: color ?? pal.mute)), textDirection: TextDirection.ltr)..layout();
      tp.paint(canvas, Offset((o.dx - tp.width * align).clamp(0, s.width - tp.width), o.dy));
    }
    final vals = [for (final x in l) x.$2, if (all || l.isEmpty) ...[start, goal]];
    var hi = vals.reduce(max), lo = vals.reduce(min);
    final padY = max(.4, (hi - lo) * .08);
    hi += padY;
    lo -= padY;
    const top = 16.0, bottom = 30.0;
    double y(double w) => top + (s.height - top - bottom) * (hi - w) / (hi - lo);
    // Başlangıç ve hedef: aralığa sığıyorsa çizgi, sığmıyorsa kenarda ok.
    void guide(String name, double w, Color col) {
      final inside = w <= hi && w >= lo;
      if (inside) {
        final p = Paint()..color = col..strokeWidth = 1.6;
        for (var x = 0.0; x < s.width; x += 9) {
          canvas.drawLine(Offset(x, y(w)), Offset(min(x + 4.5, s.width), y(w)), p);
        }
        label('$name ${n1(w)}', Offset(s.width, y(w) + (w == goal ? -17 : 3)), align: 1, color: col);
      } else {
        label('$name ${n1(w)} ${w > hi ? '↑' : '↓'}', Offset(s.width, w > hi ? 0 : s.height - bottom - 14), align: 1, color: col);
      }
    }
    guide('Başlangıç', start, pal.mute);
    guide('Hedef', goal, pal.accent);
    if (l.isEmpty) return;
    final x = xs(l, s);
    if (l.length > 1) {
      final p = [for (var i = 0; i < l.length; i++) Offset(x[i], y((trend[l[i].$1] ?? l[i].$2).clamp(lo, hi)))];
      final path = Path()..moveTo(p[0].dx, p[0].dy);
      for (var i = 1; i < p.length; i++) {
        final m = (p[i - 1].dx + p[i].dx) / 2;
        path.cubicTo(m, p[i - 1].dy, m, p[i].dy, p[i].dx, p[i].dy);
      }
      canvas.drawPath(path, Paint()..color = pal.ink..style = PaintingStyle.stroke..strokeWidth = 2.6..strokeCap = StrokeCap.round);
    }
    for (var i = 0; i < l.length; i++) {
      final o = Offset(x[i], y(l[i].$2));
      if (i == picked) canvas.drawLine(Offset(x[i], top), Offset(x[i], s.height - bottom), Paint()..color = pal.line..strokeWidth = 2);
      canvas.drawCircle(o, i == picked ? 9 : 5.5, Paint()..color = pal.card);
      canvas.drawCircle(o, i == picked ? 7 : 4, Paint()..color = i == picked || i == l.length - 1 ? pal.ink : peri);
    }
    final f = DateFormat('d MMM', 'tr');
    label(f.format(l.first.$1), Offset(0, s.height - 18));
    if (l.length > 1) label(f.format(l.last.$1), Offset(s.width, s.height - 18), align: 1);
  }

  @override
  bool shouldRepaint(_HistoryPainter o) => true;
}

/// Bütün tartılar, notlarıyla.
class WeighLogPage extends StatelessWidget {
  const WeighLogPage({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final l = Journey(store).log.reversed.toList();
          return SubPage(children: [
            Text('Tartı kayıtları', style: ts(30, w: 800, h: 1.15)),
            const SizedBox(height: 16),
            if (l.isEmpty) Text('Henüz tartı yok.', style: ts(16, color: c.mute)),
            for (final (i, (d, w)) in l.indexed)
              Press(
                onTap: () => sheet(context, _WeighEdit(day: d)),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(DateFormat('d MMMM y', 'tr').format(d), style: ts(16.5, w: 700)),
                        if (store.weighNotes[dayKey(d)] != null) Text(store.weighNotes[dayKey(d)]!, style: ts(15, color: c.mute)),
                      ]),
                    ),
                    const SizedBox(width: 12),
                    Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text('${n1(w)} kg', style: ts(17, w: 800)),
                      if (i + 1 < l.length) Text((w - l[i + 1].$2).abs() < .05 ? 'aynı' : signedKg(w - l[i + 1].$2), style: ts(14.5, color: c.mute)),
                    ]),
                  ]),
                ),
              ),
          ]);
        },
      );
}

class _WeighEdit extends StatefulWidget {
  final DateTime day;
  const _WeighEdit({required this.day});
  @override
  State<_WeighEdit> createState() => _WeighEditState();
}

class _WeighEditState extends State<_WeighEdit> {
  late double kg = store.weights[dayKey(widget.day)]!;
  late final note = TextEditingController(text: store.weighNotes[dayKey(widget.day)]);
  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Expanded(child: Text(DateFormat('d MMMM', 'tr').format(widget.day), style: ts(24, w: 800))),
          Text('${n1(kg)} kg', style: ts(30, w: 800)),
        ]),
        const SizedBox(height: 8),
        Ruler(value: kg, step: .1, major: 10, gap: 11, min: 40, max: 250, label: n0, onChanged: (v) => setState(() => kg = (v * 10).round() / 10)),
        const SizedBox(height: 10),
        TextField(controller: note, maxLines: 3, minLines: 1, style: ts(16), decoration: field('Not')),
        const SizedBox(height: 16),
        Row(children: [
          IconBtn(CupertinoIcons.trash, 'Bu tartıyı sil', size: 56, onTap: () {
            store.removeWeight(widget.day);
            Navigator.pop(context);
          }),
          const SizedBox(width: 10),
          Expanded(child: Btn('Kaydet', onTap: () {
            store.change(() => store.weights[dayKey(widget.day)] = kg);
            store.setNote(store.weighNotes, widget.day, note.text);
            Navigator.pop(context);
          })),
        ]),
      ]);
}

const measureNames = {'bel': 'Bel', 'gogus': 'Göğüs', 'kalca': 'Kalça', 'kol': 'Kol'};

/// Mezura ölçüleri: tartı durduğunda da değişimi gösterebilir.
class MeasuresPage extends StatefulWidget {
  const MeasuresPage({super.key});
  @override
  State<MeasuresPage> createState() => _MeasuresPageState();
}

class _MeasuresPageState extends State<MeasuresPage> {
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final days = store.measures.keys.toList()..sort();
          return SubPage(
            bottom: SizedBox(width: double.infinity, child: Btn('Bugün ölç', onTap: () => sheet(context, const _MeasureSheet()))),
            children: [
              Text('Vücut ölçüleri', style: ts(30, w: 800, h: 1.15)),
              const SizedBox(height: 6),
              Text('Tartı durduğunda bile mezura değişebilir. Ayda bir ölçmek yeter.', style: ts(16, color: c.mute)),
              const SizedBox(height: 18),
              for (final m in measureNames.entries)
                if (days.where((d) => store.measures[d]![m.key] != null).toList() case final h when h.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Panel(
                      title: m.value,
                      note: h.length < 2 ? 'İlk ölçüm' : 'Baştan beri ${_cm(store.measures[h.last]![m.key]! - store.measures[h.first]![m.key]!)}',
                      child: Column(children: [
                        for (final (i, d) in h.reversed.take(4).indexed)
                          InfoRow(DateFormat('d MMMM y', 'tr').format(DateTime.parse(d)), '${n1(store.measures[d]![m.key]!)} cm', last: i == min(3, h.length - 1)),
                      ]),
                    ),
                  ),
            ],
          );
        },
      );
  static String _cm(double v) => v.abs() < .05 ? 'aynı' : '${v > 0 ? '+' : '−'}${n1(v.abs())} cm';
}

class _MeasureSheet extends StatefulWidget {
  const _MeasureSheet();
  @override
  State<_MeasureSheet> createState() => _MeasureSheetState();
}

class _MeasureSheetState extends State<_MeasureSheet> {
  static const _start = {'bel': 90.0, 'gogus': 100.0, 'kalca': 100.0, 'kol': 32.0};
  final v = <String, double>{};

  double _last(String k) {
    final d = store.measures.keys.where((d) => store.measures[d]![k] != null).toList()..sort();
    return d.isEmpty ? _start[k]! : store.measures[d.last]![k]!;
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Bugünkü ölçün', style: ts(26, w: 800)),
        const SizedBox(height: 4),
        Text('Sadece kaydırdıkların yazılır.', style: ts(15.5, color: c.mute)),
        const SizedBox(height: 16),
        for (final m in measureNames.entries) ...[
          Row(children: [
            Expanded(child: Text(m.value, style: ts(17, w: 700))),
            Text('${n1(v[m.key] ?? _last(m.key))} cm', style: ts(22, w: 800, color: v[m.key] == null ? c.mute : c.ink)),
          ]),
          Ruler(value: v[m.key] ?? _last(m.key), step: .5, major: 10, min: 15, max: 200, label: n0, onChanged: (x) => setState(() => v[m.key] = x)),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 8),
        Btn('Kaydet', onTap: v.isEmpty ? null : () {
          store.change(() => (store.measures[dayKey(store.now())] ??= {}).addAll(v));
          Navigator.pop(context);
        }),
      ]);
}
