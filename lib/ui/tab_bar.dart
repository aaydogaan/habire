import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'logo_paths.dart';
import 'theme.dart';

/// Alttaki menünün kapladığı yer: sayfalar içeriklerini bunun üstünde bitirir.
double navSpace(BuildContext context) => LiquidBar.height + _gap(context) + 12;
double _gap(BuildContext context) {
  final b = MediaQuery.paddingOf(context).bottom;
  return b == 0 ? 12 : max(b - 12, 20); // ana ekran çizgisinin üstünde kal
}

enum NavIcon { bugun, gidisat, sor, profil }

/// Yüzen kapsül: iki sekme, ortada artı, iki sekme. Seçim, H'nin sıvısı gibi uzayarak kayar.
class LiquidBar extends StatefulWidget {
  static const height = 66.0;
  final int index;
  final ValueChanged<int> onTab;
  final VoidCallback onAdd;
  const LiquidBar({super.key, required this.index, required this.onTab, required this.onAdd});
  @override
  State<LiquidBar> createState() => _LiquidBarState();
}

class _LiquidBarState extends State<LiquidBar> with SingleTickerProviderStateMixin {
  static const names = ['Bugün', 'Gidişat', 'Yesem mi?', 'Profil'];
  late final a = AnimationController(vsync: this, duration: const Duration(milliseconds: 340), value: 1);
  late int from = widget.index;

  @override
  void didUpdateWidget(LiquidBar o) {
    super.didUpdateWidget(o);
    if (o.index != widget.index) {
      from = o.index;
      MediaQuery.disableAnimationsOf(context) ? a.value = 1 : a.forward(from: 0);
    }
  }

  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  static double _slot(int i) => i < 2 ? i.toDouble() : i + 1;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, _gap(context)),
        child: AnimatedBuilder(
          animation: a,
          builder: (context, _) => CustomPaint(
            painter: _BarPainter(_slot(from), _slot(widget.index), a.value, c),
            child: SizedBox(
              height: LiquidBar.height,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: Row(children: [
                  for (var s = 0; s < 5; s++)
                    Expanded(child: s == 2 ? Center(child: _PlusButton(onTap: widget.onAdd)) : _tab(s < 2 ? s : s - 1)),
                ]),
              ),
            ),
          ),
        ),
      );

  Widget _tab(int i) {
    final on = i == widget.index, was = i == from;
    // Dolgu alttan yükselir, sıvı gibi.
    final fill = on ? Curves.easeOut.transform(a.value) : (was && a.value < 1 ? 1 - Curves.easeOut.transform(a.value) : 0.0);
    final color = Color.lerp(c.mute, c.dark ? periSoft : navy, fill)!;
    return Press(
      selected: on,
      label: names[i],
      onTap: () {
        if (!on) HapticFeedback.selectionClick();
        widget.onTab(i);
      },
      child: ExcludeSemantics(
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          CustomPaint(size: const Size.square(25), painter: _IconPainter(NavIcon.values[i], fill, color, c.dark ? const Color(0xFF263374) : const Color(0xFFE9EBFD))),
          const SizedBox(height: 3),
          MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.15,
            child: FittedBox(child: Text(names[i], maxLines: 1, style: ts(11, w: on ? 800 : 650, h: 1.25, color: color, ls: -.25))),
          ),
        ]),
      ),
    );
  }
}

class _BarPainter extends CustomPainter {
  final double from, to, t;
  final Palette pal;
  _BarPainter(this.from, this.to, this.t, this.pal);
  @override
  void paint(Canvas canvas, Size s) {
    final bar = RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(s.height / 2));
    canvas.drawRRect(bar.shift(const Offset(0, 9)), Paint()
      ..color = navy.withValues(alpha: pal.dark ? .5 : .15)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 15));
    canvas.drawRRect(bar, Paint()..color = pal.dark ? const Color(0xFF111D57) : Colors.white);
    canvas.drawRRect(bar.deflate(.5), Paint()
      ..style = PaintingStyle.stroke
      ..color = pal.dark ? periSoft.withValues(alpha: .16) : navy.withValues(alpha: .07));
    // Seçim damlası: yolun ortasında uzar, hedefte toparlanır.
    final w = (s.width - 10) / 5, e = const Cubic(.2, 0, 0, 1).transform(t);
    final x = from + (to - from) * e, stretch = sin(pi * e) * min(1.6, (to - from).abs()) * w * .2;
    final pill = Rect.fromCenter(center: Offset(5 + (x + .5) * w, s.height / 2), width: w + 1 + stretch, height: s.height - 10 - stretch * .14);
    canvas.drawRRect(RRect.fromRectAndRadius(pill, Radius.circular(pill.height / 2)),
        Paint()..color = pal.dark ? periSoft.withValues(alpha: .15) : const Color(0xFFE9EBFD));
  }

  @override
  bool shouldRepaint(_BarPainter o) => o.t != t || o.to != to || o.from != from || o.pal != pal;
}

class _PlusButton extends StatefulWidget {
  final VoidCallback onTap;
  const _PlusButton({required this.onTap});
  @override
  State<_PlusButton> createState() => _PlusButtonState();
}

class _PlusButtonState extends State<_PlusButton> {
  bool down = false;
  void _set(bool v) => setState(() => down = v);
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Yemek ekle',
        child: GestureDetector(
          onTapDown: (_) => _set(true),
          onTapCancel: () => _set(false),
          onTapUp: (_) => _set(false),
          onTap: () {
            HapticFeedback.mediumImpact();
            widget.onTap();
          },
          child: AnimatedScale(
            scale: down ? .92 : 1,
            duration: Duration(milliseconds: down ? 90 : 260),
            curve: down ? Curves.easeOut : Curves.easeOutBack,
            child: AnimatedRotation(
              turns: down ? .125 : 0,
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: CustomPaint(size: const Size.square(54), painter: _PlusPainter(c)),
            ),
          ),
        ),
      );
}

/// Köşeleri dolgulu artı: yazılmış değil, dökülmüş gibi.
class _PlusPainter extends CustomPainter {
  final Palette pal;
  _PlusPainter(this.pal);
  @override
  void paint(Canvas canvas, Size s) {
    final o = s.center(Offset.zero);
    canvas.drawCircle(o, s.width / 2, Paint()..color = pal.solid);
    const a = 10.0, h = 1.55, f = 2.6; // kol boyu, yarı kalınlık, iç köşe dolgusu
    final p = Path()..moveTo(-h, -a + h);
    for (var i = 0; i < 4; i++) {
      final r = i * pi / 2, cs = cos(r), sn = sin(r);
      Offset q(double x, double y) => Offset(x * cs - y * sn, x * sn + y * cs);
      void cubic(Offset c1, Offset c2, Offset e) => p.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, e.dx, e.dy);
      if (i == 0) p.moveTo(q(-h, -a + h).dx, q(-h, -a + h).dy);
      cubic(q(-h, -a - .5), q(h, -a - .5), q(h, -a + h));
      p.lineTo(q(h, -h - f).dx, q(h, -h - f).dy);
      cubic(q(h, -h - .4), q(h + .4, -h), q(h + f, -h));
      p.lineTo(q(a - h, -h).dx, q(a - h, -h).dy);
    }
    canvas.save();
    canvas.translate(o.dx, o.dy);
    canvas.drawPath(p..close(), Paint()..color = pal.onSolid);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PlusPainter o) => o.pal != pal;
}

/// 24 x 24 ızgarada tek aile: 1,75 çizgi, yuvarlak uç. [fill] 0 çizgi, 1 dolu.
class _IconPainter extends CustomPainter {
  final NavIcon icon;
  final double fill;
  final Color color, back;
  _IconPainter(this.icon, this.fill, this.color, this.back);

  static final Path _h = logoH().transform((Matrix4.identity()..translate(1.35, 1.35)..scale(.0213, .0213)).storage);
  static Path _o(double x, double y, double r) => Path()..addOval(Rect.fromCircle(center: Offset(x, y), radius: r));

  /// Azalan üç sütun: kilo aşağı iner.
  static Path _bars(double grow) {
    final p = Path();
    for (final (x, top) in const [(3.1, 3.4), (9.65, 8.6), (16.2, 13.8)]) {
      p.addRRect(RRect.fromRectAndRadius(Rect.fromLTRB(x, top, x + 4.7, 20.6).inflate(grow * .9), Radius.circular(2.35 + grow * .7)));
    }
    return p;
  }

  static final _line = {
    NavIcon.bugun: _h,
    NavIcon.gidisat: _bars(0),
    NavIcon.sor: _bubble,
    NavIcon.profil: Path()
      ..addPath(_o(12, 7.6, 4), Offset.zero)
      ..addPath(_shoulders, Offset.zero),
  };
  static final Path _shoulders = Path()
    ..moveTo(12, 14.6)
    ..cubicTo(16.4, 14.6, 19.6, 16.4, 19.6, 18.7)
    ..cubicTo(19.6, 20.4, 18.3, 21, 16.6, 21)
    ..lineTo(7.4, 21)
    ..cubicTo(5.7, 21, 4.4, 20.4, 4.4, 18.7)
    ..cubicTo(4.4, 16.4, 7.6, 14.6, 12, 14.6)
    ..close();
  static final Path _bubble = Path()
    ..moveTo(12, 2.9)
    ..cubicTo(17.2, 2.9, 21, 6.6, 21, 11.4)
    ..cubicTo(21, 16.2, 17.2, 19.9, 12, 19.9)
    ..cubicTo(10.9, 19.9, 9.9, 19.75, 8.95, 19.4)
    ..cubicTo(7.6, 20.4, 6.1, 21, 4.6, 21.1)
    ..cubicTo(4.1, 21.1, 3.95, 20.6, 4.25, 20.25)
    ..cubicTo(4.9, 19.4, 5.25, 18.4, 5.3, 17.4)
    ..cubicTo(3.85, 15.85, 3, 13.75, 3, 11.4)
    ..cubicTo(3, 6.6, 6.8, 2.9, 12, 2.9)
    ..close();
  static final Path _hook = Path()
    ..moveTo(9.6, 9.3)
    ..cubicTo(9.7, 7.8, 10.7, 7, 12.05, 7)
    ..cubicTo(13.45, 7, 14.5, 7.9, 14.5, 9.2)
    ..cubicTo(14.5, 11, 12.1, 11.2, 12.1, 13);
  static final _solid = {
    NavIcon.bugun: _h,
    NavIcon.gidisat: _bars(.55),
    NavIcon.sor: _bubble,
    NavIcon.profil: Path()
      ..addPath(_o(12, 7.6, 4.8), Offset.zero)
      ..addPath(_shoulders, Offset.zero),
  };

  @override
  void paint(Canvas canvas, Size s) {
    canvas.scale(s.width / 24);
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.75
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    void question(Color col) {
      canvas.drawPath(_hook, Paint()
        ..color = col
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.9
        ..strokeCap = StrokeCap.round);
      canvas.drawCircle(const Offset(12.1, 15.8), 1.15, Paint()..color = col);
    }

    if (fill < 1) {
      canvas.drawPath(_line[icon]!, line);
      if (icon == NavIcon.sor) question(color);
    }
    if (fill > 0) {
      canvas.save();
      canvas.clipRect(Rect.fromLTRB(-1, 24.5 - 25.5 * fill, 25, 25));
      canvas.drawPath(_solid[icon]!, Paint()..color = color);
      if (icon != NavIcon.gidisat) canvas.drawPath(icon == NavIcon.profil ? _shoulders : _solid[icon]!, line..strokeWidth = icon == NavIcon.bugun ? .9 : 1.2);
      if (icon == NavIcon.sor) question(back);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_IconPainter o) => o.fill != fill || o.color != color || o.icon != icon;
}
