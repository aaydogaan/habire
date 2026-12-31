import 'dart:math';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../core/calorie.dart';
import '../core/stats.dart';
import '../core/store.dart';
import 'me.dart';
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
      const SizedBox(height: 30),
      _Calendar(onDay: widget.onDay),
      const SizedBox(height: 32),
      Row(children: [
        for (final (l, v) in const [('7 gün', 7), ('30 gün', 30), ('Tümü', null)])
          Padding(padding: const EdgeInsets.only(right: 8), child: Tag(l, bg: c.card, on: range == v, onTap: () => setState(() {
            range = v;
            allSlips = false;
          }))),
      ]),
      const SizedBox(height: 18),
      if (s.complete == 0)
        _Card(child: Text(s.days == 0 ? 'İstatistikler ilk günün bitince başlar. Yarın burada ilk sonucun olur.'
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
    final p = store.profile, total = p.startWeight - p.goalWeight, done = p.startWeight - store.weight;
    final f = total <= 0 ? 1.0 : (done / total).clamp(0.0, 1.0);
    const fg = Colors.white, soft = periSoft;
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
        const SizedBox(height: 22),
        Text(done.abs() < .05 ? 'Hedefe ${n1(max(0, store.weight - p.goalWeight))} kilo var'
            : '${n1(done.abs())} kilo ${done > 0 ? 'verdin' : 'aldın'}, ${n1(max(0, store.weight - p.goalWeight))} kilo kaldı', style: ts(17, w: 700, color: fg)),
        const SizedBox(height: 12),
        Semantics(
          label: 'Yolun yüzde ${(f * 100).round()} kadarı tamam',
          child: Container(
            height: 10, alignment: Alignment.centerLeft,
            decoration: ShapeDecoration(color: peri.withValues(alpha: .34), shape: const StadiumBorder()),
            child: FractionallySizedBox(widthFactor: max(.03, f), child: const DecoratedBox(
                decoration: ShapeDecoration(color: soft, shape: StadiumBorder()), child: SizedBox.expand())),
          ),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Text(n1(p.startWeight), style: ts(14, w: 650, color: soft)),
          const Spacer(),
          Text('%${n1(f * 100)}', style: ts(14, w: 750, color: fg)),
          const Spacer(),
          Text('${n1(p.goalWeight)} kg', style: ts(14, w: 650, color: soft)),
        ]),
      ]),
    );
  }
}

/// Ay takvimi. Durum hem renkle hem şekille ayrılır: payında daire, fire kare, eksik halka.
class _Calendar extends StatefulWidget {
  final ValueChanged<DateTime> onDay;
  const _Calendar({required this.onDay});
  @override
  State<_Calendar> createState() => _CalendarState();
}

class _CalendarState extends State<_Calendar> {
  late DateTime month = DateTime(store.now().year, store.now().month);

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
      Row(children: [for (final d in const ['Pt', 'Sa', 'Ça', 'Pe', 'Cu', 'Ct', 'Pz'])
        Expanded(child: Text(d, textAlign: TextAlign.center, style: ts(13.5, w: 650, color: c.mute)))]),
      const SizedBox(height: 4),
      for (var r = 0; r < rows; r++)
        Row(children: [
          for (var k = 0; k < 7; k++)
            Expanded(child: () {
              final n = r * 7 + k - lead + 1;
              return n < 1 || n > count ? const SizedBox(height: 48) : _cell(DateTime(month.year, month.month, n), now, start);
            }()),
        ]),
      const SizedBox(height: 10),
      Wrap(spacing: 16, runSpacing: 6, children: [
        _key(DayState.payinda, 'Payında'), _key(DayState.fire, 'Fire'), _key(DayState.eksik, 'Eksik yazılmış'), _key(DayState.bos, 'Kayıt yok'),
      ]),
      const SizedBox(height: 8),
      Text('Payını %5\'ten fazla aştığın gün fire sayılır. Alt çizgi tartıldığın gün.', style: ts(14, color: c.mute)),
    ]);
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
    final fg = switch (s) {
      null => c.mute.withValues(alpha: .6), DayState.payinda => navy, DayState.fire => Colors.white, DayState.bos => c.mute, _ => c.ink,
    };
    return Press(
      onTap: active ? () => widget.onDay(d) : null,
      label: '${DateFormat('d MMMM', 'tr').format(d)}${s == null ? '' : ', ${switch (s) {
        DayState.payinda => 'payında', DayState.fire => 'fire', DayState.eksik => 'eksik yazılmış', DayState.bos => 'kayıt yok', _ => 'sürüyor'}}'}'
          '${kcal == null ? '' : ', ${n0(kcal)} kalori'}${weighed ? ', tartıldın' : ''}',
      child: ExcludeSemantics(
        child: SizedBox(
          height: 48,
          child: Stack(alignment: Alignment.center, children: [
            Container(width: 40, height: 40, alignment: Alignment.center, decoration: s == null ? null : _mark(s, 40),
                child: Text('${d.day}', style: ts(15, w: s == null ? 600 : 750, h: 1, color: fg))),
            if (weighed) Positioned(bottom: 0, child: Container(width: 16, height: 3.5, decoration: ShapeDecoration(color: c.ink, shape: const StadiumBorder()))),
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
              Container(width: max(4, (b.maxWidth - 74) * (v ?? 0).abs() / cap), height: 20,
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
