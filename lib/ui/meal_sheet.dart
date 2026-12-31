import 'package:flutter/material.dart';
import '../core/store.dart';
import 'composer.dart';
import 'mood.dart';
import 'photos.dart';
import 'quantity.dart';
import 'theme.dart';

/// Kaydedilmiş öğün: miktar burada da aynı panelle, anında düzeltilir.
class MealSheet extends StatefulWidget {
  final DateTime day;
  final Meal meal;
  const MealSheet({super.key, required this.day, required this.meal});
  @override
  State<MealSheet> createState() => _MealSheetState();
}

class _MealSheetState extends State<MealSheet> {
  String? open;
  Entry? removed;

  void _remove(Entry e) {
    store.removeAll([e]);
    setState(() {
      removed = e;
      open = null;
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final l = store.meal(widget.day, widget.meal);
          final sum = l.fold<double>(0, (a, e) => a + e.kcal);
          double g(double Function(Entry) f) => l.fold(0, (a, e) => a + f(e));
          final photo = store.photos.contains(Store.photoKey(widget.day, widget.meal));
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
              Expanded(child: Text(widget.meal.label, style: ts(28, w: 800))),
              Text(n0(sum), style: ts(28, w: 800)),
              Text(' kcal', style: ts(15, w: 600, color: c.mute)),
            ]),
            Text(l.isEmpty ? '${dayName(widget.day)}, henüz kayıt yok' : dayName(widget.day), style: ts(15, color: c.mute)),
            if (l.isNotEmpty) ...[
              const SizedBox(height: 14),
              Row(children: [
                for (final (n, v) in [('protein', g((e) => e.portion.protein)), ('karbonhidrat', g((e) => e.portion.carb)), ('yağ', g((e) => e.portion.fat))])
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${n0(v)} g', style: ts(18, w: 800, h: 1.2)),
                      Text(n, style: ts(13.5, w: 600, color: c.mute)),
                    ]),
                  ),
              ]),
            ],
            const SizedBox(height: 10),
            if (photo) ...[
              ClipRRect(borderRadius: BorderRadius.circular(24),
                  child: SizedBox(height: 170, child: MealPhoto(day: widget.day, meal: widget.meal))),
              Align(alignment: Alignment.centerRight, child: Press(onTap: () => store.removePhoto(widget.day, widget.meal),
                  child: Padding(padding: const EdgeInsets.all(12), child: Text('Fotoğrafı kaldır', style: ts(14, w: 650, color: c.accent))))),
            ],
            for (final e in l)
              Dismissible(
                key: ValueKey(e.id),
                direction: DismissDirection.endToStart,
                background: Container(alignment: Alignment.centerRight, child: Text('Sil', style: ts(15, w: 700))),
                onDismissed: (_) => _remove(e),
                child: FoodRow(
                  portion: e.portion, open: open == e.id,
                  onToggle: () => setState(() => open = open == e.id ? null : e.id),
                  onChanged: (p) => store.update(e, portion: p),
                  onDelete: () => _remove(e),
                ),
              ),
            if (removed != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  Expanded(child: Text('${removed!.food.name} silindi', style: ts(15, color: c.mute))),
                  Tag('Geri al', onTap: () {
                    store.restore(removed!);
                    setState(() => removed = null);
                  }),
                ]),
              ),
            if (l.isNotEmpty)
              MoodPicker(key: ValueKey(widget.meal), value: store.mood(widget.day, widget.meal), onChanged: (x) => store.setMood(widget.day, widget.meal, x)),
            const SizedBox(height: 14),
            Btn(switch (widget.meal) { Meal.kahvalti => 'Kahvaltıya ekle', Meal.ogle => 'Öğleye ekle', Meal.aksam => 'Akşama ekle', Meal.ara => 'Ara öğüne ekle' }, onTap: () {
              final nav = Navigator.of(context);
              nav.pop();
              openComposer(nav.context, meal: widget.meal, day: widget.day);
            }),
          ]);
        },
      );
}
