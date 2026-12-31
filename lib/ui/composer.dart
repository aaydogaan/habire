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
  late List<Portion> usuals = store.suggestions(meal);
  int group = 0; // 0: sık yenenler
  final scroll = ScrollController();
  final top = GlobalKey();

  static const groups = <(String, Set<String>)>[('Sık yediğin', {}), ('Kahvaltılık', {'kahvalti'}), ('Çorba', {'corba'}), ('Et ve tavuk', {'et', 'tavuk'}), ('Balık', {'balik'}),
    ('Pilav, bakliyat', {'pilav', 'bakliyat'}), ('Sebze', {'sebze'}), ('Salata', {'salata'}), ('Ekmek, hamur işi', {'hamur'}), ('Meyve', {'meyve'}),
    ('Süt, yoğurt', {'sut'}), ('Kuruyemiş', {'kuruyemis'}), ('Tatlı', {'tatli'}), ('İçecek', {'icecek'}), ('Dışarıdan', {'fastfood'}), ('Atıştırmalık', {'atistirmalik', 'marka'})];

  final tray = <(int, Portion)>[]; // kimlik, porsiyon
  int seq = 0;
  int? open;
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
    scroll.dispose();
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

  /// Listeden dokunarak ekler; aynısı varsa miktarı artırır. Üste eklenen satır, parmağın altındaki listeyi kaydırmaz.
  void _bump(Portion p, int way) {
    HapticFeedback.lightImpact();
    double h() => (top.currentContext?.findRenderObject() as RenderBox?)?.size.height ?? 0;
    final before = h(), i = tray.lastIndexWhere((e) => e.$2.food.id == p.food.id);
    setState(() {
      open = null;
      if (i < 0) {
        if (way > 0) tray.add((seq++, p.copy()));
        return;
      }
      // Birim panelde değiştirilmiş olabilir; adım yine alışılmış miktar kadardır.
      final now = tray[i].$2, step = p.to(now.unit).qty, q = now.qty + way * step;
      q <= .01 ? tray.removeAt(i) : tray[i] = (tray[i].$1, now.copy(qty: q));
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final d = h() - before;
      if (d == 0 || !scroll.hasClients) return;
      final at = scroll.position;
      at.jumpTo((at.pixels + d).clamp(0, at.maxScrollExtent));
    });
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
            if (MediaQuery.viewInsetsOf(context).bottom == 0 || items.isEmpty)
              Padding(padding: EdgeInsets.only(bottom: items.isEmpty ? 10 + (MediaQuery.viewInsetsOf(context).bottom > 0 ? 0 : MediaQuery.paddingOf(context).bottom) : 8), child: _dock()),
            _bottom(context),
          ]),
        ),
      );

  Widget _top() => Padding(
        padding: const EdgeInsets.fromLTRB(22, 14, 22, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            for (final m in Meal.values)
              Expanded(
                child: Press(
                  onTap: () => setState(() {
                    meal = m;
                    mood = store.mood(day, m);
                    usuals = store.suggestions(m);
                  }),
                  selected: m == meal,
                  label: '${m.label} öğününe',
                  child: ExcludeSemantics(
                    child: SizedBox(
                      height: 44,
                      child: Center(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          height: 38, margin: const EdgeInsets.only(right: 4), padding: const EdgeInsets.symmetric(horizontal: 6), alignment: Alignment.center,
                          decoration: ShapeDecoration(color: m == meal ? c.solid : c.card, shape: const StadiumBorder()),
                          child: FittedBox(fit: BoxFit.scaleDown, child: Text(m.label, maxLines: 1, style: ts(15, w: 700, color: m == meal ? c.onSolid : c.mute))),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            const SizedBox(width: 6),
            IconBtn(Icons.close_rounded, 'Kapat', onTap: () => Navigator.pop(context), size: 44),
          ]),
          if (dayKey(day) != dayKey(store.now())) Padding(padding: const EdgeInsets.only(top: 4), child: Text('${dayName(day)} için yazıyorsun', style: ts(14.5, w: 650, color: c.accent))),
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
    final browsing = input.text.isEmpty;
    return ListView(
      controller: scroll,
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
        Column(key: top, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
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
          if (browsing && tray.isNotEmpty) ..._beside(),
        ]),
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
        if (!widget.ask && items.isNotEmpty && last?.unknown != true)
          MoodPicker(key: ValueKey(meal), value: mood, onChanged: (x) => setState(() => mood = x)),
        if (browsing) ..._empty(),
      ],
    );
  }

  Widget get _swipe => Container(alignment: Alignment.centerRight,
      child: Text('Sil', style: ts(15, w: 700, color: c.dark ? const Color(0xFFFFB3AE) : const Color(0xFFB3261E))));

  Widget _head(String t) => Padding(padding: const EdgeInsets.only(top: 18, bottom: 4), child: Text(t, style: ts(14, w: 650, color: c.mute)));

  Widget _option(Portion p, VoidCallback f, {bool count = false}) {
    final have = count ? tray.where((e) => e.$2.food.id == p.food.id).lastOrNull?.$2 : null;
    return Press(
      onTap: f,
      selected: have != null,
      label: '${p.food.name}, ${amountText(have ?? p)}, ${n0((have ?? p).kcal)} kalori, ${have == null ? 'ekle' : 'artır'}',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(children: [
          Expanded(
            child: ExcludeSemantics(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.food.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(16.5, w: have == null ? 650 : 800, h: 1.3)),
                Text('${amountText(have ?? p)}, ${n0((have ?? p).kcal)} kcal', style: ts(14, w: have == null ? 500 : 700, color: have == null ? c.mute : c.accent)),
              ]),
            ),
          ),
          if (have != null) ...[
            Press(onTap: () => _bump(p, -1), label: '${p.food.name}, azalt',
                child: SizedBox(width: 44, height: 44, child: Center(child: Container(width: 36, height: 36, decoration: BoxDecoration(color: c.sunk, shape: BoxShape.circle), child: Icon(Icons.remove_rounded, size: 20, color: c.ink))))),
            const SizedBox(width: 2),
          ],
          ExcludeSemantics(child: AnimatedContainer(
            duration: const Duration(milliseconds: 180), width: 36, height: 36,
            decoration: BoxDecoration(color: have == null ? c.sunk : c.solid, shape: BoxShape.circle),
            child: Icon(Icons.add_rounded, color: have == null ? c.accent : c.onSolid, size: 21),
          )),
        ]),
      ),
    );
  }

  /// Seçtiklerinin yanında genelde yedikleri.
  List<Widget> _beside() {
    final l = store.pairs({for (final (_, p) in tray) p.food.id});
    return [
      if (l.isNotEmpty) ...[
        _head('Yanında genelde'),
        SizedBox(height: 44, child: ListView(scrollDirection: Axis.horizontal, children: [
          for (final p in l) Padding(padding: const EdgeInsets.only(right: 6), child: Tag('+ ${p.food.name}', onTap: () => setState(() => _put(p)))),
        ])),
        const SizedBox(height: 6),
      ],
    ];
  }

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
        for (final p in l) _option(p, () => _bump(p, 1), count: true),
      ];
    }
    final r = tray.isEmpty ? store.recentMeals(meal, day) : const <(DateTime, List<Entry>)>[];
    final list = group == 0 ? usuals : store.browse(groups[group].$2);
    return [
      if (r.isNotEmpty) ...[
        _head('Aynısını ekle'),
        SizedBox(
          height: 116 * MediaQuery.textScalerOf(context).scale(1),
          child: ListView(scrollDirection: Axis.horizontal, clipBehavior: Clip.none, children: [
            for (final (d, l) in r) _again(d, l),
          ]),
        ),
      ],
      const SizedBox(height: 14),
      SizedBox(
        height: 44,
        child: ListView(scrollDirection: Axis.horizontal, clipBehavior: Clip.none, children: [
          for (final (i, (n, _)) in groups.indexed)
            Padding(padding: const EdgeInsets.only(right: 6), child: Tag(i == 0 && store.entries.isEmpty ? 'Tek dokunuşla' : n, on: group == i, onTap: () {
              focus.unfocus();
              setState(() => group = i);
            })),
        ]),
      ),
      const SizedBox(height: 6),
      for (final p in list) _option(p, () => _bump(p, 1), count: true),
    ];
  }

  /// Daha önce yenmiş bir sofra; tek dokunuşla hepsi yazılır, geri alınabilir.
  Widget _again(DateTime d, List<Entry> l) {
    final n = daysBetween(d, day), when = n == 1 ? 'Dün' : (n < 7 ? DateFormat2.day(d) : '$n gün önce');
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: Press(
        onTap: () {
          for (final e in l) {
            _put(e.portion.copy());
          }
          _save();
        },
        label: '$when: ${l.map((e) => e.food.name).join(', ')}, aynısını ekle',
        child: ExcludeSemantics(
          child: Container(
            width: 226,
            padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
            decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(24)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(when, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14.5, w: 700, color: c.accent))),
                Text('${n0(l.fold<double>(0, (a, e) => a + e.kcal))} kcal', style: ts(14.5, w: 800)),
              ]),
              const SizedBox(height: 5),
              Expanded(child: Text(l.map((e) => e.food.name).join(', '), maxLines: 3, overflow: TextOverflow.ellipsis, style: ts(14.5, w: 600, h: 1.35))),
            ]),
          ),
        ),
      ),
    );
  }

  /// Yazmak dışındaki yollar, başparmağın altında.
  Widget _dock() => Padding(
        padding: const EdgeInsets.fromLTRB(22, 8, 22, 0),
        child: Row(children: [
          for (final (i, (icon, name, label, f)) in [
            (voice.listening ? CupertinoIcons.stop_fill : CupertinoIcons.mic, voice.listening ? 'Bitir' : 'Söyle', voice.listening ? 'Dinlemeyi bitir' : 'Söyleyerek ekle', _speak),
            (CupertinoIcons.camera, 'Fotoğraf', 'Fotoğrafla ekle', _photo),
            (CupertinoIcons.barcode_viewfinder, 'Barkod', 'Barkod okut', _scan),
          ].indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: Press(
                onTap: f, label: label,
                child: ExcludeSemantics(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    height: 48, padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: ShapeDecoration(color: i == 0 && voice.listening ? c.solid : c.sunk, shape: const StadiumBorder()),
                    child: FittedBox(fit: BoxFit.scaleDown, child: Row(children: [
                      Icon(icon, size: 21, color: i == 0 && voice.listening ? c.onSolid : c.ink),
                      const SizedBox(width: 7),
                      Text(name, style: ts(15, w: 700, color: i == 0 && voice.listening ? c.onSolid : c.ink)),
                    ])),
                  ),
                ),
              ),
            ),
          ],
        ]),
      );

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
          FittedBox(fit: BoxFit.scaleDown, child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Text('${n0(total)} kcal', maxLines: 1, style: ts(20, w: 800, h: 1.15)),
            Text('   ${n0(items.fold(0.0, (a, p) => a + p.protein))} g protein', maxLines: 1, style: ts(15, w: 700, h: 1.15, color: c.accent)),
          ])),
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
