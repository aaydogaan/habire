import 'dart:math';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../core/calorie.dart';
import '../core/habits.dart';
import '../core/steps.dart';
import '../core/walk.dart';
import 'quantity.dart';
import 'steps_page.dart';
import 'theme.dart';

String liters(int ml) => '${NumberFormat('0.##', 'tr').format(ml / 1000)} L';
String sleepText(int min) => '${min ~/ 60} sa${min % 60 == 0 ? '' : ' ${min % 60} dk'}';

/// Ana ekrandaki küçük halka: günün alışkanlıklarından kaçı tamam.
class RoutineRing extends StatelessWidget {
  final DateTime day;
  const RoutineRing({super.key, required this.day});
  @override
  Widget build(BuildContext context) {
    final n = store.habitCount(day), all = store.habits.length;
    return Press(
      onTap: () => go(context, RoutinePage(day: day)),
      label: 'Günlük düzen, $all alışkanlıktan $n tanesi tamam',
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(22)),
          child: Row(children: [
            RingMark(all == 0 ? 0 : n / all, child: Text('$n', style: ts(15, w: 800, h: 1))),
            const SizedBox(width: 9),
            Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Düzen', style: ts(16, w: 800, h: 1.2)),
              Text('$n / $all', style: ts(14, w: 600, h: 1.25, color: c.mute)),
            ]))),
          ]),
        ),
      ),
    );
  }
}

/// İçinde simge ya da sayı duran küçük ilerleme halkası.
class RingMark extends StatelessWidget {
  final double value, size;
  final Widget child;
  const RingMark(this.value, {super.key, this.size = 40, required this.child});
  @override
  Widget build(BuildContext context) => CustomPaint(
      painter: _Ring(value.clamp(0, 1), c), child: SizedBox.square(dimension: size, child: Center(child: child)));
}

class _Ring extends CustomPainter {
  final double f;
  final Palette pal;
  _Ring(this.f, this.pal);
  @override
  void paint(Canvas canvas, Size s) {
    final r = Rect.fromLTWH(3, 3, s.width - 6, s.height - 6);
    final p = Paint()..style = PaintingStyle.stroke..strokeWidth = 4.5..strokeCap = StrokeCap.round;
    canvas.drawArc(r, 0, 2 * pi, false, p..color = pal.dark ? const Color(0xFF26327A) : const Color(0xFFD6DAFA));
    if (f > 0) canvas.drawArc(r, -pi / 2, 2 * pi * f, false, p..color = pal.accent);
  }
  @override
  bool shouldRepaint(_Ring o) => o.f != f || o.pal != pal;
}

class RoutinePage extends StatefulWidget {
  final DateTime day;
  const RoutinePage({super.key, required this.day});
  @override
  State<RoutinePage> createState() => _RoutinePageState();
}

class _RoutinePageState extends State<RoutinePage> {
  late final note = TextEditingController(text: store.dayNotes[dayKey(widget.day)]);
  DateTime get day => widget.day;

  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  void _saveNote() {
    if (note.text.trim() != (store.dayNotes[dayKey(day)] ?? '')) store.setNote(store.dayNotes, day, note.text);
  }

  @override
  Widget build(BuildContext context) => PopScope(
        onPopInvokedWithResult: (_, __) => _saveNote(),
        child: ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            final sleep = store.sleepBy[dayKey(day)], steps = store.stepsOn(day);
            return SubPage(
              actions: [Tag('Düzenle', bg: c.card, onTap: () => sheet(context, const _HabitEditor()))],
              children: [
                Text('Günlük düzen', style: ts(30, w: 800, h: 1.15)),
                Text(dayName(day), style: ts(16, color: c.mute)),
                const SizedBox(height: 18),
                _water(context),
                const SizedBox(height: 12),
                Panel(child: Column(children: [
                  for (final (i, h) in store.habits.indexed) _habit(h, last: i == store.habits.length - 1),
                  if (store.habits.isEmpty) Padding(padding: const EdgeInsets.all(10), child: Text('Alışkanlık yok. Düzenle\'den ekleyebilirsin.', style: ts(15.5, color: c.mute))),
                ])),
                const SizedBox(height: 12),
                Panel(child: Column(children: [
                  InfoRow('Uyku', sleep == null ? 'Yaz' : sleepText(sleep), strong: sleep != null, onTap: () => sheet(context, _SleepSheet(day: day))),
                  InfoRow('Adım', steps != null ? '${n0(steps)}, ${n0(store.walkOn(day)!.kcal)} kcal' : (stepsSupported ? 'Sağlık\'a bağla' : 'iPhone\'da görünür'), strong: steps != null, last: true,
                      onTap: () => go(context, StepsPage(day: day))),
                ])),
                const SizedBox(height: 20),
                Text('Günün notu', style: ts(17, w: 800)),
                const SizedBox(height: 8),
                TextField(controller: note, minLines: 1, maxLines: 5, maxLength: 500, textCapitalization: TextCapitalization.sentences, style: ts(16),
                    onTapOutside: (_) {
                      FocusScope.of(context).unfocus();
                      _saveNote();
                    },
                    decoration: field('Bugün nasıldı?').copyWith(fillColor: c.card, counterText: '')),
                const SizedBox(height: 24),
                _HabitCalendar(),
              ],
            );
          },
        ),
      );

  Widget _water(BuildContext context) {
    final w = store.waterOn(day), goal = store.waterGoal;
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Text('Su', style: ts(19, w: 800)),
          const Spacer(),
          Text(liters(w), style: ts(30, w: 800, h: 1.1)),
          Press(onTap: () => sheet(context, const _WaterGoal()), label: 'Su hedefini değiştir',
              child: Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Text(' / ${liters(goal)}', style: ts(16, w: 700, color: c.accent)))),
        ]),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: TweenAnimationBuilder<double>(tween: Tween(end: (w / goal).clamp(0, 1)), duration: const Duration(milliseconds: 420), curve: Curves.easeOutCubic,
              builder: (_, v, __) => LinearProgressIndicator(value: v, minHeight: 11, color: peri, backgroundColor: c.sunk)),
        ),
        const SizedBox(height: 14),
        Row(children: [
          IconBtn(Icons.remove_rounded, 'Bir bardak azalt', size: 48, onTap: w == 0 ? null : () => store.addWater(day, -250)),
          const SizedBox(width: 8),
          Expanded(child: Btn('Bardak', height: 48, onTap: () => _drink(250))),
          const SizedBox(width: 8),
          Expanded(child: Btn('Şişe, 0,5 L', primary: false, height: 48, onTap: () => _drink(500))),
        ]),
        const SizedBox(height: 4),
      ]),
    );
  }

  void _drink(int ml) {
    HapticFeedback.lightImpact();
    store.addWater(day, ml);
  }

  Widget _habit(Habit h, {required bool last}) {
    final auto = store.autoDone(h, day), done = store.habitDone(h, day);
    final sub = h.perWeek < 7 ? 'Bu hafta ${store.habitWeek(h, day)} / ${h.perWeek}'
        : auto ? 'Kaydından işaretlendi' : null;
    return Press(
      selected: done,
      label: '${h.name}, ${done ? 'tamam' : 'yapılmadı'}',
      onTap: done ? null : () { // tiklenen gün geri alınmaz
        HapticFeedback.selectionClick();
        store.checkHabit(h, day);
      },
      child: ExcludeSemantics(
        child: Container(
          constraints: const BoxConstraints(minHeight: 58),
          decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: c.line))),
          child: Row(children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 30, height: 30,
              decoration: BoxDecoration(shape: BoxShape.circle, color: done ? c.solid : Colors.transparent, border: Border.all(color: done ? c.solid : c.mute.withValues(alpha: .55), width: 2)),
              child: done ? Icon(Icons.check_rounded, size: 19, color: c.onSolid) : null,
            ),
            const SizedBox(width: 14),
            Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(h.name, style: ts(17, w: 700, h: 1.3)),
              if (sub != null) Text(sub, style: ts(14, color: c.mute)),
            ])),
          ]),
        ),
      ),
    );
  }
}

/// Son 16 haftanın karesi: sütun hafta, satır gün. Koyuluk o gün yapılanların oranı.
class _HabitCalendar extends StatefulWidget {
  _HabitCalendar();
  @override
  State<_HabitCalendar> createState() => _HabitCalendarState();
}

class _HabitCalendarState extends State<_HabitCalendar> {
  String? only;
  @override
  Widget build(BuildContext context) {
    final hs = only == null ? store.habits : store.habits.where((h) => h.id == only).toList();
    if (store.habits.isEmpty) return const SizedBox();
    const weeks = 16;
    final today = dayOf(store.now()), first = addDays(weekStart(today), -7 * (weeks - 1));
    double level(DateTime d) => hs.isEmpty ? 0 : hs.where((h) => store.habitDone(h, d)).length / hs.length;
    final month = [for (var i = 0; i < 30; i++) addDays(today, -i)].where((d) => !d.isBefore(dayOf(store.startDay))).toList();
    final avg = month.isEmpty ? 0.0 : month.map(level).reduce((a, b) => a + b) / month.length;
    return Panel(
      title: 'Alışkanlık takvimi',
      note: only == null ? 'Son 30 günde alışkanlıklarının ortalama %${(avg * 100).round()} kadarı tamam.'
          : 'Son ${month.length} günün ${month.where((d) => level(d) == 1).length} tanesinde.',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: 44,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final (id, n) in [(null, 'Hepsi'), for (final h in store.habits) (h.id, h.name)])
              Padding(padding: const EdgeInsets.only(right: 6), child: Tag(n, on: only == id, onTap: () => setState(() => only = id))),
          ]),
        ),
        const SizedBox(height: 16),
        Semantics(
          label: 'Son 16 haftanın alışkanlık takvimi',
          child: LayoutBuilder(builder: (_, b) {
            final cell = (b.maxWidth - 26) / weeks;
            return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: 26, child: Column(children: [for (var r = 0; r < 7; r++) SizedBox(height: cell, child: r.isEven && r < 6 ? FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(const ['Pt', '', 'Ça', '', 'Cu', '', ''][r], style: ts(12, w: 650, h: 1, color: c.mute))) : null)])),
              for (var w = 0; w < weeks; w++)
                Column(children: [
                  for (var r = 0; r < 7; r++)
                    () {
                      final d = addDays(first, w * 7 + r);
                      final v = d.isAfter(today) ? null : level(d);
                      return Container(
                        width: cell - 3, height: cell - 3, margin: const EdgeInsets.all(1.5),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(4.5),
                          color: v == null ? Colors.transparent : (v == 0 ? c.sunk : Color.lerp(c.dark ? const Color(0xFF2F3C86) : const Color(0xFFC3C9FB), c.dark ? periSoft : navy, v)),
                        ),
                      );
                    }(),
                ]),
            ]);
          }),
        ),
        const SizedBox(height: 10),
      ]),
    );
  }
}

class _WaterGoal extends StatelessWidget {
  const _WaterGoal();
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text('Su hedefi', style: ts(26, w: 800))),
            Text(liters(store.waterGoal), style: ts(30, w: 800)),
          ]),
          const SizedBox(height: 12),
          Ruler(value: store.waterGoal / 250, step: 1, major: 4, gap: 24, min: 4, max: 16, label: (v) => liters((v * 250).round()),
              onChanged: (v) => store.change(() => store.waterGoal = (v * 250).round())),
          const SizedBox(height: 16),
          Btn('Tamam', onTap: () => Navigator.pop(context)),
        ]),
      );
}

class _SleepSheet extends StatefulWidget {
  final DateTime day;
  const _SleepSheet({required this.day});
  @override
  State<_SleepSheet> createState() => _SleepSheetState();
}

class _SleepSheetState extends State<_SleepSheet> {
  late double q = (store.sleepBy[dayKey(widget.day)] ?? 450) / 15;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Gece ne kadar uyudun?', style: ts(26, w: 800)),
        const SizedBox(height: 10),
        Text(sleepText((q * 15).round()), textAlign: TextAlign.center, style: ts(40, w: 800)),
        const SizedBox(height: 6),
        Ruler(value: q, step: 1, major: 4, gap: 16, min: 4, max: 56, label: (v) => '${(v / 4).round()} sa', onChanged: (v) => setState(() => q = v)),
        const SizedBox(height: 16),
        Btn('Kaydet', onTap: () {
          store.change(() => store.sleepBy[dayKey(widget.day)] = (q * 15).round());
          Navigator.pop(context);
        }),
      ]);
}

class _HabitEditor extends StatefulWidget {
  const _HabitEditor();
  @override
  State<_HabitEditor> createState() => _HabitEditorState();
}

class _HabitEditorState extends State<_HabitEditor> {
  final name = TextEditingController();
  int perWeek = 7;
  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  void _add() {
    final n = name.text.trim();
    if (n.isEmpty) return;
    store.change(() => store.habits = [...store.habits, Habit('h${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}', n, perWeek: perWeek)]);
    name.clear();
    setState(() => perWeek = 7);
  }

  static String _freq(int n) => n == 7 ? 'Her gün' : 'Haftada $n';

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Alışkanlıkların', style: ts(26, w: 800)),
          const SizedBox(height: 10),
          for (final h in store.habits)
            Row(children: [
              Expanded(child: Text(h.name, style: ts(16.5, w: 650))),
              Tag(_freq(h.perWeek), onTap: () => store.change(() => store.habits = [
                for (final x in store.habits) x.id == h.id ? x.copy(perWeek: x.perWeek == 1 ? 7 : x.perWeek - 1) : x
              ])),
              Press(label: '${h.name}, sil', onTap: () => store.change(() => store.habits = store.habits.where((x) => x.id != h.id).toList()),
                  child: SizedBox(width: 46, height: 54, child: Icon(CupertinoIcons.trash, size: 20, color: c.mute))),
            ]),
          const SizedBox(height: 14),
          TextField(controller: name, textCapitalization: TextCapitalization.sentences, style: ts(16), onChanged: (_) => setState(() {}), onSubmitted: (_) => _add(), decoration: field('Yeni alışkanlık')),
          const SizedBox(height: 10),
          Row(children: [
            for (final n in const [7, 5, 3, 1])
              Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 2.5), child: Tag(n == 7 ? 'Her gün' : '$n gün', pad: 0, min: 0, on: perWeek == n, onTap: () => setState(() => perWeek = n)))),
          ]),
          const SizedBox(height: 14),
          Btn('Ekle', onTap: name.text.trim().isEmpty ? null : _add),
        ]),
      );
}
