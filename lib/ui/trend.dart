import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../core/calorie.dart';
import '../core/journey.dart';
import '../core/report.dart';
import 'body_photos.dart';
import 'history.dart';
import 'report_page.dart';
import 'tab_bar.dart';
import 'theme.dart';
import 'weigh_result.dart';

class TrendPage extends StatefulWidget {
  const TrendPage({super.key});
  @override
  State<TrendPage> createState() => _TrendPageState();
}

class _TrendPageState extends State<TrendPage> with SingleTickerProviderStateMixin {
  late double v = store.weight;
  late final a = AnimationController(vsync: this, duration: const Duration(milliseconds: 560));
  double from = 0, to = 0;

  @override
  void initState() {
    super.initState();
    a.addListener(() => _set(from + (to - from) * Curves.easeOutCubic.transform(a.value)));
  }

  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  void _set(double n) {
    n = n.clamp(40, 250);
    final r = (n * 10).round();
    if (r != (v * 10).round()) r % 10 == 0 ? HapticFeedback.mediumImpact() : HapticFeedback.selectionClick();
    setState(() => v = n);
  }

  void _glide(double t) {
    from = v;
    to = ((t * 10).round() / 10).clamp(40, 250);
    a.forward(from: 0);
  }

  double get shown => (v * 10).round() / 10;
  bool get saved => store.weights[dayKey(store.now())] == shown;

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return ListView(padding: EdgeInsets.only(top: pad.top + 18, bottom: navSpace(context) + 16), children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Hedefe ${n1(max(0, store.weight - store.profile.goalWeight))} kilo', style: ts(30, w: 800, h: 1.15)),
          const SizedBox(height: 6),
          Text(store.missedWeigh != null ? '${DateFormat('EEEE', 'tr').format(store.missedWeigh!)} tartılmadın. Bugün de olur.' : switch (store.daysToWeigh) {
            0 => 'Bugün tartı günün. Kahvaltıdan önce en doğrusu.',
            1 => 'Sıradaki tartı yarın.',
            final d => 'Sıradaki tartı ${DateFormat('EEEE', 'tr').format(addDays(store.now(), d))}, $d gün kaldı.',
          }, style: ts(16, w: 700, color: c.accent)),
        ]),
      ),
      const SizedBox(height: 22),
      Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic, children: [
        Text(n1(shown), style: ts(76, w: 800, h: 1, ls: -4.6)),
        const SizedBox(width: 6),
        Text('kg', style: ts(20, w: 700, color: c.mute)),
      ]),
      const SizedBox(height: 10),
      Semantics(
        slider: true,
        label: 'Bugünkü kilo',
        value: '${n1(shown)} kilogram',
        increasedValue: n1(shown + .1),
        decreasedValue: n1(shown - .1),
        onIncrease: () => _set(shown + .1),
        onDecrease: () => _set(shown - .1),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (_) => a.stop(),
          onHorizontalDragUpdate: (d) => _set(v - d.delta.dx / _DialPainter.gap / 10),
          onHorizontalDragEnd: (d) => _glide(v - ((d.primaryVelocity ?? 0) * .1 / _DialPainter.gap / 10).clamp(-1.5, 1.5)),
          child: SizedBox(
            height: 200,
            child: Stack(children: [
              Positioned.fill(child: CustomPaint(painter: _DialPainter(v, store.profile.goalWeight, c))),
              Positioned(
                top: 132, left: 0, right: 0,
                child: Center(
                  child: SizedBox(width: 200, child: Btn(saved ? 'Kaydedildi' : 'Bugünü kaydet', onTap: saved ? null : () {
                    a.stop();
                    HapticFeedback.heavyImpact();
                    store.setWeight(shown);
                    go(context, const WeighResultPage());
                  })),
                ),
              ),
            ]),
          ),
        ),
      ),
      const SizedBox(height: 26),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _Progress(),
          const SizedBox(height: 12),
          WeightHistory(),
          const SizedBox(height: 12),
          _ForecastCard(),
          const SizedBox(height: 12),
          Panel(
            child: Column(children: [
              InfoRow('Haftalık rapor', reportDays(store).isEmpty ? 'İlk haftadan sonra' : '${reportDays(store).length} rapor', strong: false, onTap: () => go(context, const ReportPage())),
              InfoRow('Gelişim fotoğrafları', store.bodyDays.isEmpty ? 'İlk kareyi çek' : '${store.bodyDays.length} gün', strong: false, onTap: () => go(context, const BodyPhotosPage())),
              InfoRow('Vücut ölçüleri', store.measures.isEmpty ? 'Ekle' : '${store.measures.length} kayıt', strong: false, onTap: () => go(context, const MeasuresPage())),
              InfoRow('Tartı kayıtları', '${store.weights.length}', strong: false, last: true, onTap: () => go(context, const WeighLogPage())),
            ]),
          ),
          const SizedBox(height: 30),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: _Weeks()),
        ]),
      ),
    ]);
  }
}

class _DialPainter extends CustomPainter {
  static const gap = 11.0;
  final double v, goal;
  final Palette pal;
  _DialPainter(this.v, this.goal, this.pal);
  @override
  void paint(Canvas canvas, Size s) {
    const r = 340.0;
    final o = Offset(s.width / 2, r + 10);
    final p = Paint()..strokeCap = StrokeCap.round;
    final mid = (v * 10).round();
    for (var i = mid - 40; i <= mid + 40; i++) {
      final t = (i - v * 10) * gap / r;
      final near = (1 - t.abs() / .72).clamp(0.0, 1.0);
      if (near == 0) continue;
      final whole = i % 10 == 0, g = i == (goal * 10).round();
      final dir = Offset(sin(t), -cos(t));
      p
        ..color = (g ? peri : (whole ? pal.ink : pal.mute)).withValues(alpha: (whole || g ? 1 : .6) * near)
        ..strokeWidth = whole || g ? 3 : 1.8;
      canvas.drawLine(o + dir * r, o + dir * (r - (whole || g ? 30 : (i % 5 == 0 ? 21 : 13))), p);
      if (whole) {
        final tp = TextPainter(text: TextSpan(text: '${i ~/ 10}', style: ts(16, w: 750, color: (g ? pal.accent : pal.ink).withValues(alpha: near))),
            textDirection: TextDirection.ltr)..layout();
        canvas.save();
        final q = o + dir * (r - 50);
        canvas.translate(q.dx, q.dy);
        canvas.rotate(t);
        tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
        canvas.restore();
      }
    }
    canvas.drawLine(Offset(s.width / 2, 2), Offset(s.width / 2, 46), Paint()
      ..color = peri
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(_DialPainter o) => o.v != v || o.goal != goal || o.pal != pal;
}

/// Ham tartı noktaları soluk, yumuşatılmış eğilim belirgin, plan kesik çizgi.
class WeightChart extends StatelessWidget {
  WeightChart({super.key});
  @override
  Widget build(BuildContext context) {
    final log = store.weightLog;
    return Semantics(
      label: 'Kilo grafiği. Son kayıt ${n1(store.weight)}, hedef ${n1(store.profile.goalWeight)}',
      child: CustomPaint(size: Size.infinite, painter: _ChartPainter(log, weightTrend(log), store.profile.startWeight,
          store.profile.goalWeight, dayOf(store.now()), store.arrivalDate, c)),
    );
  }
}

class _ChartPainter extends CustomPainter {
  final Map<DateTime, double> raw, trend;
  final double start, goal;
  final DateTime today;
  final DateTime? arrive;
  final Palette pal;
  _ChartPainter(this.raw, this.trend, this.start, this.goal, this.today, this.arrive, this.pal);
  @override
  void paint(Canvas canvas, Size s) {
    final days = trend.keys.toList()..sort();
    // Çizgi yumuşatılmış eğilimdir; ucu son tartıya bağlanır ki ekranda tek bir "şimdi" olsun.
    final pts = days.isEmpty ? [(today, start)] : [for (final d in days.take(days.length - 1)) (d, trend[d]!), (days.last, raw[days.last]!)];
    final all = [start, goal, ...pts.map((e) => e.$2), ...raw.values];
    final hi = all.reduce(max) + .4, lo = all.reduce(min) - .4;
    final d0 = pts.first.$1;
    final end = arrive != null && arrive!.isAfter(today) ? arrive! : addDays(today, 30);
    final span = max(21, daysBetween(d0, end));
    // Gerçek kayıtlar arttıkça genişliğin yarısından fazlasını alır, plan kalan yere sıkışır.
    final seen = daysBetween(d0, pts.last.$1), split = pts.length < 2 ? 0.0 : max(.55, seen / span);
    double fx(DateTime d) {
      final n = daysBetween(d0, d);
      if (split == 0) return n / span;
      return n <= seen ? split * n / max(1, seen) : split + (1 - split) * (n - seen) / max(1, span - seen);
    }
    Offset at(DateTime d, double w) => Offset(30 + (s.width - 60) * fx(d), 34 + (s.height - 76) * (hi - w) / (hi - lo));
    void label(String t, Offset o, {double align = 0, Color? color}) {
      final tp = TextPainter(text: TextSpan(text: t, style: ts(14, w: 700, color: color ?? pal.ink)), textDirection: TextDirection.ltr)..layout();
      tp.paint(canvas, Offset((o.dx - tp.width * align).clamp(24, s.width - 24 - tp.width), o.dy));
    }
    final last = at(pts.last.$1, pts.last.$2), aim = at(end, goal);
    final plan = Path()..moveTo(last.dx, last.dy)..lineTo(aim.dx, aim.dy);
    final dash = Paint()..color = peri..style = PaintingStyle.stroke..strokeWidth = 2.4..strokeCap = StrokeCap.round;
    for (final m in plan.computeMetrics()) {
      for (var x = 0.0; x < m.length; x += 10) {
        canvas.drawPath(m.extractPath(x, x + 3), dash);
      }
    }
    for (final e in raw.entries) {
      canvas.drawCircle(at(e.key, e.value), 3, Paint()..color = pal.mute.withValues(alpha: .45));
    }
    if (pts.length > 1) {
      final line = Path()..moveTo(at(pts[0].$1, pts[0].$2).dx, at(pts[0].$1, pts[0].$2).dy);
      for (var i = 1; i < pts.length; i++) {
        final a = at(pts[i - 1].$1, pts[i - 1].$2), b = at(pts[i].$1, pts[i].$2);
        final a0 = i > 1 ? at(pts[i - 2].$1, pts[i - 2].$2) : a, b1 = i + 1 < pts.length ? at(pts[i + 1].$1, pts[i + 1].$2) : b;
        final p = a + (b - a0) / 6, q = b - (b1 - a) / 6;
        line.cubicTo(p.dx, p.dy, q.dx, q.dy, b.dx, b.dy);
      }
      final area = Path.from(line)..lineTo(last.dx, s.height - 26)..lineTo(at(pts.first.$1, 0).dx, s.height - 26)..close();
      canvas.drawPath(area, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
          colors: [peri.withValues(alpha: .3), peri.withValues(alpha: 0)]).createShader(Rect.fromLTRB(0, 34, s.width, s.height - 26)));
      canvas.drawPath(line, Paint()..color = pal.ink..style = PaintingStyle.stroke..strokeWidth = 4
        ..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round);
    }
    canvas.drawCircle(last, 9, Paint()..color = pal.ink);
    canvas.drawCircle(last, 4, Paint()..color = pal.bg);
    canvas.drawCircle(aim, 6, Paint()..color = peri);
    label(n1(pts.last.$2), last - const Offset(6, 34));
    label(n1(goal), aim - const Offset(0, 32), align: .5, color: pal.accent);
    final f = DateFormat('d MMM', 'tr');
    label(f.format(pts.last.$1), Offset(last.dx - 6, s.height - 20), color: pal.mute);
    label(f.format(end), Offset(aim.dx, s.height - 20), align: .7, color: pal.mute);
  }

  @override
  bool shouldRepaint(_ChartPainter o) => true;
}

/// Son 7 günün kalorisi ve düz bir cümleyle haftanın özeti.
class _Weeks extends StatelessWidget {
  _Weeks();
  @override
  Widget build(BuildContext context) {
    final now = store.now();
    final days = [for (var i = 6; i >= 0; i--) addDays(now, -i)];
    final logged = days.map(store.eatenOn).whereType<double>().toList();
    final cap = [store.target * 1.06, ...logged].reduce(max);
    final fav = <String, int>{};
    for (final d in days) {
      for (final e in store.on(d)) {
        fav[e.food.name] = (fav[e.food.name] ?? 0) + 1;
      }
    }
    final top = (fav.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).firstOrNull;
    final avg = logged.isEmpty ? 0.0 : logged.reduce((a, b) => a + b) / logged.length;
    final note = logged.isEmpty ? 'Birkaç gün yazınca burada ortalaman görünür.'
        : 'Yazdığın ${logged.length} günde ortalama ${n0(avg)} kcal.'
            '${top != null && top.value > 2 ? ' En sık yediğin: ${top.key}, ${top.value} kez.' : ''}';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Son 7 gün', style: ts(22, w: 800)),
      const SizedBox(height: 4),
      Text(note, style: ts(16, color: c.mute)),
      const SizedBox(height: 20),
      SizedBox(
        height: 168,
        child: Stack(children: [
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final d in days)
              Expanded(
                child: Semantics(
                  label: '${DateFormat('EEEE', 'tr').format(d)}, ${store.eatenOn(d) == null ? 'kayıt yok' : '${n0(store.eatenOn(d)!)} kalori'}',
                  excludeSemantics: true,
                  child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                    Container(
                      width: 42,
                      alignment: Alignment.bottomCenter,
                      padding: const EdgeInsets.only(bottom: 9),
                      height: max(6, 118 * (store.eatenOn(d) ?? 0) / cap),
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(14),
                          color: store.eatenOn(d) == null ? c.line : (dayKey(d) == dayKey(now) ? c.solid 
                              : peri)),
                      child: store.eatenOn(d) == null || 118 * store.eatenOn(d)! / cap < 34 ? null
                          : FittedBox(child: Text(n0(store.eatenOn(d)!), style: ts(12.5, w: 750, h: 1.1,
                              color: dayKey(d) == dayKey(now) ? c.onSolid : navy))),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(height: 20, child: Text(DateFormat('E', 'tr').format(d), style: ts(13, w: dayKey(d) == dayKey(now) ? 800 : 600,
                        color: dayKey(d) == dayKey(now) ? c.ink : c.mute))),
                  ]),
                ),
              ),
          ]),
          Positioned(left: 0, right: 0, bottom: 26 + 118 * store.target / cap,
              child: IgnorePointer(child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text('Hedef ${n0(store.target)}', style: ts(13, w: 700, color: c.accent)),
                Container(height: 2, color: c.ink.withValues(alpha: .55)),
              ]))),
        ]),
      ),
    ]);
  }
}

class _Progress extends StatelessWidget {
  _Progress();
  @override
  Widget build(BuildContext context) {
    final j = Journey(store);
    return Panel(
      title: 'İlerlemen',
      child: Column(children: [
        InfoRow('Başlangıç kilon', '${n1(j.start)} kg'),
        InfoRow('Güncel kilon', '${n1(j.now)} kg'),
        InfoRow('Hedef kilon', '${n1(j.goal)} kg'),
        InfoRow(j.lost < 0 ? 'Başlangıçtan fazla' : 'Verdiğin', '${n1(j.lost.abs())} kg'),
        InfoRow('Hedefine kalan', '${n1(j.left)} kg'),
        InfoRow('Hedef ilerlemesi', '%${n1(j.percent)}'),
        InfoRow('Başlayalı', store.dayNumber <= 1 ? 'Bugün' : '${store.dayNumber - 1} gün'),
        InfoRow('Sonraki tartı', switch (store.daysToWeigh) { 0 => 'Bugün', 1 => 'Yarın', final d => '$d gün sonra' }, last: true),
      ]),
    );
  }
}

class _ForecastCard extends StatelessWidget {
  _ForecastCard();
  @override
  Widget build(BuildContext context) {
    final f = Journey(store).forecast;
    final (big, text) = switch (f.state) {
      ForecastState.hedefte => ('Hedeftesin', 'Şimdi mesele burada kalmak.'),
      ForecastState.veriAz => ('Biraz daha veri', 'En az üç haftaya yayılmış dört tartı olunca burada bir aralık söyleyebilirim.'),
      ForecastState.sabit => ('Şimdilik düz gidiyor', 'Son haftalarda tartı pek oynamamış. Olur, vücut bazen bekler. Yeni tartılar geldikçe buraya bakarız.'),
      ForecastState.var_ => ('${f.from}–${f.to} hafta', 'Son 8 haftadaki ortalama değişimin böyle devam ederse yaklaşık bu aralıkta hedefine varırsın. Kesin tarih değil, yavaşlaması da normal.'),
    };
    return Panel(
      title: 'Hedefine ne zaman varırsın?',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(big, style: ts(30, w: 800, h: 1.15)),
        const SizedBox(height: 6),
        Text(text, style: ts(15.5, color: c.mute)),
        const SizedBox(height: 6),
      ]),
    );
  }
}
