import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../core/calorie.dart';
import '../core/habits.dart';
import '../core/steps.dart';
import '../core/walk.dart';
import 'theme.dart';

String walkTime(double min) => min < 60 ? '${min.round()} dk' : '${min.round() ~/ 60} sa ${min.round() % 60} dk';

/// Hangi gün kaç adım, kaç kilometre, kaç kalori.
class StepsPage extends StatefulWidget {
  final DateTime day;
  const StepsPage({super.key, required this.day});
  @override
  State<StepsPage> createState() => _StepsPageState();
}

class _StepsPageState extends State<StepsPage> {
  late DateTime day = dayOf(widget.day);
  int range = 7;
  bool asking = false, asked = false;

  @override
  void initState() {
    super.initState();
    // Mesafe izni sonradan eklendi: adımı olup mesafesi gelmeyen telefonda bir kez istenir.
    store.refreshSteps(ask: stepsSupported && store.stepsBy.isNotEmpty && store.kmBy.isEmpty);
  }

  Future<void> _connect() async {
    setState(() => asking = true);
    await store.refreshSteps(ask: true);
    if (mounted) setState(() { asking = false; asked = true; });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final all = store.walks(), w = store.walkOn(day);
          return SubPage(children: [
            Text('Adımların', style: ts(30, w: 800, h: 1.15)),
            if (all.isEmpty) ..._connectView() else ...[
              const SizedBox(height: 16),
              _Hero(day: day, w: w),
              const SizedBox(height: 12),
              _chart(),
              const SizedBox(height: 12),
              _averages(all),
              const SizedBox(height: 28),
              Text('Gün gün', style: ts(21, w: 800)),
              const SizedBox(height: 6),
              for (final x in all) _row(x),
              const SizedBox(height: 18),
              Text('Kalori, ${n0(store.profile.height)} cm boyuna ve o günlerdeki kilona göre normal tempo yürüyüşün toplamıdır. iPhone\'daki Hareket daha düşük görünür, '
                  'çünkü yürümesen de harcayacağın kısmı düşer. Mesafe ${store.kmBy.isEmpty ? 'de boyundan tahmin edilir' : 'iPhone\'unun ölçümüdür'}. '
                  'Günde 10 bin adım yeme payının içinde zaten sayılı, fazlası günün açığını büyütür.', style: ts(14.5, color: c.mute)),
            ],
          ]);
        },
      );

  List<Widget> _connectView() => [
        const SizedBox(height: 8),
        Text(!stepsSupported ? 'Adımların iPhone\'daki Sağlık uygulamasından okunur. Bu cihazda okunamıyor.'
            : asked ? 'Sağlık\'tan adım gelmedi. iPhone\'da Sağlık > Profil > Uygulamalar > Habire altında Adımlar izninin açık olduğuna bak.'
            : 'iPhone\'un zaten sayıyor. Sağlık iznini bir kez verirsen her gün kaç adım attığını, kaç kilometre yürüdüğünü ve kaç kalori yaktığını burada görürsün.',
            style: ts(17, color: c.mute)),
        if (stepsSupported) ...[
          const SizedBox(height: 20),
          Btn(asking ? 'Sağlık\'a bakıyorum' : (asked ? 'Yeniden dene' : 'Adımlarımı bağla'), onTap: asking ? null : _connect),
        ],
      ];

  Widget _chart() {
    final today = dayOf(store.now()), start = dayOf(store.startDay);
    final days = [for (var i = range - 1; i >= 0; i--) addDays(today, -i)];
    final top = max(stepGoal * 1.12, days.map((d) => d.isBefore(start) ? 0 : store.stepsOn(d) ?? 0).reduce(max) * 1.02);
    const h = 150.0;
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          for (final (t, n) in const [('Son 7 gün', 7), ('Son 30 gün', 30)])
            Padding(padding: const EdgeInsets.only(right: 8), child: Tag(t, on: range == n, onTap: () => setState(() => range = n))),
        ]),
        const SizedBox(height: 10),
        Text('Çizgi 10 bin adım. Bir güne dokun, yukarıda açılsın.', style: ts(14.5, color: c.mute)),
        const SizedBox(height: 12),
        SizedBox(
          height: h + 26,
          child: LayoutBuilder(builder: (_, b) {
            final slot = b.maxWidth / range;
            void pick(double x) {
              final d = days[(x / slot).floor().clamp(0, range - 1)];
              if (d.isBefore(start) || d == day) return;
              HapticFeedback.selectionClick();
              setState(() => day = d);
            }
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => pick(d.localPosition.dx),
              onHorizontalDragUpdate: (d) => pick(d.localPosition.dx),
              child: Stack(children: [
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  for (final (i, d) in days.indexed)
                    SizedBox(
                      width: slot,
                      child: Semantics(
                        label: '${DateFormat('d MMMM', 'tr').format(d)}, ${store.stepsOn(d) == null ? 'veri yok' : '${n0(store.stepsOn(d)!)} adım'}',
                        excludeSemantics: true,
                        child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic,
                            width: range == 7 ? 30 : max(4, slot - 3),
                            height: d.isBefore(start) ? 0 : max(4, h * (store.stepsOn(d) ?? 0) / top),
                            decoration: BoxDecoration(color: d == day ? c.solid : (store.stepsOn(d) == null ? c.line : peri), borderRadius: BorderRadius.vertical(top: Radius.circular(range == 7 ? 9 : 4), bottom: const Radius.circular(3))),
                          ),
                          SizedBox(height: 26, child: Center(child: range == 7 ? Text(DateFormat('E', 'tr').format(d), style: ts(13.5, w: d == day ? 800 : 600, h: 1, color: d.isBefore(start) ? c.line : (d == day ? c.ink : c.mute)))
                              : (i % 7 == 1 ? OverflowBox(maxWidth: 40, child: Text('${d.day}', textAlign: TextAlign.center, style: ts(13, w: 600, h: 1, color: c.mute))) : null))),
                        ]),
                      ),
                    ),
                ]),
                Positioned(left: 0, right: 0, bottom: 26 + h * stepGoal / top, child: IgnorePointer(child: Container(height: 1.5, color: c.ink.withValues(alpha: .5)))),
              ]),
            );
          }),
        ),
      ]),
    );
  }

  Widget _averages(List<WalkDay> all) {
    // Bugün bitmediği için ortalamayı düşürmesin.
    final done = [for (final x in all) if (x.day != dayOf(store.now())) x], l = done.isEmpty ? all : done;
    final best = all.reduce((a, b) => a.steps >= b.steps ? a : b);
    return Panel(
      title: 'Başladığından beri',
      child: Column(children: [
        InfoRow('Günlük ortalama', '${n0(l.map((x) => x.steps).reduce((a, b) => a + b) / l.length)} adım'),
        InfoRow('Toplam yol', '${n1(all.fold(0.0, (a, x) => a + x.km))} km'),
        InfoRow('Yürüyerek yaktığın', '${n0(all.fold(0.0, (a, x) => a + x.kcal))} kcal'),
        InfoRow('En hareketli gün', '${DateFormat('d MMMM', 'tr').format(best.day)}, ${n0(best.steps)}'),
        InfoRow('Hedefi tutturduğun', '${all.where((x) => x.reached).length} / ${all.length} gün', last: true),
      ]),
    );
  }

  Widget _row(WalkDay x) => Builder(builder: (row) => Press(
        onTap: () {
          setState(() => day = x.day);
          Scrollable.of(row).position.animateTo(0, duration: const Duration(milliseconds: 420), curve: Curves.easeOutCubic);
        },
        label: '${DateFormat('d MMMM EEEE', 'tr').format(x.day)}, ${n0(x.steps)} adım, ${n0(x.kcal)} kalori',
        child: ExcludeSemantics(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 13),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
            child: Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(daysBetween(x.day, store.now()) < 2 ? dayName(x.day) : DateFormat('d MMMM, EEEE', 'tr').format(x.day), style: ts(16.5, w: 700)),
                Text('${n1(x.km)} km, ${walkTime(x.minutes)}', style: ts(14.5, color: c.mute)),
              ])),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text('${n0(x.steps)} adım', style: ts(16.5, w: 800)),
                Text('${n0(x.kcal)} kcal', style: ts(14.5, w: 650, color: c.accent)),
              ]),
            ]),
          ),
        ),
      ));
}

class _Hero extends StatelessWidget {
  final DateTime day;
  final WalkDay? w;
  const _Hero({required this.day, required this.w});
  @override
  Widget build(BuildContext context) {
    final n = w?.steps ?? 0, left = stepGoal - n, today = dayKey(day) == dayKey(store.now());
    Widget cell(String v, String l) => Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          FittedBox(fit: BoxFit.scaleDown, child: Text(v, maxLines: 1, style: ts(20, w: 800, h: 1.2, color: Colors.white))),
          Text(l, style: ts(14, w: 600, color: periSoft)),
        ]));
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
      decoration: BoxDecoration(color: c.dark ? const Color(0xFF101C58) : navy, borderRadius: BorderRadius.circular(32)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(daysBetween(day, store.now()) < 2 ? dayName(day) : DateFormat('d MMMM, EEEE', 'tr').format(day), style: ts(16, w: 700, color: periSoft)),
        const SizedBox(height: 4),
        TweenAnimationBuilder<double>(
          tween: Tween(end: n.toDouble()), duration: const Duration(milliseconds: 600), curve: Curves.easeOutCubic,
          builder: (_, v, __) => FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(w == null ? 'Veri yok' : n0(v), style: ts(60, w: 800, h: 1.05, ls: -3.2, color: Colors.white))),
        ),
        Text(w == null ? 'Bu gün için Sağlık\'ta adım görünmüyor.' : left <= 0 ? 'adım. 10 bini geçtin.' : (today ? 'adım, 10 bine ${n0(left)} kaldı' : 'adım'), style: ts(16, w: 650, color: Colors.white)),
        const SizedBox(height: 16),
        ClipRRect(borderRadius: BorderRadius.circular(5), child: TweenAnimationBuilder<double>(tween: Tween(end: (n / stepGoal).clamp(0, 1)), duration: const Duration(milliseconds: 600), curve: Curves.easeOutCubic,
            builder: (_, v, __) => LinearProgressIndicator(value: v, minHeight: 9, color: periSoft, backgroundColor: peri.withValues(alpha: .34)))),
        if (w != null) ...[
          const SizedBox(height: 18),
          Row(children: [cell('${n0(w!.kcal)} kcal', 'yaktın'), cell('${n1(w!.km)} km', 'yürüdün'), cell(walkTime(w!.minutes), 'yaklaşık süre')]),
        ],
      ]),
    );
  }
}
