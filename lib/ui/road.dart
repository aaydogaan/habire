import 'dart:math';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../core/calorie.dart';
import '../core/journey.dart';
import '../core/stats.dart';
import '../core/walk.dart';
import 'quantity.dart';
import 'theme.dart';

/// Başlangıçtan hedefe inen yol. Her kilo bir durak; durağa dokununca ne zaman geçildiği
/// ya da yaklaşık ne zaman geleceği okunur.
class RoadCard extends StatefulWidget {
  final bool locked;
  RoadCard({super.key, required this.locked});
  @override
  State<RoadCard> createState() => _RoadCardState();
}

class _RoadCardState extends State<RoadCard> with SingleTickerProviderStateMixin {
  late final a = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..forward();
  double? picked;

  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  static List<double> marks(double start, double goal) {
    final span = start - goal;
    if (span <= 0) return const [];
    final step = span <= 9 ? 1 : (span <= 20 ? 2 : 5);
    return [for (var w = start.ceil() - 1; w > goal; w--) if (w < start && w % step == 0) w.toDouble(), goal];
  }

  String _say(Journey j, double w) {
    final k = w == j.goal ? 'Hedefin' : '${n0(w)} kilo';
    final hit = j.reached(w);
    if (hit != null) return '$k: ${DateFormat('d MMMM', 'tr').format(hit)} günü ulaştın.';
    final f = j.forecastTo(w);
    if (f.state == ForecastState.var_) return '$k: bu hızla yaklaşık ${f.from}–${f.to} hafta.';
    final d = arrival(j.now, w, dayOf(store.now()), null, deficit: store.burn - store.target);
    return d == null ? '$k: henüz söylemek erken.' : '$k: planına göre ${monthPart(d)}.';
  }

  @override
  Widget build(BuildContext context) {
    final j = Journey(store), m = marks(j.start, j.goal);
    final next = m.where((w) => w < j.now - .04).firstOrNull;
    final sel = m.contains(picked) ? picked! : (next ?? j.goal);
    Widget cell(String v, String l) => Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          FittedBox(fit: BoxFit.scaleDown, child: Text(v, maxLines: 1, style: ts(19, w: 800, h: 1.2, color: Colors.white))),
          FittedBox(fit: BoxFit.scaleDown, child: Text(l, maxLines: 1, style: ts(14, w: 600, color: periSoft))),
        ]));
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
      decoration: BoxDecoration(color: c.dark ? const Color(0xFF101C58) : navy, borderRadius: BorderRadius.circular(32)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (widget.locked) ...[
          Row(children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
                child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                  Text(n1(j.now), style: ts(60, w: 800, h: 1.05, ls: -3.4, color: Colors.white)),
                  Text(' kg', style: ts(19, w: 700, color: periSoft)),
                ]),
              ),
            ),
            const SizedBox(width: 10),
            Semantics(
              label: 'Kilo kilitli. ${DateFormat('EEEE', 'tr').format(store.nextWeigh)} günü açılır',
              excludeSemantics: true,
              child: Container(
                padding: const EdgeInsets.fromLTRB(11, 8, 14, 8),
                decoration: ShapeDecoration(color: peri.withValues(alpha: .3), shape: const StadiumBorder()),
                child: Row(children: [
                  const Icon(CupertinoIcons.lock_fill, size: 15, color: Colors.white),
                  const SizedBox(width: 6),
                  Text(store.daysToWeigh == 1 ? 'Yarın açılır' : '${store.daysToWeigh} gün', style: ts(15, w: 700, color: Colors.white)),
                ]),
              ),
            ),
          ]),
          const SizedBox(height: 10),
        ],
        if (m.isNotEmpty) ...[
          LayoutBuilder(builder: (_, b) {
            final size = Size(b.maxWidth, 158);
            void pick(Offset o) {
              final x = [for (final w in m) _RoadPainter.at(size, j.start, j.goal, w).dx];
              var best = 0;
              for (var i = 1; i < x.length; i++) {
                if ((x[i] - o.dx).abs() < (x[best] - o.dx).abs()) best = i;
              }
              if (m[best] == sel && picked != null) return;
              HapticFeedback.selectionClick();
              setState(() => picked = m[best]);
            }
            return Semantics(
              label: 'Yol: ${n1(j.start)} kilodan ${n1(j.goal)} kiloya, yüzde ${j.percent.round()} tamam',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) => pick(d.localPosition),
                onHorizontalDragUpdate: (d) => pick(d.localPosition),
                child: AnimatedBuilder(animation: a, builder: (_, __) =>
                    CustomPaint(size: size, painter: _RoadPainter(j.start, j.goal, j.now, m, sel, Curves.easeInOutCubic.transform(a.value), c.dark))),
              ),
            );
          }),
          const SizedBox(height: 6),
          Text(_say(j, sel), style: ts(15.5, w: 650, color: Colors.white)),
          const SizedBox(height: 16),
        ],
        Container(height: 1, color: peri.withValues(alpha: .35)),
        const SizedBox(height: 14),
        Row(children: [
          cell('${n1(j.lost.abs())} kg', j.lost < -.04 ? 'fazlan' : 'verdiğin'), const SizedBox(width: 8),
          cell('${n1(j.left)} kg', 'kalan'), const SizedBox(width: 8),
          cell('%${n0(j.percent)}', 'yolun'), const SizedBox(width: 8),
          cell(store.dayNumber <= 1 ? 'Bugün' : '${store.dayNumber - 1} gün', 'başlayalı'),
        ]),
      ]),
    );
  }
}

class _RoadPainter extends CustomPainter {
  final double start, goal, now, sel, t;
  final List<double> marks;
  final bool dark;
  _RoadPainter(this.start, this.goal, this.now, this.marks, this.sel, this.t, this.dark);

  static Offset at(Size s, double start, double goal, double w) {
    final f = ((start - w) / (start - goal)).clamp(0.0, 1.0);
    // Düz bir çizgi değil: başta ve sonda yumuşayan iniş.
    final e = f * f * (3 - 2 * f) * .75 + f * .25;
    return Offset(12 + (s.width - 24) * f, 34 + (s.height - 74) * e);
  }

  @override
  void paint(Canvas canvas, Size s) {
    final here = start - (start - now.clamp(goal, start)) * t;
    Path part(double from, double to) {
      final p = Path();
      for (var i = 0; i <= 60; i++) {
        final o = at(s, start, goal, from + (to - from) * i / 60);
        i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
      }
      return p;
    }
    void label(String x, Offset o, Color col, {double size = 14}) {
      final tp = TextPainter(text: TextSpan(text: x, style: ts(size, w: 750, h: 1.1, color: col)), textDirection: TextDirection.ltr)..layout();
      tp.paint(canvas, Offset((o.dx - tp.width / 2).clamp(0, s.width - tp.width), o.dy));
    }
    canvas.drawPath(part(start, goal), Paint()..color = peri.withValues(alpha: .45)..style = PaintingStyle.stroke..strokeWidth = 5..strokeCap = StrokeCap.round);
    final done = part(start, here), tip = at(s, start, goal, here);
    canvas.drawPath(Path.from(done)..lineTo(tip.dx, s.height - 22)..lineTo(12, s.height - 22)..close(), Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
        colors: [periSoft.withValues(alpha: .34), periSoft.withValues(alpha: 0)]).createShader(Rect.fromLTRB(0, 30, s.width, s.height - 22)));
    canvas.drawPath(done, Paint()..color = periSoft..style = PaintingStyle.stroke..strokeWidth = 5..strokeCap = StrokeCap.round);
    final base = dark ? const Color(0xFF101C58) : navy;
    for (final w in marks) {
      final o = at(s, start, goal, w), past = w >= here - .001, on = w == sel;
      canvas.drawCircle(o, on ? 9 : 6, Paint()..color = base);
      canvas.drawCircle(o, on ? 7 : 4, Paint()..color = past ? periSoft : (on ? Colors.white : peri));
      label(w == w.roundToDouble() ? n0(w) : n1(w), Offset(o.dx, s.height - 16), on ? Colors.white : periSoft.withValues(alpha: .85));
    }
    label(n1(start), Offset(12, 0), periSoft);
    canvas.drawCircle(tip, 15, Paint()..color = Colors.white.withValues(alpha: .18));
    canvas.drawCircle(tip, 9, Paint()..color = Colors.white);
    canvas.drawCircle(tip, 4, Paint()..color = base);
  }

  @override
  bool shouldRepaint(_RoadPainter o) => true;
}

/// Son tartıdan bu yana her günün açığı ve bunun kabaca neye denk geldiği.
class SinceWeigh extends StatelessWidget {
  SinceWeigh({super.key});
  @override
  Widget build(BuildContext context) {
    final log = Journey(store).log, today = dayOf(store.now());
    if (log.isEmpty) return const SizedBox();
    final last = log.last.$1, next = store.canWeigh ? today : store.nextWeigh;
    var from = last.isBefore(addDays(next, -7)) ? addDays(next, -7) : last;
    if (from.isBefore(dayOf(store.startDay))) from = dayOf(store.startDay);
    final days = [for (var d = from; d.isBefore(next); d = addDays(d, 1)) d];
    double? gap(DateTime d) => switch (dayState(store, d)) {
          DayState.payinda || DayState.fire => store.burnOn(d) - store.eatenOn(d)!, _ => null,
        };
    final g = {for (final d in days) d: gap(d)};
    final known = g.values.whereType<double>().toList(), sum = known.fold(0.0, (a, b) => a + b);
    final grams = (sum / kcalPerKg * 100).round() * 10;
    final top = known.isEmpty ? 1.0 : max(300.0, known.map((x) => x.abs()).reduce(max));
    if (days.isEmpty) return const SizedBox();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Panel(
        title: 'Son tartıdan beri',
        note: known.isEmpty ? 'Günler bittikçe açığın burada birikir. Bir sonraki tartıda neyle karşılaşacağını kabaca görürsün.'
            : sum >= 0 ? 'Yazdığın ${known.length} günde ${n0(sum)} kcal açık. Kabaca $grams gram yağ eder.'
            : 'Yazdığın ${known.length} günde ${n0(-sum)} kcal fazla. Birkaç sakin gün bunu toparlar.',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SizedBox(height: 6),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final d in days)
              Expanded(
                child: Semantics(
                  label: '${DateFormat('EEEE', 'tr').format(d)}, ${g[d] == null ? (d.isBefore(today) ? 'eksik ya da boş' : 'bitmedi') : '${n0(g[d]!.abs())} kalori ${g[d]! >= 0 ? 'açık' : 'fazla'}'}',
                  excludeSemantics: true,
                  child: Column(children: [
                    if (g[d] != null) FittedBox(fit: BoxFit.scaleDown, child: Text('${g[d]! < 0 ? '+' : ''}${n0(g[d]!.abs())}', style: ts(13, w: 750, h: 1.2, color: g[d]! < 0 ? c.slipText : c.ink))),
                    const SizedBox(height: 4),
                    Container(
                      width: 30, height: g[d] == null ? 12 : max(12, 70 * g[d]!.abs() / top),
                      decoration: BoxDecoration(
                          color: g[d] == null ? (d.isBefore(today) ? c.sunk : Colors.transparent) : (g[d]! < 0 ? c.slip : peri),
                          border: g[d] == null && !d.isBefore(today) ? Border.all(color: d == today ? c.accent : c.line, width: 1.6) : null,
                          borderRadius: BorderRadius.circular(9)),
                    ),
                    const SizedBox(height: 6),
                    Text(DateFormat('E', 'tr').format(d), style: ts(13.5, w: d == today ? 800 : 600, h: 1.2, color: d == today ? c.ink : c.mute)),
                  ]),
                ),
              ),
            Expanded(
              child: Column(children: [
                Icon(CupertinoIcons.gauge, size: 24, color: c.accent),
                const SizedBox(height: 6),
                Text(store.canWeigh ? 'Bugün' : DateFormat('E', 'tr').format(next), style: ts(13.5, w: 800, h: 1.2, color: c.accent)),
              ]),
            ),
          ]),
          const SizedBox(height: 10),
          Text('Su ve tuz tartıyı bir iki kilo oynatabilir. Tartı farklı derse şaşırma.', style: ts(14.5, color: c.mute)),
          const SizedBox(height: 4),
        ]),
      ),
    );
  }
}

/// Hedefe varış tahmini ve "ya tempoyu değiştirsem" denemesi. Deneme, planı değiştirmez.
class ArrivalCard extends StatefulWidget {
  ArrivalCard({super.key});
  @override
  State<ArrivalCard> createState() => _ArrivalCardState();
}

class _ArrivalCardState extends State<ArrivalCard> {
  double? x;
  bool open = false;
  @override
  Widget build(BuildContext context) {
    final j = Journey(store), f = j.forecast, p = store.profile, today = dayOf(store.now());
    DateTime? at(double target) => arrival(j.now, j.goal, today, null, deficit: store.burn - target);
    final plan = at(store.target);
    final (big, text) = switch (f.state) {
      ForecastState.hedefte => ('Hedeftesin', 'Şimdi mesele burada kalmak.'),
      ForecastState.veriAz => (plan == null ? 'Biraz daha veri' : 'Plana göre ${monthPart(plan)}', 'Üç haftaya yayılmış dört tartıdan sonra bunu gerçek hızından hesaplarım.'),
      ForecastState.sabit => ('Şimdilik düz gidiyor', 'Son haftalarda tartı pek oynamamış. Olur, vücut bazen bekler. Yeni tartılar geldikçe buraya bakarız.'),
      ForecastState.var_ => ('${f.from}–${f.to} hafta', 'Son 8 haftadaki hızın böyle sürerse yaklaşık bu aralıkta. Kesin tarih değil, yavaşlaması da normal.'),
    };
    final d = x ?? p.deficit, target = dailyTarget(p.copy(deficit: d), store.weight, store.now(), adjustment: store.adjustment);
    final real = store.burn - target, when = at(target);
    return Panel(
      title: 'Hedefine ne zaman varırsın?',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(big, style: ts(28, w: 800, h: 1.15)),
        const SizedBox(height: 6),
        Text(text, style: ts(15.5, color: c.mute)),
        if (f.state != ForecastState.hedefte) ...[
          const SizedBox(height: 8),
          Press(
            onTap: () => setState(() => open = !open),
            child: SizedBox(height: 44, child: Row(children: [
              Expanded(child: Text('Ya tempoyu değiştirsem?', style: ts(16, w: 750, color: c.accent))),
              Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: c.accent),
            ])),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 240), curve: Curves.easeOutCubic, alignment: Alignment.topCenter,
            child: !open ? const SizedBox(width: double.infinity) : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const SizedBox(height: 4),
              Text('Günde ${n0(d)} kcal açık', textAlign: TextAlign.center, style: ts(19, w: 800)),
              Ruler(value: d, step: 50, major: 2, gap: 26, min: 200, max: 900, label: n0, onChanged: (v) => setState(() => x = v)),
              InfoRow('Yiyeceğin', '${n0(target)} kcal'),
              InfoRow('Haftada', '${n1(real * 7 / kcalPerKg / 1.15)} kg'),
              InfoRow('Varış', when == null ? 'belirsiz' : monthPart(when), last: true),
              Text(real < d - 26 ? 'Daha aza inmem: bu, vücudunun dinlenirken harcadığı kadar.' : 'Sadece deneme, planın değişmez. Değiştirmek istersen Ayarlar\'dan.', style: ts(14.5, color: c.mute)),
              const SizedBox(height: 4),
            ]),
          ),
        ],
      ]),
    );
  }
}
