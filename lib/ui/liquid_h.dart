import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'logo_paths.dart';
import 'theme.dart';

ui.FragmentProgram? _program;
ui.Image? _map, _mapSmall;
final Path _h = logoH(), _word = wordmark();

Future<void> loadLiquid() async {
  try {
    final p = await ui.FragmentProgram.fromAsset('shaders/h.frag');
    Future<ui.Image> image(String a) async {
      final d = await rootBundle.load(a);
      return (await (await ui.instantiateImageCodec(d.buffer.asUint8List())).getNextFrame()).image;
    }
    _map = await image('assets/brand/h_map.png');
    _mapSmall = await image('assets/brand/h_map_s.png');
    _program = p;
  } catch (e) {
    debugPrint('H gölgelendirici yüklenemedi: $e');
  }
}

Path _scaled(Path p, double k) => p.transform((Matrix4.identity()..scale(k, k)).storage);

/// Logodaki H bir kap gibi: içindeki sıvı bugünden kalan kaloriyi gösterir.
/// Kenarı vektör yoldur, her boyutta pürüzsüz çizilir.
class LiquidH extends StatefulWidget {
  final double size, level;
  final double from; // ilk açılışta sıvının indiği ya da yükseldiği seviye
  final Offset tilt;
  const LiquidH({super.key, required this.size, required this.level, this.from = 0, this.tilt = Offset.zero});
  @override
  State<LiquidH> createState() => _LiquidHState();
}

class _LiquidHState extends State<LiquidH> with SingleTickerProviderStateMixin {
  // Sürekli çizim pil yer: sıvı değişince çalkalanır, birkaç saniyede durulur.
  late final t = AnimationController(vsync: this, duration: const Duration(seconds: 9));
  late final ui.FragmentShader? shader = _program?.fragmentShader();
  bool still = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    still = MediaQuery.disableAnimationsOf(context);
    still ? t.value = 1 : (t.value == 0 ? t.forward() : null);
  }

  @override
  void didUpdateWidget(LiquidH o) {
    super.didUpdateWidget(o);
    if (!still && (o.level != widget.level || o.tilt != widget.tilt)) t.forward(from: t.value > .12 ? .12 : t.value);
  }

  @override
  void dispose() {
    t.dispose();
    shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: widget.from.clamp(0, 1), end: widget.level.clamp(0, 1)),
        duration: const Duration(milliseconds: 1300),
        curve: Curves.easeOutCubic,
        builder: (_, level, __) => RepaintBoundary(
            child: CustomPaint(size: Size.square(widget.size), painter: _HPainter(shader, t, level, widget.tilt, c.dark))),
      );
}

class _HPainter extends CustomPainter {
  final ui.FragmentShader? f;
  final Animation<double> t;
  final double level;
  final Offset tilt;
  final bool dark;
  _HPainter(this.f, this.t, this.level, this.tilt, this.dark) : super(repaint: t);
  @override
  void paint(Canvas canvas, Size s) {
    final paint = Paint()..isAntiAlias = true;
    if (f == null) {
      paint.shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
          colors: const [Color(0xFF1B2768), Color(0xFF1B2768), snow, peri], stops: [0, 1 - level, 1 - level, 1]).createShader(Offset.zero & s);
    } else {
      f!
        ..setFloat(0, s.width)
        ..setFloat(1, s.height)
        ..setFloat(2, t.value * 9)
        ..setFloat(3, level)
        ..setFloat(4, tilt.dx)
        ..setFloat(5, tilt.dy)
        ..setFloat(6, dark ? 1 : 0)
        ..setFloat(7, .25 + .75 * Curves.easeOut.transform((t.value * 9).clamp(0, 1)) * (1 - Curves.easeInOut.transform(t.value)))
        ..setImageSampler(0, s.width < 80 ? _mapSmall! : _map!);
      paint.shader = f;
    }
    canvas.drawPath(_scaled(_h, s.width / 1000), paint);
  }

  @override
  bool shouldRepaint(_HPainter o) => o.level != level || o.tilt != tilt || o.dark != dark;
}

/// Tek renk vektör çizim: H işareti ya da yazı logosu.
class LogoShape extends StatelessWidget {
  final double height;
  final Color? color;
  final bool word;
  const LogoShape.h({super.key, required this.height, this.color}) : word = false;
  const LogoShape.word({super.key, required this.height, this.color}) : word = true;
  @override
  Widget build(BuildContext context) => Semantics(
        label: 'habire', image: true,
        child: CustomPaint(
          size: word ? Size(height * wordmarkWidth / 100, height) : Size.square(height),
          painter: _ShapePainter(word ? _word : _h, height / (word ? 100 : 1000), color ?? c.ink),
        ),
      );
}

class _ShapePainter extends CustomPainter {
  final Path path;
  final double k;
  final Color color;
  _ShapePainter(this.path, this.k, this.color);
  @override
  void paint(Canvas canvas, Size s) => canvas.drawPath(_scaled(path, k), Paint()..color = color);
  @override
  bool shouldRepaint(_ShapePainter o) => o.color != color || o.k != k;
}
