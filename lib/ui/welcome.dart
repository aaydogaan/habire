import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../core/calorie.dart';
import '../core/store.dart';
import 'liquid_h.dart';
import 'me.dart';
import 'quantity.dart';
import 'theme.dart';
import 'today.dart';
import 'trend.dart';
import 'photos.dart';

/// Tanıtım, ad, ölçüler, tempo, tartı günü. Her adımda tek soru.
class Welcome extends StatefulWidget {
  const Welcome({super.key});
  @override
  State<Welcome> createState() => _WelcomeState();
}

class _WelcomeState extends State<Welcome> {
  final pages = PageController();
  late final name = TextEditingController(text: store.profile.name);
  int step = 0;

  @override
  void dispose() {
    pages.dispose();
    name.dispose();
    super.dispose();
  }

  void _to(int i) {
    FocusScope.of(context).unfocus();
    pages.animateToPage(i, duration: const Duration(milliseconds: 420), curve: Curves.easeOutCubic);
    setState(() => step = i);
  }

  bool get ready => step != 1 || name.text.trim().isNotEmpty;

  void _next() {
    if ((pages.page ?? 0) != step) return; // geçiş sürerken ikinci dokunuş adım atlatmasın
    HapticFeedback.lightImpact();
    if (step < 4) return _to(step + 1);
    store.change(() {
      // Ad en sonda yazılır: yarıda kalırsa karşılama kaldığı gibi sürer.
      store.profile = store.profile.copy(name: name.text.trim());
      store.started = true;
      if (store.weights.isEmpty) store.weights[dayKey(store.now())] = store.profile.startWeight;
      if (store.startedAt.isEmpty) store.startedAt = dayKey(store.now());
    });
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context), keys = MediaQuery.viewInsetsOf(context).bottom;
    return Scaffold(
      backgroundColor: c.bg,
      resizeToAvoidBottomInset: false,
      body: PopScope(
        canPop: step == 0,
        onPopInvokedWithResult: (done, _) {
          if (!done) _to(step - 1);
        },
        child: Column(children: [
          if (step > 0)
            Padding(
              padding: EdgeInsets.fromLTRB(20, pad.top + 10, 20, 0),
              child: Row(children: [
                IconBtn(Icons.arrow_back_rounded, 'Geri', size: 44, bg: c.card, onTap: () => _to(step - 1)),
                const SizedBox(width: 16),
                Expanded(
                  child: Semantics(
                    label: '4 adımdan $step. adım',
                    child: Row(children: [
                      for (var i = 1; i <= 4; i++)
                        Expanded(child: AnimatedContainer(duration: const Duration(milliseconds: 260), height: 5, margin: const EdgeInsets.symmetric(horizontal: 3),
                            decoration: ShapeDecoration(color: i <= step ? c.accent : c.line, shape: const StadiumBorder()))),
                    ]),
                  ),
                ),
                const SizedBox(width: 60),
              ]),
            ),
          Expanded(
            child: PageView(controller: pages, physics: const NeverScrollableScrollPhysics(), children: [
              _Hero(),
              _page('Sana nasıl\nhitap edeyim?', 'Selam verirken lazım olacak.', [
                TextField(
                  controller: name,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.givenName],
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => ready ? _next() : null,
                  cursorColor: c.accent,
                  style: ts(30, w: 800),
                  decoration: InputDecoration(hintText: 'Adın', hintStyle: ts(30, w: 800, color: c.mute),
                      enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: c.line, width: 2)),
                      focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: c.accent, width: 2.5))),
                ),
              ]),
              _page('Ölçülerin', 'Kaydırarak ayarla. Yakımını bunlardan hesaplıyorum.', [_Body()]),
              _page('Tempon', 'Açık büyüdükçe hızlanır, ama açlık da artar.', [_Tempo()]),
              _page('Ne zaman\ntartılalım?', 'Her gün tartılmak moral bozar. Haftada bir ya da iki gün yeter.', [_Weigh()]),
            ]),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(24, 10, 24, keys > 0 ? keys + 12 : pad.bottom + 16),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(width: double.infinity, child: Btn(step == 0 ? 'Başlayalım' : (step == 4 ? 'Planım hazır, başla' : 'Devam'), onTap: ready ? _next : null)),
              if (step == 0 && !store.started)
                Press(onTap: () => openRestore(context), child: Padding(padding: const EdgeInsets.only(top: 14, bottom: 6), child: Text('Kaydım var', style: ts(15.5, w: 700, color: c.accent)))),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _page(String title, String note, List<Widget> body) => ListView(padding: const EdgeInsets.fromLTRB(24, 34, 24, 20), children: [
        Text(title, style: ts(36, w: 800, h: 1.12)),
        const SizedBox(height: 10),
        Text(note, style: ts(16.5, color: c.mute)),
        const SizedBox(height: 32),
        ...body,
      ]);
}

class _Hero extends StatelessWidget {
  _Hero();
  static const order = [Meal.kahvalti, Meal.ogle, null, Meal.aksam, Meal.ara];
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, b) {
        final top = MediaQuery.paddingOf(context).top;
        return Stack(children: [
          Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: const Alignment(0, .1),
              colors: [c.dark ? const Color(0xFF1D2C80) : const Color(0xFFBFC7FC), c.bg])))),
          SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: b.maxHeight),
              child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Padding(padding: EdgeInsets.only(top: top + 22, bottom: 24), child: const LogoShape.word(height: 34)),
                SizedBox(
                  height: (b.maxHeight - top - 330).clamp(220, 400),
                  child: Ribbon(
                    count: 5, initial: 2, auto: const Duration(milliseconds: 2800),
                    label: (i) => order[i]?.label ?? 'habire',
                    builder: (i, p) {
                      final m = order[i], art = m == null ? null : artFor(m);
                      return ColoredBox(
                        color: c.dark ? const Color(0xFF101C58) : navy,
                        child: m == null
                            ? LayoutBuilder(builder: (_, x) => Center(child: LiquidH(size: (x.maxHeight * .8).clamp(0, x.maxWidth * .8), level: .7, tilt: Offset(p.clamp(-1, 1), 0))))
                            : art == null ? null : Image.asset(art, fit: BoxFit.cover, alignment: const Alignment(0, .6), excludeFromSemantics: true),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(28, 28, 28, 14),
                  child: Column(children: [
                    Text('Ye, yaz,\ngerisini bana bırak.', textAlign: TextAlign.center, style: ts(34, w: 800, h: 1.14)),
                    const SizedBox(height: 12),
                    Text('Kalorini sayar, haftanı dengeler, çikolatayı da konuşuruz.', textAlign: TextAlign.center, style: ts(17, color: c.mute, h: 1.4)),
                  ]),
                ),
              ]),
            ),
          ),
        ]);
      });
}

class _Body extends StatelessWidget {
  _Body();
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final p = store.profile;
          void set(Profile n) => store.change(() => store.profile = n);
          final low = (18.5 * p.height * p.height / 10000 * 2).ceil() / 2;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _measure('Boy', '${p.height.round()}', 'cm', Ruler(value: p.height, step: 1, major: 10, min: 130, max: 220, label: n0, onChanged: (v) => set(p.copy(height: v)))),
            _measure(store.weights.isEmpty ? 'Şu anki kilon' : 'Başlangıç kilon', n1(p.startWeight), 'kg', Ruler(value: p.startWeight, step: .5, major: 10, min: 40, max: 200, label: n0,
                onChanged: (v) => set(p.copy(startWeight: v, goalWeight: p.goalWeight > v ? v : p.goalWeight)))),
            _measure('Hedefin', n1(p.goalWeight), 'kg', Ruler(value: p.goalWeight, step: .5, major: 10, min: low, max: p.startWeight < low ? low : p.startWeight, label: n0, onChanged: (v) => set(p.copy(goalWeight: v)))),
            Row(children: [
              Expanded(child: Tag('Erkek', bg: c.card, on: p.male, onTap: () => set(p.copy(male: true)))),
              const SizedBox(width: 8),
              Expanded(child: Tag('Kadın', bg: c.card, on: !p.male, onTap: () => set(p.copy(male: false)))),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: Tag('${p.birth.day}.${p.birth.month}.${p.birth.year}', bg: c.card, onTap: () async {
                  final d = await showDatePicker(context: context, helpText: 'Doğum tarihin', initialDate: p.birth, firstDate: DateTime(1930), lastDate: addDays(store.now(), -365 * 18));
                  if (d != null) set(store.profile.copy(birth: d));
                }),
              ),
            ]),
          ]);
        },
      );

  Widget _measure(String l, String v, String u, Widget ruler) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Expanded(child: Text(l, style: ts(17, w: 700))),
            Text(v, style: ts(32, w: 800, h: 1.1)),
            Text(' $u', style: ts(16, w: 650, color: c.mute)),
          ]),
          const SizedBox(height: 4),
          ruler,
        ]),
      );
}

class _Tempo extends StatelessWidget {
  _Tempo();
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (_, __) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Text(n0(store.target), style: ts(68, w: 800, h: 1, ls: -4)),
            const SizedBox(width: 8),
            Text('kcal / gün', style: ts(18, w: 700, color: c.mute)),
          ]),
          const SizedBox(height: 28),
          Text('Günlük açık', style: ts(17, w: 700)),
          const SizedBox(height: 10),
          DeficitPicker(),
          const SizedBox(height: 26),
          SizedBox(height: 200, child: WeightChart()),
        ]),
      );
}

class _Weigh extends StatelessWidget {
  _Weigh();
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: store, builder: (_, __) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        WeighPicker(),
        const SizedBox(height: 24),
        Text(switch (store.daysToWeigh) {
          0 => 'İlk tartın bugün.',
          1 => 'İlk tartın yarın.',
          final d => 'İlk tartın ${DateFormat('d MMMM EEEE', 'tr').format(addDays(store.now(), d))}, $d gün sonra.',
        }, style: ts(17, w: 700)),
      ]));
}

