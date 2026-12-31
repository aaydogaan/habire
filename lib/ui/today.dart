import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../core/calorie.dart';
import '../core/insight.dart';
import '../core/habits.dart';
import '../core/report.dart';
import '../core/steps.dart';
import '../core/store.dart';
import '../core/walk.dart';
import 'balance.dart';
import 'composer.dart';
import 'liquid_h.dart';
import 'me.dart';
import 'meal_sheet.dart';
import 'photos.dart';
import 'report_page.dart';
import 'routine.dart';
import 'steps_page.dart';
import 'tab_bar.dart';
import 'theme.dart';

class TodayPage extends StatefulWidget {
  final ValueNotifier<DateTime> day;
  final VoidCallback onWeigh;
  const TodayPage({super.key, required this.day, required this.onWeigh});
  @override
  State<TodayPage> createState() => _TodayPageState();
}

class _TodayPageState extends State<TodayPage> {
  DateTime get day => widget.day.value;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: widget.day,
        builder: (context, _, __) => LayoutBuilder(builder: (context, box) {
          final pad = MediaQuery.paddingOf(context);
          final text = MediaQuery.textScalerOf(context).scale(1);
          final fixed = pad.top + pad.bottom + 10 + 44 + 14 + 98 * text + 60 * text + 66 * text + 96 + navSpace(context) - pad.bottom;
          final height = (box.maxHeight - fixed).clamp(262.0, 440.0);
          return Stack(children: [
            Positioned(top: 0, left: 0, right: 0, height: 300, child: _Sky(hour: store.now().hour)),
            SingleChildScrollView(
              physics: fixed + height <= box.maxHeight ? const NeverScrollableScrollPhysics() : null,
              child: Padding(
                padding: EdgeInsets.only(top: pad.top + 10, bottom: navSpace(context)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  SizedBox(height: 44, child: _header()),
                  const SizedBox(height: 14),
                  SizedBox(height: 98 * text, child: _numbers()),
                  SizedBox(height: height, child: MealRibbon(day: day)),
                  SizedBox(height: 60 * text, child: _Advice(day: day, onWeigh: widget.onWeigh)),
                  SizedBox(height: 66 * text, child: Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 6), child: _DayRow(day: day))),
                  SizedBox(height: 96, child: DayDial(day: day, onChanged: (d) => widget.day.value = d)),
                ]),
              ),
            ),
          ]);
        }),
      );

  bool get _today => dayKey(day) == dayKey(store.now());
  String get _weigh => store.missedWeigh != null ? 'Tartı bekliyor' : switch (store.daysToWeigh) { 0 => 'Bugün tartı günü', 1 => 'Yarın tartı', final d => 'Tartıya $d gün' };
  Color get _soft => c.dark ? c.mute : const Color(0xFF3A4173);

  Widget _header() => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Row(children: [
          Expanded(
            child: Text(DateFormat('EEEE, d MMMM', 'tr').format(day), maxLines: 1, overflow: TextOverflow.ellipsis,
                style: ts(16, w: 700, color: _soft)),
          ),
          _today
              ? _chip(_weigh, store.daysToWeigh == 0 || store.missedWeigh != null, widget.onWeigh)
              : _chip('Bugüne dön', true, () => widget.day.value = store.now()),
        ]),
      );

  Widget _chip(String t, bool strong, VoidCallback f) => Press(
        onTap: f,
        child: SizedBox(
          height: 44,
          child: Center(
            widthFactor: 1,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: ShapeDecoration(color: strong ? c.solid : c.card.withValues(alpha: c.dark ? .9 : .62), shape: const StadiumBorder()),
              child: Text(t, style: ts(14, w: 700, color: strong ? c.onSolid : c.ink)),
            ),
          ),
        ),
      );

  Widget _numbers() {
    final left = store.leftOn(day), eaten = store.eatenOn(day), p = store.proteinOn(day);
    final big = _today ? left.abs() : (eaten ?? 0);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 4, 24, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Expanded(
            flex: 7,
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: big),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (_, v, __) => FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
                  child: Text(n0(v), style: ts(60, w: 800, h: 1, ls: -3.6))),
            ),
          ),
          Expanded(
            flex: 5,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text.rich(TextSpan(children: [
                TextSpan(text: n0(p), style: ts(28, w: 800, h: 1)),
                TextSpan(text: ' / ${n0(store.proteinGoal)} g', style: ts(15.5, w: 700, color: _soft)),
              ])),
            ),
          ),
        ]),
        const SizedBox(height: 1),
        Row(children: [
          Expanded(child: Text(_today ? (left < 0 ? 'kcal fazla' : 'kcal kaldı, haftada ${n0(max(0, store.weekLeft))}') : '${dayName(day)} ${eaten == null ? 'kayıt yok' : 'yediğin kcal'}',
              style: ts(15.5, w: 650, color: _soft))),
          Text('protein', style: ts(15.5, w: 650, color: _soft)),
        ]),
      ]),
    );
  }
}

/// Günün ışığı: şafaktan geceye dört marka renginin arasında kesintisiz geçer.
class _Sky extends StatelessWidget {
  final int hour;
  const _Sky({required this.hour});
  static const _light = {0: Color(0xFFAEB7F8), 5: Color(0xFFC9CFFE), 8: Color(0xFFE4E8FF), 13: Color(0xFFD3DAFF), 17: Color(0xFFC3CAFD), 20: Color(0xFFB4BCFA), 24: Color(0xFFAEB7F8)};
  @override
  Widget build(BuildContext context) {
    final a = _light.keys.lastWhere((k) => k <= hour), b = _light.keys.firstWhere((k) => k > hour);
    final light = Color.lerp(_light[a], _light[b], (hour - a) / (b - a))!;
    final top = c.dark ? Color.lerp(const Color(0xFF0B1650), const Color(0xFF1D2C80), 1 - ((hour - 13).abs() / 13).clamp(0.0, 1.0))! : light;
    return DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(
        begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [top, c.bg])));
  }
}

class _Advice extends StatelessWidget {
  final DateTime day;
  final VoidCallback onWeigh;
  const _Advice({required this.day, required this.onWeigh});
  @override
  Widget build(BuildContext context) {
    final now = store.now(), today = dayKey(day) == dayKey(now), name = store.profile.name;
    final alert = today ? cloud.attention : null, tip = insight(store, day);
    final weigh = today && alert == null && store.daysToWeigh == 0;
    final report = today && alert == null && !weigh && reportDays(store).firstOrNull?.isAtSameMomentAs(dayOf(now)) == true;
    // Biten günün ya da akşamın hesabı: yürüyüş dahil gerçek açık.
    final b = alert == null && !weigh && !report && (!today || now.hour >= 20) ? store.balanceOn(day) : null;
    final sum = b != null && b.eaten >= bmr(store.profile, store.weight, now) * .55 ? b : null;
    final i = alert != null ? (title: alert.title, body: alert.body, meal: null)
        : weigh ? (title: '${now.hour < 12 ? 'Günaydın' : 'Merhaba'}${name.isEmpty ? '' : ' $name'}', body: 'Bugün tartı günün. Bakalım bu hafta neler değişmiş.', meal: null)
        : report ? (title: 'Haftanın raporu hazır', body: 'Dokun, geçen haftana birlikte bakalım.', meal: null)
        : sum != null ? (title: '${today ? 'Bugün' : 'O gün'} ${n0(sum.gap.abs())} kcal ${sum.gap >= 0 ? 'açık' : 'fazla'}',
            body: sum.measured ? 'Yürüyüşün içinde. Dokun, hesabı gör.' : 'Dokun, hesabı gör.', meal: null)
        : tip;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 6, 24, 0),
      child: Row(children: [
        Expanded(
          child: Press(
            onTap: () => alert != null ? openCloud(context) : weigh ? onWeigh() : report ? go(context, const ReportPage()) : sum != null ? openBalance(context, day) : openComposer(context, day: day, meal: i.meal),
            label: '${i.title}. ${i.body}',
            child: ExcludeSemantics(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                layoutBuilder: (cur, prev) => Stack(alignment: Alignment.centerLeft, children: [...prev, if (cur != null) cur]),
                child: Column(key: ValueKey(i.title + i.body), crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(i.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(19, w: 800, h: 1.25)),
                  Text(i.body, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14.5, w: 550, h: 1.3, color: c.mute)),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Adımlar ve günlük düzen, ana ekranda tek dokunuşta.
class _DayRow extends StatelessWidget {
  final DateTime day;
  const _DayRow({required this.day});
  @override
  Widget build(BuildContext context) {
    final w = store.walkOn(day), today = dayKey(day) == dayKey(store.now());
    final (a, b) = w != null ? ('${n0(w.steps)} adım', '${n0(w.kcal)} kcal yaktın')
        : !stepsSupported ? ('Adımların', 'iPhone\'da görünür')
        : store.stepsBy.isEmpty ? ('Adımlarını bağla', 'Sağlık\'tan okurum') : ('Adım yok', today ? 'Yürüdükçe dolar' : 'Bu gün boş');
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        flex: 8,
        child: Press(
          onTap: () => go(context, StepsPage(day: day)),
          label: 'Adımlar. $a, $b',
          child: ExcludeSemantics(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(22)),
              child: Row(children: [
                RingMark((w?.steps ?? 0) / stepGoal, child: Icon(Icons.directions_walk_rounded, size: 21, color: c.ink)),
                const SizedBox(width: 10),
                Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(a, style: ts(16.5, w: 800, h: 1.2)),
                  Text(b, style: ts(14, w: 600, h: 1.25, color: c.mute)),
                ]))),
                Icon(Icons.chevron_right_rounded, size: 20, color: c.mute),
              ]),
            ),
          ),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(flex: 5, child: RoutineRing(day: day)),
    ]);
  }
}

class MealRibbon extends StatelessWidget {
  final DateTime day;
  const MealRibbon({super.key, required this.day});
  static const order = [Meal.kahvalti, Meal.ogle, null, Meal.aksam, Meal.ara];

  void _open(BuildContext context, int i) {
    final m = order[i];
    if (m == null) return;
    store.meal(day, m).isEmpty ? openComposer(context, meal: m, day: day) : sheet(context, MealSheet(day: day, meal: m));
  }

  @override
  Widget build(BuildContext context) => Ribbon(
        count: 5,
        initial: 2,
        onTap: (i) => _open(context, i),
        label: (i) => switch (order[i]) {
          null => '${dayName(day)}, ${n0(store.leftOn(day).abs())} kalori ${store.leftOn(day) < 0 ? 'fazla' : 'kaldı'}',
          final m => '${m.label}, ${n0(store.meal(day, m).fold<double>(0, (s, e) => s + e.kcal))} kalori',
        },
        builder: (i, p) => switch (order[i]) {
          null => _DayCard(day: day, shift: p),
          final m => _MealCard(day: day, meal: m, focus: 1 - p.abs().clamp(0, 1)),
        },
      );
}

/// Ortadaki kart dışbükey, komşuları ona yer açar. [auto] verilirse kendi kendine gezinir.
class Ribbon extends StatefulWidget {
  final int count, initial;
  final Duration? auto;
  final void Function(int i)? onTap;
  final String Function(int i) label;
  final Widget Function(int i, double shift) builder;
  const Ribbon({super.key, required this.count, required this.initial, required this.label, required this.builder, this.onTap, this.auto});
  @override
  State<Ribbon> createState() => _RibbonState();
}

class _RibbonState extends State<Ribbon> with SingleTickerProviderStateMixin {
  late final a = AnimationController.unbounded(vsync: this, value: widget.initial.toDouble());
  Timer? timer;
  int dir = 1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    for (final m in mealArt) {
      precacheImage(AssetImage(m), context); // kart kayarken boş görünmesin
    }
    timer?.cancel();
    if (widget.auto != null && !MediaQuery.disableAnimationsOf(context)) {
      timer = Timer.periodic(widget.auto!, (_) {
        final i = a.value.round();
        if (i + dir >= widget.count || i + dir < 0) dir = -dir;
        _go(i + dir, soft: true);
      });
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    a.dispose();
    super.dispose();
  }

  void _go(int i, {double v = 0, bool soft = false}) => a.animateWith(SpringSimulation(
      SpringDescription(mass: 1, stiffness: soft ? 46 : 210, damping: soft ? 13.5 : 25), a.value, i.toDouble(), v));

  void _tap(int i) {
    if ((a.value - i).abs() <= .5) return widget.onTap?.call(i);
    HapticFeedback.selectionClick();
    _go(i);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, b) {
        final w = b.maxWidth * .675, h = b.maxHeight, last = widget.count - 1;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (_) {
            timer?.cancel();
            a.stop();
          },
          onHorizontalDragUpdate: (d) => a.value = (a.value - d.delta.dx / w).clamp(-.25, last + .25),
          onHorizontalDragEnd: (d) {
            final v = -(d.primaryVelocity ?? 0) / w;
            final t = (a.value + v * .16).round().clamp(a.value.floor(), a.value.ceil()).clamp(0, last);
            HapticFeedback.selectionClick();
            _go(t, v: v.clamp(-6, 6));
          },
          child: AnimatedBuilder(
            animation: a,
            builder: (context, _) => Stack(clipBehavior: Clip.none, children: [
              for (var i = 0; i < widget.count; i++)
                if ((i - a.value).abs() < 1.6) _card(i, b.maxWidth, w, h),
            ]),
          ),
        );
      });

  Widget _card(int i, double full, double w, double h) {
    const gap = 9.0, belly = 27.0;
    final p = i - a.value;
    // Komşu kartlar aynı sınır eğrisini paylaşır; eğri ekran ortasından uzaklaştıkça bombeleşir.
    double bend(double edge) => (edge * 2).clamp(-1.0, 1.0) * belly;
    final l = full / 2 + (p - .5) * w + gap / 2, r = full / 2 + (p + .5) * w - gap / 2;
    final bl = bend(p - .5), br = bend(p + .5);
    final x0 = min(l, l + bl) - belly / 2, x1 = max(r, r + br) + belly / 2;
    final inset = (p.abs() * 10).clamp(0.0, 14.0);
    return Positioned(
      left: x0, width: x1 - x0, top: 0, height: h,
      child: Press(
        onTap: () => _tap(i),
        label: widget.label(i),
        child: ClipPath(clipper: _Barrel(l - x0, r - x0, bl, br, inset), child: widget.builder(i, p)),
      ),
    );
  }
}

class _Barrel extends CustomClipper<Path> {
  final double l, r, bl, br, inset;
  const _Barrel(this.l, this.r, this.bl, this.br, this.inset);
  @override
  Path getClip(Size s) {
    final t = inset, b = s.height - inset, m = s.height / 2;
    const k = 34.0; // köşe yumuşaklığı
    // Kenar: uçlarda içeride, ortada dışarıda duran ikinci derece eğri.
    double side(double x, double bow, double y) {
      final u = ((y - m) / (s.height / 2)).clamp(-1.0, 1.0);
      return x + bow * (.5 - u * u);
    }
    final p = Path();
    void edge(double x, double bow, bool down) {
      const n = 14;
      for (var i = 0; i <= n; i++) {
        final f = i / n, y = down ? t + k + (b - t - 2 * k) * f : b - k - (b - t - 2 * k) * f;
        p.lineTo(side(x, bow, y), y);
      }
    }
    p.moveTo(side(l, bl, t) + k, t);
    p.lineTo(side(r, br, t) - k, t);
    p.quadraticBezierTo(side(r, br, t) - 2, t, side(r, br, t + k), t + k);
    edge(r, br, true);
    p.quadraticBezierTo(side(r, br, b) - 2, b, side(r, br, b) - k, b);
    p.lineTo(side(l, bl, b) + k, b);
    p.quadraticBezierTo(side(l, bl, b) + 2, b, side(l, bl, b - k), b - k);
    edge(l, bl, false);
    p.quadraticBezierTo(side(l, bl, t) + 2, t, side(l, bl, t) + k, t);
    return p..close();
  }

  @override
  bool shouldReclip(_Barrel o) => o.l != l || o.r != r || o.bl != bl || o.br != br || o.inset != inset;
}

class _DayCard extends StatelessWidget {
  final DateTime day;
  final double shift;
  const _DayCard({required this.day, required this.shift});
  @override
  Widget build(BuildContext context) {
    final cap = store.allowance(day);
    final level = cap <= 0 ? 0.0 : (store.leftOn(day) / cap).clamp(0.0, 1.0);
    return Container(
      color: c.dark ? const Color(0xFF101C58) : navy,
      child: LayoutBuilder(
        builder: (_, b) => Align(
          alignment: Alignment.center,
          child: LiquidH(size: min(b.maxHeight * .86, b.maxWidth * .8), level: level, tilt: Offset(shift.clamp(-1, 1), 0)),
        ),
      ),
    );
  }
}

class _MealCard extends StatelessWidget {
  final DateTime day;
  final Meal meal;
  final double focus;
  const _MealCard({required this.day, required this.meal, required this.focus});

  @override
  Widget build(BuildContext context) {
    final l = store.meal(day, meal);
    final sum = l.fold<double>(0, (a, e) => a + e.kcal);
    final mine = store.photos.contains(Store.photoKey(day, meal));
    final art = artFor(meal);
    final onPhoto = mine || art != null;
    // Hazır görselin üst üçte biri boş lacivert: liste oraya yazılır, yemek altta açıkta kalır.
    final onArt = art != null && !mine;
    final rows = min(l.length, onArt ? 3 : 4);
    final base = c.dark
        ? switch (meal) { Meal.kahvalti => const Color(0xFF1B2766), Meal.ogle => const Color(0xFF26337C), Meal.aksam => const Color(0xFF323F94), Meal.ara => const Color(0xFF202C6E) }
        : switch (meal) { Meal.kahvalti => const Color(0xFFD3D9FF), Meal.ogle => periSoft, Meal.aksam => const Color(0xFFA3ABF3), Meal.ara => const Color(0xFFC3C9FC) };
    final fg = onPhoto || c.dark ? Colors.white : navy;
    return Stack(fit: StackFit.expand, children: [
      ColoredBox(color: base),
      // Görsel yokken logodaki H'nin kesiti kartın dokusu olur.
      if (!onPhoto)
        Positioned(right: -76, top: -30, child: Transform.rotate(angle: meal.index * .5 - .4,
            child: LogoShape.h(height: 300, color: Colors.white.withValues(alpha: c.dark ? .06 : .2)))),
      if (onArt) _Art(art, textBottom: 24 + MediaQuery.textScalerOf(context).scale(l.isEmpty ? 52 : 86 + rows * 26 + (l.length > rows ? 25 : 0))),
      if (mine) MealPhoto(day: day, meal: meal),
      if (mine)
        const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
            colors: [Color(0xB3030C35), Color(0x33030C35), Color(0xCC030C35)], stops: [0, .42, 1]))),
      Opacity(
        opacity: Curves.easeIn.transform(focus.clamp(0, 1)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(48, 24, 48, 26),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(l.isEmpty ? '${meal.label} boş' : meal.label, style: ts(l.isEmpty ? 23 : 17, w: 780, color: fg)),
                  if (l.isEmpty) Text('Dokun, yaz.', style: ts(15.5, w: 600, color: fg)),
                  if (l.isNotEmpty) FittedBox(child: Text(n0(sum), style: ts(46, w: 800, h: 1.1, ls: -2.4, color: fg))),
                ]),
              ),
              Press(
                label: '${meal.label} öğününe ekle',
                onTap: focus < .5 ? null : () => openComposer(context, meal: meal, day: day),
                child: Container(width: 44, height: 44, decoration: BoxDecoration(color: fg.withValues(alpha: .14), shape: BoxShape.circle),
                    child: Icon(Icons.add_rounded, color: fg, size: 24)),
              ),
            ]),
            onArt ? const SizedBox(height: 4) : const Spacer(),
            for (final e in l.take(rows))
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Row(children: [
                  Expanded(child: Text(e.food.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15.5, w: 620, h: 1.35, color: fg))),
                  const SizedBox(width: 8),
                  Text(n0(e.kcal), style: ts(15.5, w: 780, h: 1.35, color: fg)),
                ]),
              ),
            if (l.length > rows) Padding(padding: const EdgeInsets.only(top: 5), child: Text('${l.length - rows} yemek daha', style: ts(15, w: 620, color: fg))),
          ]),
        ),
      ),
    ]);
  }
}

class _Art extends StatelessWidget {
  final String asset;
  final double textBottom;
  const _Art(this.asset, {required this.textBottom});
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, b) {
        // Görsel 3:4; içindeki yemek yüksekliğin yaklaşık %34'ünde başlar.
        final w = max(b.maxWidth, b.maxHeight * .75), h = w * 4 / 3;
        final top = max(b.maxHeight - h, textBottom - h * .335 + 6).clamp(-h, b.maxHeight * .3);
        Widget image = Image.asset(asset, fit: BoxFit.cover, gaplessPlayback: true, excludeFromSemantics: true);
        // Koyu temada kart zeminden ayrılsın diye lacivert biraz açılır.
        if (c.dark) image = ColorFiltered(colorFilter: const ColorFilter.mode(Color(0xFF0E1734), BlendMode.plus), child: image);
        return Stack(clipBehavior: Clip.hardEdge, children: [
          Positioned.fill(child: ColoredBox(color: c.dark ? const Color(0xFF0E1A58) : const Color(0xFF000324))),
          AnimatedPositioned(
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
            left: (b.maxWidth - w) / 2, top: top.toDouble(), width: w, height: h,
            child: image,
          ),
        ]);
      });
}

/// Yay üzerinde dönen günler. Kaydırınca ya da dokununca o güne gidilir.
class DayDial extends StatefulWidget {
  final DateTime day;
  final ValueChanged<DateTime> onChanged;
  const DayDial({super.key, required this.day, required this.onChanged});
  @override
  State<DayDial> createState() => _DayDialState();
}

class _DayDialState extends State<DayDial> with SingleTickerProviderStateMixin {
  static const angle = .2, radius = 372.0;
  /// Şerit başladığın günde biter; öncesine gidilmez.
  int get past => max(0, daysBetween(store.startDay, store.now()));
  late final a = AnimationController.unbounded(vsync: this, value: _index(widget.day));
  double _index(DateTime d) => -daysBetween(d, store.now()).clamp(0, past).toDouble();
  int shown = 0;

  @override
  void initState() {
    super.initState();
    shown = a.value.round();
    a.addListener(() {
      final r = a.value.round();
      if (r != shown) {
        shown = r;
        HapticFeedback.selectionClick();
      }
    });
  }

  @override
  void didUpdateWidget(DayDial o) {
    super.didUpdateWidget(o);
    if (!a.isAnimating && (a.value - _index(widget.day)).abs() > .01) _go(_index(widget.day).round());
  }

  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  void _go(int i, [double v = 0]) {
    i = i.clamp(-past, 0);
    a.animateWith(SpringSimulation(const SpringDescription(mass: 1, stiffness: 170, damping: 24), a.value, i.toDouble(), v));
    final d = addDays(dayOf(store.now()), i);
    if (dayKey(d) != dayKey(widget.day)) widget.onChanged(i == 0 ? store.now() : d);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (_) => a.stop(),
        onHorizontalDragUpdate: (d) => a.value = (a.value - d.delta.dx / (radius * angle)).clamp(-past - .3, .35),
        onHorizontalDragEnd: (d) {
          final v = -(d.primaryVelocity ?? 0) / (radius * angle);
          _go((a.value + v * .18).round(), v.clamp(-12, 12));
        },
        child: LayoutBuilder(
          builder: (_, b) => AnimatedBuilder(
            animation: a,
            builder: (_, __) => Stack(clipBehavior: Clip.none, children: [
              for (var i = a.value.round() - 3; i <= a.value.round() + 3; i++)
                if (i >= -past && i <= 3) _tile(i, b.maxWidth / 2),
            ]),
          ),
        ),
      );

  Widget _tile(int i, double mid) {
    final t = (i - a.value) * angle;
    final d = addDays(dayOf(store.now()), i);
    final on = (i - a.value).abs() < .5, future = i > 0;
    final eaten = future ? null : store.eatenOn(d);
    final x = mid + sin(t) * radius, y = 46 + radius - cos(t) * radius;
    return Positioned(
      left: x - 31, top: y - 39, width: 62, height: 78,
      child: Transform.rotate(
        angle: t,
        child: Press(
          onTap: future ? null : () => _go(i),
          selected: on,
          label: '${DateFormat('d MMMM EEEE', 'tr').format(d)}${eaten == null ? '' : ', ${n0(eaten)} kalori'}',
          child: ExcludeSemantics(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              decoration: BoxDecoration(
                  color: on ? c.solid : (future ? Colors.transparent : c.card),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: on ? c.solid : c.line, width: 1.2)),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text('${d.day}', style: ts(20, w: on ? 800 : 650, h: 1.15, color: on ? c.onSolid : (future ? c.mute.withValues(alpha: .6) : c.ink))),
                Text(DateFormat('E', 'tr').format(d), style: ts(13.5, w: 600, color: on ? c.onSolid : c.mute.withValues(alpha: future ? .6 : 1))),
                const SizedBox(height: 5),
                // Kısa çizgi: o günün payının ne kadarı yendi.
                Opacity(
                  opacity: eaten == null ? 0 : 1,
                  child: Container(
                    width: 28, height: 4, alignment: Alignment.centerLeft,
                    decoration: ShapeDecoration(color: on ? c.onSolid.withValues(alpha: .28) : c.line, shape: const StadiumBorder()),
                    child: FractionallySizedBox(widthFactor: eaten == null ? 0 : (eaten / store.allowance(d)).clamp(.12, 1),
                        child: DecoratedBox(decoration: ShapeDecoration(color: on ? c.onSolid : peri, shape: const StadiumBorder()), child: const SizedBox.expand())),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
