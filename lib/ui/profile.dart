import 'dart:math';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../core/calorie.dart';
import '../core/habits.dart';
import '../core/patterns.dart';
import '../core/stats.dart';
import '../core/store.dart';
import '../core/walk.dart';
import 'balance.dart';
import 'composer.dart';
import 'me.dart';
import 'routine.dart';
import 'tab_bar.dart';
import 'theme.dart';

class ProfilePage extends StatefulWidget {
  final ValueChanged<DateTime> onDay;
  const ProfilePage({super.key, required this.onDay});
  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  int? range = 30;
  bool allSlips = false;

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context), p = store.profile;
    final s = statsFor(store, last: range);
    return ListView(padding: EdgeInsets.fromLTRB(20, pad.top + 10, 20, navSpace(context) + 16), children: [
      Row(children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Text(p.name.isEmpty ? 'Profil' : p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(30, w: 800, h: 1.2)),
          ),
        ),
        IconBtn(CupertinoIcons.gear_alt, 'Ayarlar', bg: c.card, onTap: () => Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => const SettingsPage()))),
      ]),
      const SizedBox(height: 14),
      _Journey(),
      const SizedBox(height: 12),
      _Body(),
      const SizedBox(height: 30),
      _Calendar(onDay: widget.onDay),
      const SizedBox(height: 30),
      ..._self(context),
      Row(children: [
        Expanded(child: Text('Kalori karnen', style: ts(21, w: 800))),
      ]),
      const SizedBox(height: 10),
      Row(children: [
        for (final (l, v) in const [('7 gün', 7), ('30 gün', 30), ('Tümü', null)])
          Padding(padding: const EdgeInsets.only(right: 8), child: Tag(l, bg: c.card, on: range == v, onTap: () => setState(() {
            range = v;
            allSlips = false;
          }))),
      ]),
      const SizedBox(height: 14),
      if (s.complete == 0)
        _Card(child: Text(s.days == 0 ? 'İlk günün bitince başlar. Yarın burada ilk sonucun olur.'
            : 'Bu aralıkta tam yazılmış gün yok. Bir günün bütün öğünlerini yazınca hesap başlar.', style: ts(16, color: c.mute)))
      else ...[
        _Summary(s),
        if (range != 7) ...[const SizedBox(height: 12), _Energy(s)],
        if (range != 7 && s.weekday.length >= 3) ...[const SizedBox(height: 12), _Weekdays(s)],
        const SizedBox(height: 12),
        _Meals(s),
        const SizedBox(height: 12),
        _Slips(s, all: allSlips, onAll: () => setState(() => allSlips = true), onDay: widget.onDay),
      ],
    ]);
  }

  /// Kişiye özel bölümler. Verisi yetmeyenler tek kartta, ne zaman açılacağıyla durur.
  List<Widget> _self(BuildContext context) {
    final found = findingsFor(store), then = thenAndNow(store), fav = favorites(store), full = completeDays(store).length;
    final wait = <(String, String, double)>[
      if (full < patternDays) ('Örüntülerin', '$patternDays tam günden $full tanesi yazıldı', full / patternDays),
      if (store.dayNumber < 15) ('İlk haftan ve şimdi', '15. günde açılır, bugün ${store.dayNumber}. gün', store.dayNumber / 15),
      if (fav.isEmpty) ('En çok yediklerin', 'Aynı yemeği ikinci kez yazınca başlar', 0),
    ];
    const gap = SizedBox(height: 12);
    return [
      if (found.isNotEmpty) ...[_Card(
        title: 'Sende fark ettiklerim',
        note: 'Birlikte görülen şeyler. Biri ötekinin sebebi demek değil.',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, f) in found.indexed)
            Container(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 14, bottom: i == found.length - 1 ? 0 : 14),
              decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: c.line))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(f.title, style: ts(17, w: 750, h: 1.3)),
                const SizedBox(height: 2),
                Text(f.body, style: ts(15, color: c.mute)),
              ]),
            ),
        ]),
      ), gap],
      if (then.isNotEmpty) ...[_Then(then), gap],
      if (fav.isNotEmpty) ...[_Card(
        title: 'En çok yediklerin',
        note: 'Dokununca bugüne eklemek için açılır',
        child: Column(children: [
          for (final (i, x) in fav.indexed)
            Press(
              onTap: () => openComposer(context, start: store.usual(x.food)),
              label: '${x.food.name}, ${x.times} kez',
              child: ExcludeSemantics(
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: c.line))),
                  child: Row(children: [
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(x.food.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(16, w: 700)),
                      Text('kalorinin %${(x.share * 100).round()} kadarı', style: ts(14, color: c.mute)),
                    ])),
                    Text('${x.times} kez', style: ts(16, w: 800)),
                  ]),
                ),
              ),
            ),
        ]),
      ), gap],
      if (wait.isNotEmpty) ...[_Card(
        title: 'Yazdıkça açılacaklar',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, (t, n, f)) in wait.indexed)
            Padding(
              padding: EdgeInsets.only(bottom: i == wait.length - 1 ? 0 : 16),
              child: Row(children: [
                RingMark(f, size: 34, child: const SizedBox()),
                const SizedBox(width: 14),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t, style: ts(16, w: 700, h: 1.3)),
                  Text(n, style: ts(14.5, color: c.mute)),
                ])),
              ]),
            ),
        ]),
      ), gap],
      const SizedBox(height: 18),
    ];
  }
}

/// İlk hafta ile son yedi gün yan yana. Yön iyi ya da kötü diye boyanmaz.
class _Then extends StatelessWidget {
  final List<Then> l;
  const _Then(this.l);
  static String _v(Then t, double v) => switch (t.unit) { 'dk' => sleepText(v.round()), 'ml' => '${n1(v / 1000)} L', '' => n0(v), _ => '${n0(v)} ${t.unit}' };
  @override
  Widget build(BuildContext context) => _Card(
        title: 'İlk haftan ve şimdi',
        child: Column(children: [
          Row(children: [
            const Spacer(flex: 4),
            Expanded(flex: 3, child: Text('İlk hafta', textAlign: TextAlign.right, style: ts(14, w: 650, color: c.mute))),
            Expanded(flex: 3, child: Text('Son 7 gün', textAlign: TextAlign.right, style: ts(14, w: 650, color: c.mute))),
          ]),
          const SizedBox(height: 4),
          for (final (i, t) in l.indexed)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 11),
              decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: c.line))),
              child: Row(children: [
                Expanded(flex: 4, child: Text(t.label, style: ts(15.5, w: 650))),
                Expanded(flex: 3, child: Text(_v(t, t.first), textAlign: TextAlign.right, style: ts(15.5, w: 600, color: c.mute))),
                Expanded(flex: 3, child: Text(_v(t, t.last), textAlign: TextAlign.right, style: ts(15.5, w: 800))),
              ]),
            ),
        ]),
      );
}

/// Vücudun rakamları. Dokununca ne anlama geldiği açıklanır.
class _Body extends StatelessWidget {
  _Body();
  @override
  Widget build(BuildContext context) {
    final p = store.profile, m = p.height / 100, kg = store.weight, base = bmr(p, kg, store.now());
    final l = [
      ('Günlük yakım', n0(store.burn), 'kcal', 'Dinlenirken harcadığın ${n0(base)} kcal ile gün içindeki hareketin toplamı. Günde yaklaşık 10 bin adıma göre hesaplanır; yürüyüşün bunun içinde.'
          '${store.adjustment == 0 ? '' : ' Gerçek gidişine göre ${signed(store.adjustment).replaceAll(',0', '')} kcal düzeltildi.'}'),
      ('Yeme payın', n0(store.target), 'kcal', 'Yakımından ${n0(store.burn - store.target)} kcal açık bırakılarak bulunur. Açığı Ayarlar\'dan değiştirebilirsin. Dinlenirken harcadığının altına inmez.'),
      ('Protein', n0(store.proteinGoal), 'g', 'Hedef kilonun her kilosu için 1,6 gram. Kilo verirken kası korumaya ve tok kalmaya yardım eder.'),
      ('Boy kilo oranı', n1(kg / (m * m)), 'VKİ', 'Kilonun boyunun karesine oranı. 18,5 ile 25 arası genel referanstır; ${n0(p.height)} cm için ${n0(18.5 * m * m)}–${n0(25 * m * m)} kilo. Hedefin olan ${n1(p.goalWeight)} kiloda ${n1(p.goalWeight / (m * m))} olur. Kas oranını görmez, tek başına bir şey söylemez.'),
    ];
    Widget tile((String, String, String, String) x) => Expanded(
          child: Press(
            onTap: () => sheet(context, Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(x.$1, style: ts(24, w: 800)),
              const SizedBox(height: 4),
              Text('${x.$2} ${x.$3}', style: ts(20, w: 750, color: c.accent)),
              const SizedBox(height: 12),
              Text(x.$4, style: ts(16.5, h: 1.5)),
              const SizedBox(height: 20),
              Btn('Tamam', onTap: () => Navigator.pop(context)),
            ])),
            label: '${x.$1}, ${x.$2} ${x.$3}, açıklaması',
            child: ExcludeSemantics(
              child: Container(
                padding: const EdgeInsets.fromLTRB(18, 14, 12, 14),
                decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(24)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  FittedBox(fit: BoxFit.scaleDown, child: Text(x.$1, maxLines: 1, style: ts(14.5, w: 650, color: c.mute))),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text.rich(TextSpan(children: [
                      TextSpan(text: x.$2, style: ts(25, w: 800, h: 1.2)),
                      TextSpan(text: ' ${x.$3}', style: ts(14.5, w: 650, color: c.mute)),
                    ])),
                  ),
                ]),
              ),
            ),
          ),
        );
    return Column(children: [
      Row(children: [tile(l[0]), const SizedBox(width: 12), tile(l[1])]),
      const SizedBox(height: 12),
      Row(children: [tile(l[2]), const SizedBox(width: 12), tile(l[3])]),
    ]);
  }
}

class _Card extends StatelessWidget {
  final Widget child;
  final String? title, note;
  const _Card({required this.child, this.title, this.note});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
        decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(28)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (title != null) Text(title!, style: ts(18, w: 800)),
          if (note != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(note!, style: ts(14.5, color: c.mute))),
          if (title != null) const SizedBox(height: 16),
          child,
        ]),
      );
}

String signed(double v) => '${v > 0 ? '+' : (v < 0 ? '−' : '')}${n1(v.abs())}';

/// Kaçıncı gün, ne zaman başladı, yolun neresinde.
class _Journey extends StatelessWidget {
  _Journey();
  @override
  Widget build(BuildContext context) {
    final p = store.profile, done = p.startWeight - store.weight;
    const fg = Colors.white, soft = periSoft;
    final walked = store.walks();
    Widget cell(String v, String l) => Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          FittedBox(fit: BoxFit.scaleDown, child: Text(v, maxLines: 1, style: ts(21, w: 800, h: 1.2, color: fg))),
          Text(l, maxLines: 1, style: ts(14, w: 600, color: soft)),
        ]));
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
      decoration: BoxDecoration(color: c.dark ? const Color(0xFF101C58) : navy, borderRadius: BorderRadius.circular(32)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('${store.dayNumber}.', style: ts(56, w: 800, h: 1, color: fg)),
          const SizedBox(width: 8),
          Padding(padding: const EdgeInsets.only(bottom: 6), child: Text('gün', style: ts(20, w: 700, color: soft))),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(padding: const EdgeInsets.only(bottom: 6),
                child: Text('Başlangıç\n${DateFormat('d MMMM y', 'tr').format(store.startDay)}', textAlign: TextAlign.right, style: ts(14.5, w: 600, color: soft))),
          ),
        ]),
        const SizedBox(height: 18),
        Text(done.abs() < .05 ? 'Hedefe ${n1(max(0, store.weight - p.goalWeight))} kilo var'
            : '${n1(done.abs())} kilo ${done > 0 ? 'verdin' : 'aldın'}, ${n1(max(0, store.weight - p.goalWeight))} kilo kaldı', style: ts(17, w: 700, color: fg)),
        const SizedBox(height: 14),
        Container(height: 1, color: peri.withValues(alpha: .35)),
        const SizedBox(height: 14),
        Row(children: [
          cell(n0({for (final e in store.entries) dayKey(e.at)}.length), 'gün yazdın'), const SizedBox(width: 8),
          cell(n0({for (final e in store.entries) '${dayKey(e.at)}${e.meal.name}'}.length), 'öğün'), const SizedBox(width: 8),
          walked.isEmpty ? cell(liters(store.water.values.fold(0, (a, b) => a + b)), 'su içtin') : cell('${n0(walked.fold(0.0, (a, x) => a + x.km))} km', 'yürüdün'),
        ]),
      ]),
    );
  }
}

enum Lens { kalori('Kalori'), adim('Adım'), su('Su'), uyku('Uyku');
  final String label;
  const Lens(this.label);
}

/// Ay takvimi, dört mercekle. Kaloride durum hem renkle hem şekille ayrılır: payında daire, fire kare, eksik halka.
class _Calendar extends StatefulWidget {
  final ValueChanged<DateTime> onDay;
  const _Calendar({required this.onDay});
  @override
  State<_Calendar> createState() => _CalendarState();
}

class _CalendarState extends State<_Calendar> {
  late DateTime month = DateTime(store.now().year, store.now().month);
  late DateTime sel = dayOf(store.now());
  Lens lens = Lens.kalori;

  /// Ölçünün hedefe oranı; kayıt yoksa null.
  double? _level(DateTime d) => switch (lens) {
        Lens.kalori => null,
        Lens.adim => switch (store.stepsOn(d)) { final n? => n / stepGoal, null => null },
        Lens.su => store.waterOn(d) == 0 ? null : store.waterOn(d) / store.waterGoal,
        Lens.uyku => switch (store.sleepBy[dayKey(d)]) { final n? => (n - 240) / 240, null => null }, // 4 saat açık, 8 saat dolu
      };

  @override
  Widget build(BuildContext context) {
    final now = dayOf(store.now()), start = dayOf(store.startDay);
    final lead = month.weekday - 1, count = DateTime(month.year, month.month + 1, 0).day;
    final canBack = month.isAfter(DateTime(start.year, start.month)), canNext = month.isBefore(DateTime(now.year, now.month));
    final rows = ((lead + count) / 7).ceil();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        const SizedBox(width: 4),
        Expanded(child: Text(DateFormat('MMMM y', 'tr').format(month), style: ts(20, w: 800))),
        IconBtn(Icons.chevron_left_rounded, 'Önceki ay', size: 44, bg: c.card, onTap: canBack ? () => setState(() => month = DateTime(month.year, month.month - 1)) : null),
        const SizedBox(width: 6),
        IconBtn(Icons.chevron_right_rounded, 'Sonraki ay', size: 44, bg: c.card, onTap: canNext ? () => setState(() => month = DateTime(month.year, month.month + 1)) : null),
      ]),
      const SizedBox(height: 10),
      Row(children: [
        for (final x in Lens.values) Expanded(child: Padding(padding: EdgeInsets.only(right: x == Lens.values.last ? 0 : 6), child: Tag(x.label, pad: 0, min: 0, bg: c.card, on: lens == x, onTap: () => setState(() => lens = x)))),
      ]),
      const SizedBox(height: 14),
      Row(children: [for (final d in const ['Pt', 'Sa', 'Ça', 'Pe', 'Cu', 'Ct', 'Pz'])
        Expanded(child: Text(d, textAlign: TextAlign.center, style: ts(13.5, w: 650, color: c.mute)))]),
      const SizedBox(height: 4),
      for (var r = 0; r < rows; r++)
        Row(children: [
          for (var k = 0; k < 7; k++)
            Expanded(child: () {
              final n = r * 7 + k - lead + 1;
              return n < 1 || n > count ? const SizedBox(height: 50) : _cell(DateTime(month.year, month.month, n), now, start);
            }()),
        ]),
      const SizedBox(height: 10),
      if (lens == Lens.kalori) ...[
        Wrap(spacing: 16, runSpacing: 6, children: [
          _key(DayState.payinda, 'Payında'), _key(DayState.fire, 'Fire'), _key(DayState.eksik, 'Eksik yazılmış'), _key(DayState.bos, 'Kayıt yok'),
        ]),
        const SizedBox(height: 8),
        Text('Payını %5\'ten fazla aştığın gün fire sayılır. Alt çizgi tartıldığın gün.', style: ts(14, color: c.mute)),
      ] else
        Text(switch (lens) { Lens.adim => 'Renk koyulaştıkça 10 bin adıma yaklaşmışsın.', Lens.su => 'Renk koyulaştıkça su hedefine yaklaşmışsın.', _ => 'Renk koyulaştıkça uykun 8 saate yaklaşmış.' }, style: ts(14, color: c.mute)),
      const SizedBox(height: 14),
      _day(context),
    ]);
  }

  /// Seçili günün özeti.
  Widget _day(BuildContext context) {
    final d = sel, k = dayKey(d), e = store.eatenOn(d), w = store.walkOn(d), b = store.balanceOn(d), z = store.sleepBy[k], kg = store.weights[k];
    final note = [store.dayNotes[k], store.weighNotes[k]].whereType<String>().join(' ');
    final l = [
      ('Yediğin', e == null ? 'kayıt yok' : '${n0(e)} / ${n0(store.allowance(d))} kcal', e != null),
      if (e != null) ('Protein', '${n0(store.proteinOn(d))} g', true),
      if (w != null) ('Adım', '${n0(w.steps)}, ${n0(w.kcal)} kcal', true),
      if (b != null) (b.gap >= 0 ? 'Açığın' : 'Fazlan', '${n0(b.gap.abs())} kcal', true),
      if (store.waterOn(d) > 0) ('Su', liters(store.waterOn(d)), true),
      if (z != null) ('Uyku', sleepText(z), true),
      if (store.habits.isNotEmpty) ('Düzen', '${store.habitCount(d)} / ${store.habits.length}', true),
      if (kg != null) ('Tartı', '${n1(kg)} kg', true),
    ];
    return _Card(
      title: DateFormat('d MMMM, EEEE', 'tr').format(d),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, x) in l.indexed) InfoRow(x.$1, x.$2, strong: x.$3, last: i == l.length - 1, onTap: b != null && (x.$1 == 'Açığın' || x.$1 == 'Fazlan') ? () => openBalance(context, d) : null),
        if (note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(note, style: ts(15.5, color: c.mute))),
        const SizedBox(height: 14),
        Btn('Güne git', primary: false, height: 48, onTap: () => widget.onDay(d)),
      ]),
    );
  }

  static BoxDecoration _mark(DayState s, double size) => switch (s) {
        DayState.payinda => const BoxDecoration(color: periSoft, shape: BoxShape.circle),
        DayState.fire => BoxDecoration(color: c.slip, borderRadius: BorderRadius.circular(size * .28)),
        DayState.eksik => BoxDecoration(border: Border.all(color: peri, width: 2), shape: BoxShape.circle),
        DayState.bos => BoxDecoration(color: c.sunk, border: Border.all(color: c.mute.withValues(alpha: .4)), shape: BoxShape.circle),
        DayState.suruyor => BoxDecoration(border: Border.all(color: c.ink, width: 2), shape: BoxShape.circle),
      };

  Widget _key(DayState s, String t) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 14, height: 14, decoration: _mark(s, 14)),
        const SizedBox(width: 6),
        Text(t, style: ts(14, w: 600, color: c.mute)),
      ]);

  Widget _cell(DateTime d, DateTime now, DateTime start) {
    final active = !d.isAfter(now) && !d.isBefore(start);
    final s = active ? dayState(store, d) : null;
    final weighed = store.weights.containsKey(dayKey(d)), kcal = store.eatenOn(d);
    final lv = active ? _level(d) : null, on = active && d == sel;
    final deco = s == null ? null : lens == Lens.kalori ? _mark(s, 38)
        : BoxDecoration(shape: BoxShape.circle, color: lv == null ? c.sunk : Color.lerp(c.dark ? const Color(0xFF26327A) : const Color(0xFFDDE1FD), c.dark ? periSoft : navy, lv.clamp(0, 1)));
    final fg = switch (s) {
      null => c.mute.withValues(alpha: .6), _ when lens != Lens.kalori => (lv ?? 0) > .55 ? (c.dark ? navy : Colors.white) : c.ink, DayState.payinda => navy, DayState.fire => Colors.white, DayState.bos => c.mute, _ => c.ink,
    };
    return Press(
      onTap: active ? () => setState(() => sel = d) : null,
      selected: on,
      label: '${DateFormat('d MMMM', 'tr').format(d)}${s == null ? '' : ', ${switch (s) {
        DayState.payinda => 'payında', DayState.fire => 'fire', DayState.eksik => 'eksik yazılmış', DayState.bos => 'kayıt yok', _ => 'sürüyor'}}'}'
          '${kcal == null ? '' : ', ${n0(kcal)} kalori'}${weighed ? ', tartıldın' : ''}',
      child: ExcludeSemantics(
        child: SizedBox(
          height: 50,
          child: Stack(alignment: Alignment.center, children: [
            if (on) Container(width: 46, height: 46, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: c.accent, width: 2.4))),
            Container(width: 38, height: 38, alignment: Alignment.center, decoration: deco,
                child: Text('${d.day}', style: ts(15, w: s == null ? 600 : 750, h: 1, color: fg))),
            if (weighed && lens == Lens.kalori) Positioned(bottom: 0, child: Container(width: 16, height: 3.5, decoration: ShapeDecoration(color: c.ink, shape: const StadiumBorder()))),
          ]),
        ),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  final Stats s;
  const _Summary(this.s);
  @override
  Widget build(BuildContext context) => _Card(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('%${(s.consistency * 100).round()}', style: ts(46, w: 800, h: 1)),
            const SizedBox(width: 12),
            Expanded(child: Padding(padding: const EdgeInsets.only(bottom: 3),
                child: Text('${s.complete} tam günün ${s.within} tanesinde payında kaldın', style: ts(15, w: 600, h: 1.3, color: c.mute)))),
          ]),
          const SizedBox(height: 14),
          _line('Ortalama açık', '${n0(s.avgDeficit!)} kcal', 'hedef ${n0(store.profile.deficit)}'),
          _line('Günlük ortalama', '${n0(s.avgKcal!)} kcal', 'payın ${n0(s.avgBudget!)}'),
          _line('Protein ortalaması', '${n0(s.avgProtein!)} g', 'hedef ${n0(store.proteinGoal)}'),
          _line('Fire verdiğin gün', '${s.over}', null),
          _line('Eksik ya da boş gün', '${s.partial + s.missing}', '${s.days} günde', last: true),
          Text('Yüzde ve ortalamalar yalnızca tam yazılmış günlerden.', style: ts(14, color: c.mute)),
        ]),
      );
  Widget _line(String a, String b, String? note, {bool last = false}) => Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: c.line))),
        child: Row(children: [
          Expanded(child: Text(a, style: ts(15.5, w: 600))),
          if (note != null) Text(note, style: ts(14, color: c.mute)),
          const SizedBox(width: 10),
          Text(b, style: ts(16.5, w: 800)),
        ]),
      );
}

/// Kayıttan hesaplanan kayıp ile tartının gösterdiği: ikisi uzaksa kayıt ya da yakım tahmini şaşıyordur.
class _Energy extends StatelessWidget {
  final Stats s;
  const _Energy(this.s);
  @override
  Widget build(BuildContext context) {
    final e = s.expectedKg, a = s.actualKg;
    final gap = e == null || a == null ? null : a - e;
    final text = gap == null
        ? 'Karşılaştırmak için en az bir hafta arayla iki tartı ve aradaki günlerin çoğunun yazılması gerekiyor.'
        : gap.abs() < .6
            ? 'İkisi uyumlu. Kayıtların ve yakım tahminin gerçeğe yakın.'
            : 'Tartı hesaptan ${n1(gap.abs())} kilo ${gap > 0 ? 'az' : 'çok'} düşmüş. Su, eksik kayıt ya da yakım tahmini olabilir. Birkaç tartı daha netleştirir.';
    final cap = [e?.abs() ?? 0, a?.abs() ?? 0, .5].reduce(max);
    Widget bar(String l, double? v, Color col) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(children: [
            SizedBox(width: 88, child: Text(l, style: ts(15, w: 650))),
            Expanded(child: LayoutBuilder(builder: (_, b) => Row(children: [
              Container(width: max(4, (b.maxWidth - 88) * (v ?? 0).abs() / cap), height: 20,
                  decoration: BoxDecoration(color: v == null ? c.sunk : col, borderRadius: const BorderRadius.horizontal(right: Radius.circular(4)))),
              const SizedBox(width: 8),
              Text(v == null ? 'yok' : '${signed(v)} kg', style: ts(15.5, w: 800, color: v == null ? c.mute : c.ink)),
            ]))),
          ]),
        );
    return _Card(
      title: 'Hesap ve tartı',
      note: '${s.complete} tam günde toplam ${n0(s.deficit.abs())} kcal ${s.deficit >= 0 ? 'açık' : 'fazla'}',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        bar('Kayıttan', e, peri),
        bar('Tartıdan', a, c.ink),
        Text(text, style: ts(14.5, color: c.mute)),
      ]),
    );
  }
}

class _Weekdays extends StatefulWidget {
  final Stats s;
  const _Weekdays(this.s);
  @override
  State<_Weekdays> createState() => _WeekdaysState();
}

class _WeekdaysState extends State<_Weekdays> {
  int? picked;
  @override
  Widget build(BuildContext context) {
    final w = widget.s.weekday;
    final top = w.entries.reduce((a, b) => a.value >= b.value ? a : b);
    final sel = w.containsKey(picked) ? picked! : top.key;
    final cap = max(100.0, w.values.map((v) => v.abs()).reduce(max));
    final up = max(0.0, top.value) / cap, down = max(0.0, -w.values.reduce(min)) / cap;
    const names = ['Pt', 'Sa', 'Ça', 'Pe', 'Cu', 'Ct', 'Pz'], full = 112.0;
    final scale = full / (up + down);
    final v = w[sel]!;
    return _Card(
      title: top.value > 0 ? 'Hangi gün zorluyor?' : 'Günlere göre',
      note: '${SettingsPage.dayNames[sel - 1]} günleri ortalama ${n0(v.abs())} kcal ${v > 0 ? 'payının üstünde' : 'payının altında'}',
      child: SizedBox(
        height: full + 32,
        child: Stack(children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var d = 1; d <= 7; d++)
              Expanded(
                child: Press(
                  onTap: w[d] == null ? null : () => setState(() => picked = d),
                  selected: d == sel,
                  label: '${SettingsPage.dayNames[d - 1]}, ${w[d] == null ? 'yeterli veri yok' : '${n0(w[d]!.abs())} kalori ${w[d]! > 0 ? 'üstünde' : 'altında'}'}',
                  child: ExcludeSemantics(
                    child: Column(children: [
                      SizedBox(
                        height: full,
                        child: Stack(alignment: Alignment.topCenter, children: [
                          if (w[d] != null)
                            Positioned(
                              top: w[d]! > 0 ? (up - w[d]! / cap) * scale : up * scale,
                              child: Container(
                                width: 24, height: max(3, w[d]!.abs() / cap * scale),
                                decoration: BoxDecoration(
                                    color: w[d]! > 0 ? c.slip : peri,
                                    borderRadius: w[d]! > 0 ? const BorderRadius.vertical(top: Radius.circular(4)) : const BorderRadius.vertical(bottom: Radius.circular(4))),
                              ),
                            ),
                        ]),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(height: 22, child: Text(names[d - 1], style: ts(14, w: d == sel ? 800 : 600, color: d == sel ? c.ink : c.mute))),
                    ]),
                  ),
                ),
              ),
          ]),
          // Sıfır çizgisi: o günün payı.
          Positioned(left: 0, right: 0, top: up * scale - .75, child: IgnorePointer(child: Container(height: 1.5, color: c.ink))),
        ]),
      ),
    );
  }
}

class _Meals extends StatelessWidget {
  final Stats s;
  const _Meals(this.s);
  @override
  Widget build(BuildContext context) {
    final top = s.mealShare.entries.reduce((a, b) => a.value >= b.value ? a : b);
    return _Card(
      title: 'Kalorin nereden geliyor?',
      note: 'En çok ${const {Meal.kahvalti: 'kahvaltıdan', Meal.ogle: 'öğle yemeğinden', Meal.aksam: 'akşam yemeğinden', Meal.ara: 'ara öğünlerden'}[top.key]}',
      child: Column(children: [
        for (final m in Meal.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(children: [
              SizedBox(width: 88, child: Text(m.label, style: ts(15, w: 650))),
              Expanded(child: LayoutBuilder(builder: (_, b) => Align(alignment: Alignment.centerLeft,
                  child: Container(width: max(3, b.maxWidth * (s.mealShare[m] ?? 0) / top.value), height: 16,
                      decoration: const BoxDecoration(color: peri, borderRadius: BorderRadius.horizontal(right: Radius.circular(4))))))),
              SizedBox(width: 48, child: Text('%${((s.mealShare[m] ?? 0) * 100).round()}', textAlign: TextAlign.right, style: ts(15.5, w: 800))),
            ]),
          ),
      ]),
    );
  }
}

class _Slips extends StatelessWidget {
  final Stats s;
  final bool all;
  final VoidCallback onAll;
  final ValueChanged<DateTime> onDay;
  const _Slips(this.s, {required this.all, required this.onAll, required this.onDay});
  @override
  Widget build(BuildContext context) => _Card(
        title: 'Fire verdiğin günler',
        note: s.slips.isEmpty ? 'Bu aralıkta yok.' : 'O gün en çok kaloriyi getirenlerle birlikte',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final x in all ? s.slips : s.slips.take(4))
            Press(
              onTap: () => onDay(x.day),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 11),
                decoration: BoxDecoration(border: Border(top: BorderSide(color: c.line))),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(DateFormat('d MMMM, EEEE', 'tr').format(x.day), style: ts(15.5, w: 700)),
                      Text(x.foods.join(', '), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14, color: c.mute)),
                    ]),
                  ),
                  const SizedBox(width: 10),
                  Text('+${n0(x.excess)}', style: ts(16.5, w: 800, color: c.slipText)),
                ]),
              ),
            ),
          if (!all && s.slips.length > 4)
            Press(onTap: onAll, child: Padding(padding: const EdgeInsets.only(top: 14), child: Text('${s.slips.length - 4} gün daha', style: ts(15, w: 700, color: c.accent)))),
        ]),
      );
}
