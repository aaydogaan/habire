import 'dart:async';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../core/calorie.dart';
import '../core/food.dart';
import '../core/food_index.dart';
import '../core/gemini.dart';
import '../core/store.dart';
import '../core/report.dart';
import 'liquid_h.dart';
import 'mood.dart';
import 'photos.dart';
import 'quantity.dart';
import 'scan.dart';
import 'theme.dart';
import 'voice.dart';

/// Kaydedilenler ve gösterilecek tek cümle.
typedef Logged = ({List<Entry> entries, String message, (DateTime, Meal)? photo});

Future<void> openComposer(BuildContext context, {bool ask = false, Meal? meal, DateTime? day, Portion? start}) async {
  final r = await sheet<Logged>(context, Composer(ask: ask, meal: meal, day: day, start: start), tall: true);
  if (r != null && context.mounted) {
    toast(context, r.message, undo: r.entries.isEmpty ? null : () {
      store.removeAll(r.entries);
      if (r.photo case (final d, final m)) store.removePhoto(d, m);
    });
  }
}

class Composer extends StatefulWidget {
  final bool ask;
  final Meal? meal;
  final DateTime? day;
  final Portion? start;
  const Composer({super.key, this.ask = false, this.meal, this.day, this.start});
  @override
  State<Composer> createState() => _ComposerState();
}

class _ComposerState extends State<Composer> {
  final input = TextEditingController();
  final focus = FocusNode();
  late Meal meal = widget.meal ?? Meal.at(store.now().hour);
  late final DateTime day = widget.day ?? store.now();
  late final usuals = store.suggestions(meal);

  final tray = <(int, Portion)>[]; // kimlik, porsiyon
  int seq = 0;
  int? open;
  bool choosingMeal = false;
  Verdict? verdict;
  String? aiLine;

  // Çevrimiçi arama
  Timer? debounce;
  String onlineFor = '';
  List<Food> online = [];
  bool searching = false, thinking = false;
  String? notice;
  String? manualFor;
  final manual = TextEditingController();
  Uint8List? photo;

  // Sesli ekleme: söylenen, yazılmış gibi aynı satıra düşer.
  final voice = Voice();
  void _heard() {
    if (mounted) setState(() => notice = voice.error);
  }
  Future<void> _speak() async {
    focus.unfocus();
    final kept = input.text.trim();
    await voice.toggle((t) {
      if (mounted && t.isNotEmpty) _setText(kept.isEmpty ? t : '$kept, $t');
    });
  }

  late MealMood mood = store.mood(day, meal);

  @override
  void initState() {
    super.initState();
    voice.addListener(_heard);
    input.addListener(_typed);
    if (widget.start != null) tray.add((seq++, widget.start!.copy()));
  }

  @override
  void dispose() {
    debounce?.cancel();
    voice.dispose();
    input.dispose();
    manual.dispose();
    focus.dispose();
    super.dispose();
  }

  List<Segment> get segments => store.index.parse(input.text, last: store.lastPortion);
  String _before = '';
  void _typed() {
    if (input.text == _before) return;
    _before = input.text;
    debounce?.cancel();
    final last = segments.lastOrNull;
    setState(() {
      open = null;
      notice = null;
      manualFor = null;
      if (last == null || last.query != onlineFor) {
        online = [];
        onlineFor = '';
        searching = false;
      }
    });
    if (last != null && last.query.length >= 3 && _local(last).length < 3) {
      debounce = Timer(const Duration(milliseconds: 450), () => _searchOnline(last.query));
    }
  }

  List<Food> _local(Segment s) => [for (final (f, _) in store.index.search(s.query, boost: store.habit)) f];

  Future<void> _searchOnline(String q) async {
    setState(() {
      searching = true;
      onlineFor = q;
    });
    List<Food> r = [];
    try {
      r = await store.off.search(q);
    } catch (_) {
      // Bağlantı yoksa yerel sonuçlar ve elle giriş yeterli.
    }
    if (!mounted || onlineFor != q) return;
    setState(() {
      online = r;
      searching = false;
    });
  }

  void _put(Portion p) {
    HapticFeedback.lightImpact();
    tray.add((seq++, p));
  }

  void _setText(String t) {
    input.value = TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
  }

  /// Anlaşılan parçaları listeye alır, anlaşılmayanı yazıda bırakır.
  void _commit({bool guess = false}) {
    final rest = <String>[];
    setState(() {
      for (final s in segments) {
        if (s.portions.isNotEmpty) {
          s.portions.forEach(_put);
        } else if (s.query.isNotEmpty) {
          final hits = guess ? store.index.search(s.query, limit: 2) : const <(Food, double)>[];
          // Güçlü eşleşme ya da rakibi olmayan yazım hatası kabul edilir.
          final sure = hits.isNotEmpty && (hits.first.$2 >= 50 || (hits.first.$2 >= 34 && (hits.length == 1 || hits.first.$2 - hits[1].$2 >= 3)));
          sure ? _put(s.apply(hits.first.$1)) : rest.add(s.raw);
        }
      }
    });
    _setText(rest.join(', '));
  }

  /// Öneriye dokununca son parça listeye geçer, yazmaya devam edilir.
  void _pick(Food f) {
    final all = segments;
    final last = all.last;
    setState(() {
      for (final s in all.take(all.length - 1)) {
        s.portions.forEach(_put);
      }
      final p = last.apply(f);
      _put(p);
      if (p.unsure) open = tray.last.$1;
    });
    _setText([for (final s in all.take(all.length - 1)) if (s.unknown) s.raw].join(', '));
    if (open != null) focus.unfocus();
  }

  void _toggle(int id) {
    focus.unfocus();
    setState(() => open = open == id ? null : id);
  }

  List<Portion> get items => [for (final (_, p) in tray) p, for (final s in segments) ...s.portions];
  double get total => items.fold(0, (a, p) => a + p.kcal);

  Future<void> _estimate(Segment s) async {
    setState(() {
      thinking = true;
      notice = null;
    });
    try {
      final l = await store.gemini.estimate(await Gemini.readKey() ?? '', s.raw);
      if (!mounted) return;
      setState(() => l.forEach(_put));
      _setText([for (final x in segments) if (x.raw != s.raw) x.raw].join(', '));
    } on GeminiError catch (e) {
      if (mounted) setState(() => notice = e.message);
    } finally {
      if (mounted) setState(() => thinking = false);
    }
  }

  void _saveManual(Segment s) {
    final v = double.tryParse(manual.text.replaceAll(',', '.'));
    if (v == null || v <= 0 || v > 5000) {
      setState(() => notice = '1 ile 5000 arasında bir kalori yaz.');
      return;
    }
    final name = s.query.isEmpty ? s.raw : s.raw.replaceFirst(RegExp(r'^[\d.,½¼\s]+'), '');
    // Porsiyon 100 g sayılır, böylece kcal doğrudan porsiyonun kalorisi olur.
    final f = Food(id: 'ben-${s.query.replaceAll(' ', '-')}', name: name[0].toUpperCase() + name.substring(1),
        source: 'ben', aliases: [s.query], kcal: v, units: const [('porsiyon', 100)]);
    store.learn(f);
    manual.clear();
    setState(() {
      manualFor = null;
      _put(Portion(f, 1, 'porsiyon'));
    });
    _setText([for (final x in segments) if (x.raw != s.raw) x.raw].join(', '));
  }

  Future<void> _photo() async {
    focus.unfocus();
    final src = await sheet<ImageSource>(context, Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Tabağını göster', style: ts(24, w: 800)),
      const SizedBox(height: 6),
      Text(store.hasKey ? 'Gemini içindekileri ve porsiyonu tahmin eder, sen düzeltirsin.'
          : 'Fotoğraf öğün kartına eklenir. İçindekileri tanıması için Ayarlar\'dan Gemini\'yi bağla.',
          style: ts(15, color: c.mute)),
      const SizedBox(height: 18),
      Btn('Fotoğraf çek', onTap: () => Navigator.pop(context, ImageSource.camera)),
      const SizedBox(height: 10),
      Btn('Galeriden seç', primary: false, onTap: () => Navigator.pop(context, ImageSource.gallery)),
    ]));
    if (src == null) return;
    try {
      final x = await ImagePicker().pickImage(source: src, maxWidth: 1100, maxHeight: 1100, imageQuality: 78);
      if (x == null) return;
      final b = await x.readAsBytes();
      if (!mounted) return;
      setState(() => photo = b);
      if (!store.hasKey) return;
      setState(() {
        thinking = true;
        notice = null;
      });
      final l = await store.gemini.fromPhoto(await Gemini.readKey() ?? '', b);
      if (!mounted) return;
      setState(() {
        for (final p in l) {
          // Tabloda varsa besin değeri oradan, gram fotoğraftan.
          final known = store.index.exact(p.food.name);
          _put(known == null ? p : Portion(known, p.grams, gramUnit));
        }
      });
    } on GeminiError catch (e) {
      if (mounted) setState(() => notice = e.message);
    } on PlatformException {
      if (mounted) setState(() => notice = 'Kamera ya da galeri izni kapalı. Ayarlar\'dan açabilirsin.');
    } finally {
      if (mounted) setState(() => thinking = false);
    }
  }

  Future<void> _scan() async {
    focus.unfocus();
    final f = await Navigator.of(context, rootNavigator: true)
        .push<Food>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const ScanPage()));
    if (f == null || !mounted) return;
    setState(() {
      _put(store.usual(f));
      open = tray.last.$1;
    });
  }

  void _save({bool half = false}) {
    _commit();
    if (input.text.trim().isNotEmpty) {
      setState(() {
        verdict = null;
        notice = 'Bunu anlamadım: ${input.text.trim()}. Aşağıdan seç, kalorisini yaz ya da sil.';
      });
      return;
    }
    final l = [for (final (_, p) in tray) half ? p.copy(qty: p.qty / 2) : p];
    if (l.isEmpty) return;
    HapticFeedback.mediumImpact();
    final added = store.add(l, meal: meal, day: day, remember: !half);
    final fresh = photo != null && !store.photos.contains(Store.photoKey(day, meal));
    if (photo != null) {
      rememberPhoto(day, meal, photo!);
      store.setPhoto(day, meal, photo!);
    }
    if (!mood.isEmpty) store.setMood(day, meal, mood);
    final left = store.leftOn(day);
    Navigator.pop<Logged>(context, (entries: added, photo: fresh ? (day, meal) : null, message: left >= 0
        ? 'Yazıldı. ${n0(left)} kcal kaldı.'
        : 'Yazıldı. ${n0(-left)} kcal fazlası haftaya yayıldı.'));
  }

  Future<void> _decide() async {
    focus.unfocus();
    final v = decide(kcal: total, treat: items.any((p) => p.food.treat), left: store.left,
        treatsThisWeek: store.treatsThisWeek, treatLimit: store.treatLimit);
    setState(() {
      verdict = v;
      aiLine = null;
    });
    if (!store.hasKey || store.aiLeft <= 0) return;
    try {
      final (a, b) = _answer(v);
      final line = await store.gemini.comment(await Gemini.readKey() ?? '',
          'Yiyecek: ${items.map((p) => p.food.name).join(', ')} (${total.round()} kcal). Bugün kalan: '
          '${store.left.round()} kcal. Bu hafta yenen tatlı: ${store.treatsThisWeek}/${store.treatLimit}. Karar: $a Gerekçe: $b');
      if (mounted && verdict == v) setState(() => aiLine = line);
    } catch (_) {
      // Yerel gerekçe zaten ekranda.
    }
  }

  (String, String) _answer(Verdict v) {
    final treat = items.any((p) => p.food.treat);
    return switch (v) {
      Verdict.ye when treat => ('Ye.', store.treatsThisWeek + 1 >= store.treatLimit ? 'Bu haftanın tatlısı bu, iyi seç.' : 'Yerin var, bir tatlı hakkın daha duruyor.'),
      Verdict.ye => ('Ye tabii.', 'Bütçeye rahat sığıyor. Afiyet olsun.'),
      Verdict.yarim => ('Yarısını ye.', 'Tamamı sığmıyor, yarısı sığıyor. Kalanını görmeyeceğin bir yere koy.'),
      Verdict.acsan => ('Açsan ye.', 'Bugünü biraz geçer, farkı haftaya yayarım. Aç yatmak plan değil.'),
      Verdict.dur when store.treatsThisWeek >= store.treatLimit =>
        ('Bu hafta olmaz.', 'Tatlı hakkını kullandın. Pazartesi yenilenir, çikolata o zamana kadar bozulmaz.'),
      Verdict.dur => ('Bugün değil.', 'Bugünün bütçesi doldu. Yarın yer açarız.'),
    };
  }

  @override
  Widget build(BuildContext context) => Material(
        color: c.card,
        child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: verdict != null ? _verdict(context) : Column(children: [
            _top(),
            Expanded(child: _list()),
            _bottom(context),
          ]),
        ),
      );

  Widget _top() => Padding(
        padding: const EdgeInsets.fromLTRB(22, 14, 22, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Press(
              onTap: () => setState(() => choosingMeal = !choosingMeal),
              label: 'Öğün: ${meal.label}, değiştir',
              child: ExcludeSemantics(
                child: SizedBox(height: 44, child: Row(children: [
                  Text(meal.label, style: ts(16, w: 750, color: c.accent)),
                  Icon(choosingMeal ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: c.accent, size: 20),
                  if (dayKey(day) != dayKey(store.now())) Text('  ${dayName(day)}', style: ts(15, color: c.mute)),
                ])),
              ),
            ),
            const Spacer(),
            ListenableBuilder(listenable: voice, builder: (_, __) => IconBtn(voice.listening ? CupertinoIcons.stop_fill : CupertinoIcons.mic, voice.listening ? 'Dinlemeyi bitir' : 'Söyleyerek ekle',
                size: 44, bg: voice.listening ? c.solid : null, fg: voice.listening ? c.onSolid : null, onTap: _speak)),
            const SizedBox(width: 8),
            IconBtn(CupertinoIcons.barcode_viewfinder, 'Barkod okut', onTap: _scan, size: 44),
            const SizedBox(width: 8),
            IconBtn(CupertinoIcons.camera, 'Fotoğrafla ekle', onTap: _photo, size: 44),
            const SizedBox(width: 8),
            IconBtn(Icons.close_rounded, 'Kapat', onTap: () => Navigator.pop(context), size: 44),
          ]),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            alignment: Alignment.topLeft,
            child: !choosingMeal ? const SizedBox(width: double.infinity) : Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(spacing: 6, runSpacing: 6, children: [
                for (final m in Meal.values)
                  Tag(m.label, on: m == meal, onTap: () => setState(() {
                    meal = m;
                    mood = store.mood(day, m);
                    choosingMeal = false;
                  })),
              ]),
            ),
          ),
          const SizedBox(height: 6),
          Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            Expanded(
              child: TextField(
                controller: input,
                focusNode: focus,
                autofocus: widget.start == null,
                minLines: 1,
                maxLines: 2,
                keyboardType: TextInputType.text,
                textInputAction: TextInputAction.done,
                onEditingComplete: () {
                  if (input.text.isEmpty) focus.unfocus();
                  _commit(guess: true);
                },
                onTap: () => setState(() => open = null),
                cursorColor: c.accent,
                cursorWidth: 3,
                style: ts(input.text.length > 24 ? 21 : 26, w: 700, h: 1.25),
                decoration: InputDecoration(
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                    hintText: voice.listening ? 'Dinliyorum' : (widget.ask ? 'Aklındaki ne?' : 'Ne yedin?'),
                    hintStyle: ts(26, w: 700, h: 1.25, color: c.mute)),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          Container(height: 1, color: c.line),
        ]),
      );

  Widget _list() {
    final segs = segments;
    final last = segs.lastOrNull;
    final parsed = [for (final s in segs) ...s.portions];
    // Son parça tam anlaşıldıysa öneriler alternatif olarak kısa kalır.
    final options = last == null || last.query.length < 2 ? const <Food>[]
        : _local(last).where((f) => !last.portions.any((p) => p.food.id == f.id)).take(last.unknown ? 7 : 4).toList();
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(22, 8, 22, 20),
      children: [
        if (photo != null)
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 6),
            child: ClipRRect(borderRadius: BorderRadius.circular(24),
                child: Image.memory(photo!, height: 150, fit: BoxFit.cover, semanticLabel: 'Öğün fotoğrafı')),
          ),
        if (thinking)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Row(children: [
              const LiquidH(size: 34, level: .6),
              const SizedBox(width: 12),
              Text('Gemini bakıyor', style: ts(16, w: 600, color: c.mute)),
            ]),
          ),
        if (notice != null)
          Padding(padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(notice!, style: ts(15, w: 650, color: c.dark ? const Color(0xFFFFB3AE) : const Color(0xFFB3261E)))),
        for (final (id, p) in tray)
          Dismissible(
            key: ValueKey(id),
            direction: DismissDirection.endToStart,
            background: _swipe,
            onDismissed: (_) => setState(() => tray.removeWhere((e) => e.$1 == id)),
            child: FoodRow(
              portion: p, open: open == id, onToggle: () => _toggle(id),
              onChanged: (n) => setState(() {
                final i = tray.indexWhere((e) => e.$1 == id);
                if (i >= 0) tray[i] = (id, n);
              }),
              onDelete: () => setState(() => tray.removeWhere((e) => e.$1 == id)),
            ),
          ),
        for (final (i, p) in parsed.indexed)
          FoodRow(
            portion: p, open: false,
            // Yazıdan gelen satır dokununca listeye geçer ve paneli açılır.
            onToggle: () {
              final base = tray.length;
              _commit();
              if (base + i < tray.length) _toggle(tray[base + i].$1);
            },
            onChanged: (_) {}, onDelete: () {},
          ),
        for (final s in segs) if (s.unknown) _unknown(s),
        if (options.isNotEmpty && last!.unknown) ...[
          _head('Bunlardan biri mi?'),
          for (final f in options) _option(last.apply(f), () => _pick(f)),
        ],
        if (options.isNotEmpty && !last!.unknown)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: SizedBox(
              height: 44,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                Center(child: Text('Yoksa  ', style: ts(14.5, w: 600, color: c.mute))),
                for (final f in options)
                  Padding(padding: const EdgeInsets.only(right: 6), child: Tag(f.name, onTap: () => _pick(f))),
              ]),
            ),
          ),
        if (last != null && last.query.length >= 2 && (online.isNotEmpty || searching)) ...[
          _head(searching ? 'Paketli ürünlerde aranıyor' : 'Paketli ürünler'),
          for (final f in online) _option(last.apply(f), () => _pick(f)),
        ],
        if (input.text.isEmpty && tray.isEmpty) ..._empty(),
        if (!widget.ask && items.isNotEmpty && last?.unknown != true)
          MoodPicker(key: ValueKey(meal), value: mood, onChanged: (x) => setState(() => mood = x)),
      ],
    );
  }

  Widget get _swipe => Container(alignment: Alignment.centerRight,
      child: Text('Sil', style: ts(15, w: 700, color: c.dark ? const Color(0xFFFFB3AE) : const Color(0xFFB3261E))));

  Widget _head(String t) => Padding(padding: const EdgeInsets.only(top: 18, bottom: 4), child: Text(t, style: ts(14, w: 650, color: c.mute)));

  Widget _option(Portion p, VoidCallback f) => Press(
        onTap: f,
        label: '${p.food.name}, ${amountText(p)}, ${n0(p.kcal)} kalori, ekle',
        child: ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.food.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(16.5, w: 650, h: 1.3)),
                  Text('${amountText(p)}, ${n0(p.kcal)} kcal', style: ts(14, color: c.mute)),
                ]),
              ),
              Icon(Icons.add_rounded, color: c.accent, size: 25),
            ]),
          ),
        ),
      );

  Widget _unknown(Segment s) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: manualFor == s.raw
            ? Row(children: [
                Expanded(child: TextField(controller: manual, autofocus: true, style: ts(17, w: 650),
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onSubmitted: (_) => _saveManual(s), decoration: field('Porsiyonu kaç kalori?', suffix: 'kcal'))),
                const SizedBox(width: 8),
                Tag('Ekle', on: true, onTap: () => _saveManual(s)),
              ])
            : Wrap(spacing: 8, runSpacing: 8, children: [
                if (store.hasKey) Tag('"${s.raw}" için tahmin iste', on: true, onTap: thinking ? null : () => _estimate(s)),
                Tag('Kalorisini kendim yazayım', onTap: () => setState(() => manualFor = s.raw)),
              ]),
      );

  List<Widget> _empty() {
    if (widget.ask) {
      final l = store.fits(store.left);
      return [
        Padding(padding: const EdgeInsets.only(top: 12),
            child: Text(store.left > 0 ? 'Bugün ${n0(store.left)} kcal yerin var.' : 'Bugünün bütçesi doldu, ama açsan yine konuşalım.',
                style: ts(16, w: 600))),
        if (l.isNotEmpty) _head('Kalana sığanlar'),
        for (final p in l) _option(p, () => setState(() => _put(p))),
      ];
    }
    final r = store.repeatable(meal, day);
    return [
      if (r != null)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Press(
            onTap: () {
              for (final e in r.$2) {
                _put(e.portion.copy());
              }
              _save();
            },
            child: Container(
              padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
              decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(24)),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${daysBetween(r.$1, day) == 1 ? 'Dünkü' : DateFormat2.day(r.$1)} ${meal.label.toLowerCase()}', style: ts(16, w: 750)),
                    Text(r.$2.map((e) => e.food.name).join(', '), maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(14, color: c.mute)),
                  ]),
                ),
                const SizedBox(width: 10),
                Text('Aynısını ekle', style: ts(15, w: 750, color: c.accent)),
              ]),
            ),
          ),
        ),
      _head(store.entries.isEmpty ? 'Tek dokunuşla ekle' : 'Bu öğünde genelde'),
      for (final p in usuals) _option(p, () => setState(() => _put(p))),
    ];
  }

  Widget _bottom(BuildContext context) {
    final has = items.isNotEmpty;
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    final today = dayKey(day) == dayKey(store.now());
    final cap = store.allowance(day), after = store.leftOn(day) - total;
    final save = Btn('Ekle', height: typing ? 48 : 56, onTap: _save, primary: !widget.ask);
    final ask = Btn('Yesem mi?', height: typing ? 48 : 56, onTap: _decide, primary: widget.ask);
    // Sıvı, sen yazarken ineceği yeri gösterir.
    final sum = Row(children: [
      LiquidH(size: typing ? 40 : 46, from: cap <= 0 ? 0 : store.leftOn(day) / cap, level: cap <= 0 ? 0 : (after / cap).clamp(0, 1)),
      const SizedBox(width: 10),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text('${n0(total)} kcal', maxLines: 1, style: ts(20, w: 800, h: 1.15)),
          Text(after >= 0 ? '${n0(store.leftOn(day).round() - total.round())} kcal kalır' : '${n0(total.round() - store.leftOn(day).round())} kcal geçer', maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14, w: 600, h: 1.25, color: c.mute)),
        ]),
      ),
      if (typing) SizedBox(width: 132, child: widget.ask ? ask : save),
    ]);
    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: !has ? const SizedBox(width: double.infinity) : Container(
        padding: EdgeInsets.fromLTRB(22, 10, 22, 10 + (typing ? 0 : MediaQuery.paddingOf(context).bottom)),
        decoration: BoxDecoration(color: c.card, border: Border(top: BorderSide(color: c.line))),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          sum,
          if (!typing) ...[
            const SizedBox(height: 10),
            Row(children: [
              if (today) ...[Expanded(child: widget.ask ? save : ask), const SizedBox(width: 10)],
              Expanded(child: widget.ask ? ask : save),
            ]),
          ],
        ]),
      ),
    );
  }

  Widget _verdict(BuildContext context) {
    final v = verdict!;
    final (a, b) = _answer(v);
    final cap = store.allowance(store.now());
    final eats = v == Verdict.yarim ? total / 2 : total;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            IconBtn(Icons.arrow_back_rounded, 'Geri', size: 44, onTap: () => setState(() => verdict = null)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${n0(total)} kcal', style: ts(20, w: 800, h: 1.2)),
                Text(items.map((p) => p.food.name).join(', '), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14.5, w: 600, color: c.mute)),
              ]),
            ),
          ]),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                child: Column(children: [
                  // Seviye, yedikten sonraki hali gösterir.
                  LiquidH(size: 210, from: cap <= 0 ? 0 : store.left / cap, level: cap <= 0 ? 0 : ((store.left - eats) / cap).clamp(0, 1)),
                  const SizedBox(height: 26),
                  Text(a, textAlign: TextAlign.center, style: ts(44, w: 800, h: 1.08)),
                  const SizedBox(height: 14),
                  Text('${n0(store.left)} − ${n0(eats)} = ${n0(store.left.round() - eats.round())} kcal', style: ts(18, w: 750, color: c.accent)),
                  const SizedBox(height: 12),
                  AnimatedSwitcher(duration: const Duration(milliseconds: 250),
                      child: Text(aiLine ?? b, key: ValueKey(aiLine), textAlign: TextAlign.center, style: ts(17, color: c.mute, h: 1.45))),
                ]),
              ),
            ),
          ),
          Row(children: [
            for (final (k, w) in [
              Btn(v == Verdict.yarim ? 'Yarısını yedim' : 'Yedim, yaz', primary: v != Verdict.dur, onTap: () => _save(half: v == Verdict.yarim)),
              Btn('Vazgeçtim', primary: v == Verdict.dur, onTap: () {
                store.skip();
                Navigator.pop<Logged>(context, (entries: const [], message: 'Tamam. ${n0(total)} kcal cebinde kaldı.', photo: null));
              }),
            ].reversedIf(v != Verdict.dur).indexed) ...[if (k > 0) const SizedBox(width: 10), Expanded(child: w)],
          ]),
        ]),
      ),
    );
  }
}

extension<T> on List<T> {
  /// Ana eylem her zaman sağda dursun.
  List<T> reversedIf(bool yes) => yes ? reversed.toList() : this;
}

abstract final class DateFormat2 {
  static const _d = ['Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', 'Cuma', 'Cumartesi', 'Pazar'];
  static String day(DateTime d) => _d[d.weekday - 1];
}
