import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../core/calorie.dart';
import '../core/cloud.dart';
import '../core/food.dart';
import '../core/store.dart';

late Store store;
late Cloud cloud;

const navy = Color(0xFF030C35), peri = Color(0xFF727BDD), periSoft = Color(0xFFB4BCFA), snow = Color(0xFFF2F3FF);

/// Kurumsal dört rengin açık ve koyu kullanımı.
class Palette {
  final bool dark;
  final Color bg, card, sunk, ink, mute, line, solid, onSolid, accent;
  /// Yalnızca payın aşıldığı günler için. Marka renkleriyle karışmaz, renk körlüğünde de ayrılır.
  Color get slip => dark ? const Color(0xFFD9713A) : const Color(0xFFC2561F);
  Color get slipText => dark ? const Color(0xFFF0A27B) : const Color(0xFFA94614);
  const Palette._(this.dark, this.bg, this.card, this.sunk, this.ink, this.mute, this.line, this.solid, this.onSolid, this.accent);
  static const light = Palette._(false, snow, Colors.white, Color(0xFFE7E9FC), navy, Color(0xFF555C8C),
      Color(0xFFDFE2F8), navy, Colors.white, Color(0xFF4C55BE));
  static const night = Palette._(true, navy, Color(0xFF0C174B), Color(0xFF142058), snow, Color(0xFFA5ADDF),
      Color(0xFF1E2B68), periSoft, navy, periSoft);
}

Palette c = Palette.light;

TextStyle ts(double size, {double w = 500, Color? color, double h = 1.35, double? ls}) => TextStyle(
    fontFamily: 'Manrope', fontSize: size, height: h, color: color ?? c.ink, letterSpacing: ls ?? (size >= 22 ? -size * .035 : -.1),
    fontWeight: FontWeight.values[(w ~/ 100 - 1).clamp(0, 8)], fontVariations: [FontVariation('wght', w)],
    fontFeatures: const [FontFeature.tabularFigures()]);

final _int = NumberFormat('#,##0', 'tr'), _one = NumberFormat('0.0', 'tr'), _any = NumberFormat('0.##', 'tr');
String n0(num v) => _int.format(v.round());
String n1(num v) => _one.format(v);

String qtyText(double q) {
  final whole = q.floor(), r = q - whole;
  final f = switch (r) { .5 => '½', .25 => '¼', .75 => '¾', _ => null };
  if (f != null) return whole == 0 ? f : '$whole$f';
  return _any.format(q);
}

String unitName(Food f, String u) => u == gramUnit ? (f.liquid ? 'ml' : 'g') : u;
String amountText(Portion p) => p.unit == gramUnit
    ? '${n0(p.qty)} ${unitName(p.food, p.unit)}'
    : '${qtyText(p.qty)} ${p.unit}';

String dayName(DateTime d) {
  final k = daysBetween(d, store.now());
  return k == 0 ? 'Bugün' : (k == 1 ? 'Dün' : DateFormat('d MMMM', 'tr').format(d));
}

String monthPart(DateTime d) =>
    '${DateFormat('MMMM', 'tr').format(d)} ${d.day <= 10 ? 'başı' : (d.day <= 20 ? 'ortası' : 'sonu')}';

/// Kaydırılan içerik durum çubuğunun altında okunmaz hale gelmesin: üstte zemine karışan perde.
class TopVeil extends StatelessWidget {
  final Widget child;
  const TopVeil({super.key, required this.child});
  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.paddingOf(context).top;
    return Stack(children: [
      Positioned.fill(child: child),
      Positioned(
        top: 0, left: 0, right: 0, height: h + 12,
        child: IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(
            begin: Alignment.topCenter, end: Alignment.bottomCenter,
            colors: [c.bg, c.bg.withValues(alpha: .94), c.bg.withValues(alpha: 0)], stops: [0, h / (h + 12), 1])))),
      ),
    ]);
  }
}

class Press extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final String? label;
  final bool selected;
  const Press({super.key, required this.child, this.onTap, this.label, this.selected = false});
  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> {
  bool down = false;
  void _set(bool v) {
    if (mounted && down != v) setState(() => down = v);
  }

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        enabled: widget.onTap != null,
        selected: widget.selected,
        label: widget.label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: widget.onTap == null ? null : (_) => _set(true),
          onTapCancel: () => _set(false),
          onTapUp: (_) => _set(false),
          onTap: widget.onTap == null
              ? null
              : () {
                  HapticFeedback.lightImpact();
                  widget.onTap!();
                },
          child: AnimatedScale(scale: down ? .965 : 1, duration: const Duration(milliseconds: 110), child: widget.child),
        ),
      );
}

class Btn extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool primary;
  final double height;
  const Btn(this.label, {super.key, this.onTap, this.primary = true, this.height = 56});
  @override
  Widget build(BuildContext context) => Press(
        onTap: onTap,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 160),
          opacity: onTap == null ? .32 : 1,
          child: Container(
            constraints: BoxConstraints(minHeight: height),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            decoration: ShapeDecoration(color: primary ? c.solid : c.sunk, shape: const StadiumBorder()),
            child: Text(label, textAlign: TextAlign.center, style: ts(16, w: 700, color: primary ? c.onSolid : c.ink)),
          ),
        ),
      );
}

class Tag extends StatelessWidget {
  final String label;
  final bool on;
  final VoidCallback? onTap;
  final double pad, min;
  final Color? bg;
  const Tag(this.label, {super.key, this.on = false, this.onTap, this.pad = 15, this.min = 48, this.bg});
  @override
  Widget build(BuildContext context) => Press(
        onTap: onTap,
        selected: on,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          constraints: BoxConstraints(minHeight: 44, minWidth: min),
          padding: EdgeInsets.symmetric(horizontal: pad),
          decoration: ShapeDecoration(color: on ? c.solid : (bg ?? c.sunk), shape: const StadiumBorder()),
          child: Center(widthFactor: 1, child: Text(label, style: ts(15, w: 650, color: on ? c.onSolid : c.ink))),
        ),
      );
}

class IconBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color? bg, fg;
  final double size;
  const IconBtn(this.icon, this.label, {super.key, this.onTap, this.bg, this.fg, this.size = 46});
  @override
  Widget build(BuildContext context) => Press(
        onTap: onTap,
        label: label,
        child: Container(
            width: size, height: size,
            decoration: BoxDecoration(color: bg ?? c.sunk, shape: BoxShape.circle),
            child: Icon(icon, size: size * .47, color: fg ?? (onTap == null ? c.mute : c.ink))),
      );
}

InputDecoration field(String hint, {String? suffix}) => InputDecoration(
    hintText: hint, suffixText: suffix, hintStyle: ts(16, color: c.mute), suffixStyle: ts(15, color: c.mute),
    filled: true, fillColor: c.sunk, contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide.none),
    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide(color: c.accent, width: 1.6)));

Future<T?> sheet<T>(BuildContext context, Widget child, {bool tall = false}) => showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: c.card,
      barrierColor: navy.withValues(alpha: .45),
      constraints: const BoxConstraints(maxWidth: 460),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(34))),
      clipBehavior: Clip.antiAlias,
      builder: (x) => tall
          ? FractionallySizedBox(heightFactor: .96, child: child)
          : Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(x).bottom),
              child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(22, 10, 22, 20 + MediaQuery.paddingOf(x).bottom),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Center(child: Container(width: 38, height: 5, margin: const EdgeInsets.only(bottom: 16),
                        decoration: ShapeDecoration(color: c.line, shape: const StadiumBorder()))),
                    child,
                  ]))),
    );

void toast(BuildContext context, String msg, {VoidCallback? undo}) => ScaffoldMessenger.of(context)
  ..clearSnackBars()
  ..showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 5),
      backgroundColor: c.solid,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      margin: const EdgeInsets.fromLTRB(18, 0, 18, 88),
      content: Text(msg, style: ts(15, w: 600, color: c.onSolid)),
      action: undo == null ? null : SnackBarAction(label: 'Geri al', textColor: c.dark ? navy : periSoft, onPressed: undo)));

/// Etiket solda, değer sağda; dokunulabilirse okla.
class InfoRow extends StatelessWidget {
  final String label, value;
  final VoidCallback? onTap;
  final bool last, strong;
  const InfoRow(this.label, this.value, {super.key, this.onTap, this.last = false, this.strong = true});
  @override
  Widget build(BuildContext context) => Press(
        onTap: onTap,
        child: Container(
          constraints: BoxConstraints(minHeight: onTap == null ? 48 : 58),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: c.line))),
          child: Row(children: [
            Expanded(child: Text(label, style: ts(16, w: 620, h: 1.3))),
            if (value.isNotEmpty) ...[
              const SizedBox(width: 10),
              // Değer kendi genişliği kadar yer tutar, kalan yer etikete kalır.
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .46),
                child: Text(value, textAlign: TextAlign.right, style: ts(16.5, w: strong ? 800 : 620, h: 1.3, color: strong ? c.ink : c.mute)),
              ),
            ],
            if (onTap != null) Icon(Icons.chevron_right_rounded, color: c.mute),
          ]),
        ),
      );
}

class Panel extends StatelessWidget {
  final String? title, note;
  final Widget child;
  const Panel({super.key, this.title, this.note, required this.child});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
        decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(28)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (title != null) Text(title!, style: ts(19, w: 800)),
          if (note != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(note!, style: ts(15, color: c.mute))),
          if (title != null || note != null) const SizedBox(height: 10),
          child,
        ]),
      );
}

/// Geri düğmeli, kaydırılan alt sayfa.
class SubPage extends StatelessWidget {
  final List<Widget> children;
  final List<Widget> actions;
  final Widget? bottom;
  const SubPage({super.key, required this.children, this.actions = const [], this.bottom});
  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context), keys = MediaQuery.viewInsetsOf(context).bottom;
    return Scaffold(
      backgroundColor: c.bg,
      resizeToAvoidBottomInset: false,
      body: Column(children: [
        Padding(
          padding: EdgeInsets.fromLTRB(20, pad.top + 10, 20, 8),
          child: Row(children: [
            IconBtn(Icons.arrow_back_rounded, 'Geri', size: 44, bg: c.card, onTap: () => Navigator.pop(context)),
            const Spacer(),
            ...actions,
          ]),
        ),
        Expanded(child: ListView(padding: EdgeInsets.fromLTRB(20, 8, 20, (bottom == null ? pad.bottom : 0) + 24 + (bottom == null ? keys : 0)), children: children)),
        if (bottom != null) Padding(padding: EdgeInsets.fromLTRB(20, 8, 20, keys > 0 ? keys + 10 : pad.bottom + 12), child: bottom),
      ]),
    );
  }
}

Future<T?> go<T>(BuildContext context, Widget page) => Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));

String signedKg(double v) => '${v > .04 ? '+' : (v < -.04 ? '−' : '')}${n1(v.abs())} kg';
