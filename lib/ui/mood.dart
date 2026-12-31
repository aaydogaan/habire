import 'package:flutter/material.dart';
import '../core/report.dart';
import 'theme.dart';

/// İsteğe bağlı küçük soru: neden yedin, ne kadar açtın. Boş geçilebilir, kaydı engellemez.
class MoodPicker extends StatefulWidget {
  final MealMood value;
  final ValueChanged<MealMood> onChanged;
  const MoodPicker({super.key, required this.value, required this.onChanged});
  @override
  State<MoodPicker> createState() => _MoodPickerState();
}

class _MoodPickerState extends State<MoodPicker> {
  late bool open = !widget.value.isEmpty;
  MealMood get v => widget.value;
  void _set({Reason? reason, bool clearReason = false, int? hunger, int? fullness, bool? out}) => widget.onChanged(MealMood(
      reason: clearReason ? null : reason ?? v.reason, hunger: hunger == 0 ? null : hunger ?? v.hunger,
      fullness: fullness == 0 ? null : fullness ?? v.fullness, out: out ?? v.out));

  @override
  Widget build(BuildContext context) => AnimatedSize(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: !open
            ? Align(
                alignment: Alignment.centerLeft,
                child: Press(onTap: () => setState(() => open = true),
                    child: Padding(padding: const EdgeInsets.symmetric(vertical: 13), child: Text('Neden yedin?', style: ts(15.5, w: 700, color: c.accent)))),
              )
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const SizedBox(height: 12),
                Text('Neden yedin?', style: ts(15.5, w: 700)),
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final r in Reason.values) Tag(r.label, on: v.reason == r, onTap: () => _set(reason: r, clearReason: v.reason == r)),
                  Tag('Dışarıda yedim', on: v.out, onTap: () => _set(out: !v.out)),
                ]),
                const SizedBox(height: 14),
                _scale('Yemeden önce açlığın', v.hunger, 'tok', 'çok aç', (n) => _set(hunger: n)),
                const SizedBox(height: 10),
                _scale('Sonra tokluğun', v.fullness, 'hâlâ aç', 'fazla tok', (n) => _set(fullness: n)),
                const SizedBox(height: 8),
              ]),
      );

  Widget _scale(String title, int? n, String low, String high, ValueChanged<int> f) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('$title${n == null ? '' : ': $n / 5'}', style: ts(15, w: 650)),
        const SizedBox(height: 6),
        Row(children: [
          for (var i = 1; i <= 5; i++)
            Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 2.5),
                child: Tag('$i', pad: 0, min: 0, on: n == i, onTap: () => f(n == i ? 0 : i)))),
        ]),
        Padding(padding: const EdgeInsets.fromLTRB(6, 3, 6, 0),
            child: Row(children: [Text(low, style: ts(13.5, color: c.mute)), const Spacer(), Text(high, style: ts(13.5, color: c.mute))])),
      ]);
}
