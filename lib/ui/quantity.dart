import 'dart:math';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import '../core/food.dart';
import 'theme.dart';

/// Tek satır: ad, miktar, kalori. Dokununca miktar paneli satırın altında açılır.
class FoodRow extends StatelessWidget {
  final Portion portion;
  final bool open;
  final VoidCallback onToggle;
  final ValueChanged<Portion> onChanged;
  final VoidCallback onDelete;
  const FoodRow({super.key, required this.portion, required this.open, required this.onToggle,
    required this.onChanged, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final p = portion;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Press(
        onTap: onToggle,
        label: '${p.food.name}, ${amountText(p)}, ${n0(p.kcal)} kalori. Miktarı değiştir',
        child: ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 11),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.food.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(17, w: 650, h: 1.25)),
                  if (p.food.estimated || p.unsure)
                    Text(p.food.estimated ? 'Gemini tahmini' : 'Miktarı ben varsaydım', style: ts(13, color: c.mute)),
                ]),
              ),
              const SizedBox(width: 10),
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                height: 40,
                padding: const EdgeInsets.only(left: 14, right: 8),
                decoration: ShapeDecoration(color: open ? c.solid : c.sunk, shape: const StadiumBorder()),
                child: Row(children: [
                  Text(amountText(p), style: ts(15, w: 700, color: open ? c.onSolid : c.ink)),
                  Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 20,
                      color: open ? c.onSolid : c.mute),
                ]),
              ),
              SizedBox(width: 58,
                  child: Text('${p.food.estimated ? '~' : ''}${n0(p.kcal)}', textAlign: TextAlign.right, style: ts(17, w: 750))),
            ]),
          ),
        ),
      ),
      AnimatedSize(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: open
            ? QuantityPanel(portion: p, onChanged: onChanged, onDelete: onDelete)
            : const SizedBox(width: double.infinity),
      ),
    ]);
  }
}

enum _Typing { none, amount, unit }

class QuantityPanel extends StatefulWidget {
  final Portion portion;
  final ValueChanged<Portion> onChanged;
  final VoidCallback onDelete;
  const QuantityPanel({super.key, required this.portion, required this.onChanged, required this.onDelete});
  @override
  State<QuantityPanel> createState() => _QuantityPanelState();
}

class _QuantityPanelState extends State<QuantityPanel> {
  _Typing typing = _Typing.none;
  String buf = '';
  Portion get p => widget.portion;
  bool get grams => p.unit == gramUnit;

  void _step(int dir) {
    setState(() => buf = '');
    _qty(_next(dir));
  }

  @override
  void dispose() {
    // "Tamam" demeden kapatılsa da yazılan ölçü saklansın.
    if (typing == _Typing.unit && evaluate(buf) != null) {
      final f = p.food, u = p.unit, g = p.perUnit;
      Future.microtask(() => store.setUnit(f, u, g));
    }
    super.dispose();
  }

  /// Bir sonraki yuvarlak değere gider: ¼'ten sonra ½, 145'ten sonra 150.
  double _next(int dir) {
    final s = grams ? 10.0 : .5, k = p.qty / s;
    final n = dir > 0 ? (k + 1e-6).floor() + 1 : (k - 1e-6).ceil() - 1;
    return n <= 0 ? (grams ? 5 : .25) : n * s;
  }

  void _qty(double q) => widget.onChanged(p.copy(qty: q.clamp(grams ? 1 : .25, grams ? 5000 : 99)));

  /// "120+30", "1½", "2,5" anlaşılır.
  static double? evaluate(String s) {
    double sum = 0;
    for (final part in s.split('+')) {
      if (part.isEmpty) continue;
      var t = part.replaceAll(',', '.');
      var v = 0.0;
      for (final (sym, x) in const [('½', .5), ('¼', .25)]) {
        while (t.contains(sym)) {
          t = t.replaceFirst(sym, '');
          v += x;
        }
      }
      if (t.isNotEmpty) {
        final d = double.tryParse(t);
        if (d == null) return null;
        v += d;
      }
      sum += v;
    }
    return sum > 0 ? sum : null;
  }

  void _key(String k) {
    HapticFeedback.selectionClick();
    setState(() {
      if (k == '⌫') {
        if (buf.isNotEmpty) buf = buf.substring(0, buf.length - 1);
      } else if (buf.length < 9) {
        buf += k;
      }
    });
    final v = evaluate(buf);
    if (typing == _Typing.amount && v != null) _qty(v);
    if (typing == _Typing.unit && v != null && v <= 2000) widget.onChanged(p.copy(food: p.food.withUnit(p.unit, v)));
  }

  void _done() {
    final v = evaluate(buf);
    if (typing == _Typing.unit && v != null && v <= 2000) {
      widget.onChanged(p.copy(food: store.setUnit(p.food, p.unit, v)));
    }
    setState(() => typing = _Typing.none);
  }

  void _type(_Typing t) => setState(() {
        typing = typing == t ? _Typing.none : t;
        buf = '';
      });

  @override
  Widget build(BuildContext context) {
    final f = p.food;
    final amount = grams ? n0(p.qty) : qtyText(p.qty), typed = typing == _Typing.amount;
    // Gram her zaman ikinci sırada, kaydırmadan görünür.
    final names = [for (final u in f.units) u.$1];
    final units = names.isEmpty ? [gramUnit] : [names.first, gramUnit, ...names.skip(1)];
    return Container(
      margin: const EdgeInsets.only(bottom: 12, top: 2),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(26)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (typing != _Typing.unit && units.length > 1) ...[
          _chips([
            for (final u in units)
              Tag(u == gramUnit ? (f.liquid ? 'ml' : 'gram') : u, on: p.unit == u, onTap: () {
                setState(() {
                  typing = _Typing.none;
                  buf = '';
                });
                widget.onChanged(p.to(u));
              }),
          ]),
          const SizedBox(height: 10),
        ],
        Row(children: [
          IconBtn(Icons.remove_rounded, 'Azalt', bg: c.card, size: 52, onTap: () => _step(-1)),
          Expanded(
            child: Press(
              label: 'Miktarı yaz, şu an ${amountText(p)}',
              onTap: () => _type(_Typing.amount),
              child: ExcludeSemantics(
                child: Column(children: [
                  FittedBox(
                    child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                      // Altı çizgili sayı: dokunup yazılabilir.
                      Container(
                        decoration: BoxDecoration(border: Border(bottom: BorderSide(width: 2.5, color: typed ? c.accent : c.line))),
                        child: Text(typed && buf.isNotEmpty ? buf : amount,
                            style: ts(42, w: 800, h: 1.12, color: typed ? (buf.isEmpty ? c.mute : c.accent) : c.ink)),
                      ),
                      Text(' ${unitName(f, p.unit)}', style: ts(18, w: 650, color: c.mute)),
                    ]),
                  ),
                  const SizedBox(height: 4),
                  Text('${n0(p.kcal)} kcal${grams ? '' : ', ${n0(p.grams)} ${unitName(f, gramUnit)}'}', style: ts(14.5, w: 650, color: c.mute)),
                ]),
              ),
            ),
          ),
          IconBtn(Icons.add_rounded, 'Artır', bg: c.card, size: 52, onTap: () => _step(1)),
        ]),
        const SizedBox(height: 10),
        if (typing == _Typing.none) ...[
          if (grams)
            Ruler(value: p.qty, step: 5, major: 10, label: n0, onChanged: _qty)
          else
            Row(children: [
              for (final q in const [.5, 1.0, 1.5, 2.0, 3.0])
                Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 2.5),
                    child: Tag(qtyText(q), pad: 0, bg: c.card, on: (p.qty - q).abs() < .01, onTap: () => _qty(q)))),
            ]),
          Row(children: [
            Press(onTap: widget.onDelete, label: '${f.name}, listeden sil',
                child: SizedBox(width: 44, height: 48, child: Icon(CupertinoIcons.trash, size: 20, color: c.mute))),
            const Spacer(),
            if (!grams) _link('1 ${p.unit} = ${n0(p.perUnit)} ${unitName(f, gramUnit)}, düzelt', () => _type(_Typing.unit)),
          ]),
        ] else ...[
          if (typing == _Typing.unit)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text('Senin 1 ${p.unit} ölçün: ${buf.isEmpty ? n0(p.perUnit) : buf} ${unitName(f, gramUnit)}',
                  textAlign: TextAlign.center, style: ts(16, w: 700, color: c.accent)),
            ),
          _pad(),
          const SizedBox(height: 8),
        ],
      ]),
    );
  }

  Widget _chips(List<Widget> l) => SizedBox(
      height: 44,
      child: ListView.separated(scrollDirection: Axis.horizontal, itemCount: l.length,
          separatorBuilder: (_, __) => const SizedBox(width: 6), itemBuilder: (_, i) => l[i]));

  Widget _link(String t, VoidCallback f, {Color? color}) => Press(
      onTap: f,
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 13),
          child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14, w: 650, color: color ?? c.accent))));

  Widget _pad() {
    const rows = [['1', '2', '3', '⌫'], ['4', '5', '6', '½'], ['7', '8', '9', '¼'], [',', '0', '+', 'Tamam']];
    return Column(children: [
      for (final r in rows)
        Row(children: [
          for (final k in r)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(3),
                child: Press(
                  label: k == '⌫' ? 'Sil' : k,
                  onTap: () => k == 'Tamam' ? _done() : _key(k),
                  child: Container(
                      height: 50,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: k == 'Tamam' ? c.solid : c.card, borderRadius: BorderRadius.circular(16)),
                      child: ExcludeSemantics(child: Text(k, style: ts(k == 'Tamam' ? 14 : 20, w: 700, color: k == 'Tamam' ? c.onSolid : c.ink)))),
                ),
              ),
            ),
        ]),
    ]);
  }
}

/// Kaydırılan cetvel: her adımda hafif, ana çizgide belirgin titreşim.
class Ruler extends StatefulWidget {
  final double value, step;
  final int major;
  final String Function(double) label;
  final ValueChanged<double> onChanged;
  final double min, max;
  final double? gap;
  const Ruler({super.key, this.gap, this.min = 0, this.max = 5000, required this.value, required this.step, required this.major, required this.label, required this.onChanged});
  @override
  State<Ruler> createState() => _RulerState();
}

class _RulerState extends State<Ruler> with SingleTickerProviderStateMixin {
  late final a = AnimationController.unbounded(vsync: this);
  late double pos = widget.value / widget.step;
  int sent = -1;
  bool mine = false;
  double get gap => widget.gap ?? (widget.major == 10 ? 9 : 26);

  @override
  void initState() {
    super.initState();
    a.addListener(() => _move(a.value));
  }

  @override
  void didUpdateWidget(Ruler o) {
    super.didUpdateWidget(o);
    if (o.step != widget.step || !mine) {
      if (o.step != widget.step) a.stop();
      pos = widget.value / widget.step;
    }
    mine = false;
  }

  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  void _move(double v) {
    v = v.clamp(max(1, (widget.min / widget.step).ceil()), widget.max / widget.step).toDouble();
    final r = v.round();
    setState(() => pos = v);
    if (r != sent) {
      sent = r;
      r % widget.major == 0 ? HapticFeedback.lightImpact() : HapticFeedback.selectionClick();
      mine = true;
      widget.onChanged(r * widget.step);
    }
  }

  @override
  Widget build(BuildContext context) => Semantics(
        slider: true,
        label: 'Miktar cetveli',
        value: widget.label(widget.value),
        increasedValue: widget.label(widget.value + widget.step),
        decreasedValue: widget.label(max(widget.step, widget.value - widget.step)),
        onIncrease: () => widget.onChanged(min(widget.max, widget.value + widget.step)),
        onDecrease: () => widget.onChanged(max(max(widget.min, widget.step), widget.value - widget.step)),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (_) {
            a.stop();
            sent = pos.round();
          },
          onHorizontalDragUpdate: (d) => _move(pos - d.delta.dx / gap),
          onHorizontalDragEnd: (d) {
            final v = -(d.primaryVelocity ?? 0).clamp(-2600.0, 2600.0) / gap;
            final end = FrictionSimulation(.02, pos, v).finalX.clamp(max(1, widget.min / widget.step), widget.max / widget.step).roundToDouble();
            a.value = pos;
            a.animateTo(end, duration: const Duration(milliseconds: 520), curve: Curves.easeOutCubic);
          },
          child: SizedBox(height: 62, width: double.infinity,
              child: CustomPaint(painter: _RulerPainter(pos, widget.step, widget.major, gap, widget.label, c))),
        ),
      );
}

class _RulerPainter extends CustomPainter {
  final double pos, step, gap;
  final int major;
  final String Function(double) label;
  final Palette pal;
  _RulerPainter(this.pos, this.step, this.major, this.gap, this.label, this.pal);
  @override
  void paint(Canvas canvas, Size s) {
    final mid = s.width / 2, n = (mid / gap).ceil() + 1;
    final p = Paint()..strokeCap = StrokeCap.round;
    for (var i = max(0, pos.round() - n); i <= pos.round() + n; i++) {
      final x = mid + (i - pos) * gap;
      final fade = (1 - ((x - mid).abs() / mid)).clamp(0.0, 1.0);
      final big = i % major == 0, half = major >= 10 && i % (major ~/ 2) == 0;
      p
        ..color = (big ? pal.ink : pal.mute).withValues(alpha: (big ? .9 : .55) * pow(fade, .7))
        ..strokeWidth = big ? 2.4 : 1.6;
      canvas.drawLine(Offset(x, 6), Offset(x, big ? 28 : (half ? 22 : 17)), p);
      if (big) {
        final tp = TextPainter(text: TextSpan(text: label(i * step), style: ts(13, w: 650, color: pal.mute.withValues(alpha: fade))),
            textDirection: TextDirection.ltr)..layout();
        tp.paint(canvas, Offset(x - tp.width / 2, 38));
      }
    }
    canvas.drawLine(Offset(mid, 2), Offset(mid, 32), Paint()
      ..color = peri
      ..strokeWidth = 4.5
      ..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(_RulerPainter o) => o.pos != pos || o.step != step || o.pal != pal;
}
