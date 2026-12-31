import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'calorie.dart';
import 'food.dart';
import 'food_index.dart';
import 'habits.dart';
import 'gemini.dart';
import 'online.dart';
import 'photo_store.dart';
import 'reminders.dart';
import 'report.dart';
import 'steps.dart';

enum Meal {
  kahvalti('Kahvaltı'), ogle('Öğle'), aksam('Akşam'), ara('Ara öğün');

  final String label;
  const Meal(this.label);
  static Meal at(int h) => h >= 5 && h < 11 ? kahvalti : (h >= 11 && h < 16 ? ogle : (h >= 17 && h < 23 ? aksam : ara));
}

enum Pose {
  on('Önden'), yan('Yandan'), arka('Arkadan');

  final String label;
  const Pose(this.label);
}

class Entry {
  final String id;
  final DateTime at;
  final Meal meal;
  final Portion portion;
  const Entry(this.id, this.at, this.meal, this.portion);
  Food get food => portion.food;
  double get kcal => portion.kcal;
  Entry copy({Portion? portion, Meal? meal}) => Entry(id, at, meal ?? this.meal, portion ?? this.portion);

  Map<String, dynamic> toJson() => {'i': id, 'd': at.toIso8601String(), 'm': meal.name, 'f': food.toJson(),
        'q': portion.qty, 'u': portion.unit};
  factory Entry.fromJson(Map<String, dynamic> j) {
    final at = DateTime.parse(j['d']);
    if (j['f'] == null) {
      // İlk sürümün kaydı: toplam kalori ve gram.
      final g = max(1.0, (j['g'] as num).toDouble());
      double per(String k) => (j[k] as num).toDouble() * 100 / g;
      return Entry(j['i'], at, Meal.at(at.hour), Portion(Food(id: 'eski-${fold(j['n'])}', name: j['n'],
          aliases: [fold(j['n'])], kcal: per('k'), protein: per('p'), treat: j['t'] == true,
          source: j['e'] == true ? 'ai' : 'recipe'), g, gramUnit));
    }
    return Entry(j['i'], at, Meal.values.byName(j['m']),
        Portion(Food.fromJson(j['f']), (j['q'] as num).toDouble(), j['u']));
  }
}

class Store extends ChangeNotifier {
  Store({DateTime Function()? clock, List<Food>? foods, OpenFoodFacts? off})
      : now = clock ?? DateTime.now, off = off ?? OpenFoodFacts() {
    if (foods != null) base = foods;
    _reindex();
  }
  final DateTime Function() now;
  final OpenFoodFacts off;

  List<Food> base = [];
  late FoodIndex index;
  void _reindex() => index = FoodIndex([...base, ...learned]);

  Profile profile = Profile(birth: DateTime(1999, 11, 6), male: true, height: 170, startWeight: 83, goalWeight: 76);
  bool started = false;
  List<Entry> entries = [];
  Map<String, double> weights = {};
  List<Food> learned = [];
  Map<String, (double, String)> lastUse = {};
  List<String> skips = [];
  Set<String> photos = {};
  /// Bu telefondan buluta gitmeyi ve buluttan silinmeyi bekleyen fotoğraflar.
  Set<String> photosUp = {}, photosGone = {};
  final photoEdits = <String, int>{};
  int treatLimit = 1;
  double adjustment = 0;
  String startedAt = ''; // ilk gün, yyyy-aa-gg
  List<int> weighDays = [1]; // 1 pazartesi ... 7 pazar
  int weighMinute = 8 * 60; // gece yarısından beri dakika
  bool remind = false;
  Map<String, double> budgets = {}; // o gün geçerli olan pay; hedef sonradan değişse de geçmiş değişmez
  Map<String, int> stepsBy = {}, sleepBy = {}, water = {}; // gün -> adım, dakika, ml
  Map<String, double> kmBy = {}; // Sağlık'ın ölçtüğü yol
  int waterGoal = 2000;
  Map<String, String> weighNotes = {}, dayNotes = {};
  Map<String, MealMood> moods = {}; // gün_öğün
  Map<String, Map<String, double>> measures = {}; // gün -> bel, göğüs, kalça, kol (cm)
  List<Habit> habits = [...defaultHabits];
  Map<String, List<String>> habitLog = {};
  bool photoRemind = false;
  bool askOk = false; // kayıt özetinin yapay zekâya gitmesine izin verildi

  bool hasKey = false;
  int aiDailyCap = 20, aiCalls = 0, aiIn = 0, aiOut = 0;
  String aiDay = '', aiMonth = '';

  late Gemini gemini = Gemini(onUsage: _onUsage, takeCall: _takeCall);
  SharedPreferences? _prefs;

  Future<void> load() async {
    if (base.isEmpty) {
      final j = jsonDecode(await rootBundle.loadString('assets/foods.json'));
      base = [for (final f in j['foods']) Food.fromJson(f)];
    }
    _prefs = await SharedPreferences.getInstance();
    final raw = _prefs!.getString('habire');
    if (raw != null) {
      try {
        final j = jsonDecode(raw);
        _read(j);
        // Fotoğraf eşitlemesinden önceki sürüm: eldeki bütün fotoğraflar gönderilecek.
        final up = (j['cloud'] as Map?)?['up'] as List?;
        photosUp = up == null ? {...photos} : Set<String>.from(up);
        photosGone = Set<String>.from((j['cloud'] as Map?)?['gone'] ?? const []);
        if (j['cloud'] case final Map m) {
          cloudRev = m['rev'];
          cloudDirty = m['dirty'];
          cloudUser = m['user'];
          writeId = m['id'];
        }
      } catch (e) {
        // Bozuk kaydın üstüne yazmadan önce bir kopyasını sakla.
        await _prefs!.setString('habire_bozuk', raw);
        debugPrint('Kayıt okunamadı: $e');
      }
    }
    _reindex();
    try {
      hasKey = ((await Gemini.readKey()) ?? '').isNotEmpty;
    } catch (_) {}
    notifyListeners();
    refreshSteps();
    checkReminders();
  }

  /// Bu cihazda bildirim izni yok. Kullanıcının "Hatırlat" seçimi ayrı durur ve buluta öyle gider;
  /// izin olmayan bir cihaz ötekilerin hatırlatmasını kapatamaz.
  bool remindBlocked = false;

  /// [ask]: buluttan ya da yedekten açık gelen hatırlatma için bu telefonda izin iste.
  Future<void> checkReminders({bool ask = false}) async {
    if (remind) {
      final ok = ask ? await askPermission() : await hasPermission();
      if (remindBlocked == ok) {
        remindBlocked = !ok;
        notifyListeners();
      }
    }
    syncReminders();
  }

  // Testte değiştirilebilsin diye alan olarak durur.
  Future<bool> Function() askPermission = askReminderPermission, hasPermission = reminderAllowed;

  void _read(Map<String, dynamic> j) {
    // Önce hepsini çöz, sonra ata: yarım kalan bir okuma eldeki veriyi bozmasın.
    final p = Profile.fromJson(j['profile']);
    final e = [for (final e in j['entries']) Entry.fromJson(e)];
    final w = (j['weights'] as Map).map((k, v) => MapEntry(k as String, (v as num).toDouble()));
    final v2 = j['v'] == 2;
    final l = [if (v2) for (final f in j['learned']) Food.fromJson(f)];
    final use = <String, (double, String)>{
      if (v2) for (final x in (j['lastUse'] as Map).entries) x.key: ((x.value[0] as num).toDouble(), x.value[1])
    };
    final on = j['started'] as bool, limit = j['treatLimit'] as int, cap = j['aiDailyCap'] as int;
    final skip = List<String>.from(j['skips'] ?? const []), pics = Set<String>.from(j['photos'] ?? const []);
    final adj = (j['adjustment'] as num).toDouble();
    final (ad, ac, am, ai, ao) = (j['aiDay'] as String, j['aiCalls'] as int, j['aiMonth'] as String, j['aiIn'] as int, j['aiOut'] as int);
    final wd = [for (final x in (j['weighDays'] ?? const [1]) as List) x as int], wh = (j['weighMinute'] ?? ((j['weighHour'] ?? 8) as int) * 60) as int;
    final rem = (j['remind'] ?? false) as bool;
    final bud = ((j['budgets'] ?? const {}) as Map).map((k, v) => MapEntry(k as String, (v as num).toDouble()));
    final days = [for (final x in e) dayKey(x.at), ...w.keys]..sort();
    final first = (j['startedAt'] ?? '') as String;
    Map<String, int> ints(String k) => ((j[k] ?? const {}) as Map).map((a, b) => MapEntry(a as String, (b as num).toInt()));
    Map<String, String> texts(String k) => ((j[k] ?? const {}) as Map).map((a, b) => MapEntry(a as String, b as String));
    final sb = ints('stepsBy'), sl = ints('sleepBy'), wt = ints('water'), wn = texts('weighNotes'), dn = texts('dayNotes');
    final wg = (j['waterGoal'] ?? 2000) as int, pr = (j['photoRemind'] ?? false) as bool;
    final md = ((j['moods'] ?? const {}) as Map).map((a, b) => MapEntry(a as String, MealMood.fromJson(b)));
    final ms = ((j['measures'] ?? const {}) as Map).map((a, b) => MapEntry(a as String, (b as Map).map((x, y) => MapEntry(x as String, (y as num).toDouble()))));
    final hb = j['habits'] == null ? [...defaultHabits] : [for (final h in j['habits']) Habit.fromJson(h)];
    final hl = ((j['habitLog'] ?? const {}) as Map).map((a, b) => MapEntry(a as String, List<String>.from(b)));
    stepsBy = sb;
    kmBy = ((j['kmBy'] ?? const {}) as Map).map((a, b) => MapEntry(a as String, (b as num).toDouble()));
    sleepBy = sl;
    water = wt;
    weighNotes = wn;
    dayNotes = dn;
    waterGoal = wg;
    photoRemind = pr;
    askOk = (j['askOk'] ?? false) == true;
    moods = md;
    measures = ms;
    habits = hb;
    habitLog = hl;
    profile = p;
    weighDays = wd;
    weighMinute = wh;
    remind = rem;
    budgets = bud;
    startedAt = first.isNotEmpty ? first : (days.isEmpty ? dayKey(now()) : days.first);
    entries = e;
    weights = w;
    learned = l;
    lastUse = use;
    started = on;
    skips = skip;
    photos = pics;
    treatLimit = limit;
    adjustment = adj;
    aiDailyCap = cap;
    aiDay = ad;
    aiCalls = ac;
    aiMonth = am;
    aiIn = ai;
    aiOut = ao;
    _days = null;
    // Payı saklanmamış eski günler, o günkü açıkla bir kez dondurulur; yeni hedef geçmişi değiştirmez.
    final today = dayKey(now());
    final old = {for (final x in entries) dayKey(x.at)}.where((k) => k.compareTo(today) < 0 && !budgets.containsKey(k)).toList()..sort();
    if (old.isNotEmpty) {
      profile = p.copy(deficit: (j['profile'] as Map).containsKey('x') ? p.deficit : 500);
      for (final k in old) {
        budgets[k] = _allowance(DateTime.parse(k));
      }
      profile = p;
    }
  }

  Map<String, dynamic> toJson() => {
        'v': 2, 'cloud': {'rev': cloudRev, 'dirty': cloudDirty, 'user': cloudUser, 'id': writeId, 'up': [...photosUp], 'gone': [...photosGone]}, 'profile': profile.toJson(), 'started': started, 'entries': [for (final e in entries) e.toJson()],
        'weights': weights, 'learned': [for (final f in learned) f.toJson()],
        'lastUse': {for (final e in lastUse.entries) e.key: [e.value.$1, e.value.$2]}, 'skips': skips,
        'photos': [...photos], 'stepsBy': stepsBy, 'kmBy': kmBy, 'sleepBy': sleepBy, 'water': water, 'waterGoal': waterGoal, 'weighNotes': weighNotes, 'dayNotes': dayNotes,
        'moods': moods.map((k, v) => MapEntry(k, v.toJson())), 'measures': measures, 'habits': [for (final h in habits) h.toJson()],
        'habitLog': habitLog, 'photoRemind': photoRemind, 'askOk': askOk, 'startedAt': startedAt, 'weighDays': weighDays, 'weighMinute': weighMinute, 'remind': remind, 'budgets': budgets,
        'treatLimit': treatLimit, 'adjustment': adjustment, 'aiDailyCap': aiDailyCap,
        'aiDay': aiDay, 'aiCalls': aiCalls, 'aiMonth': aiMonth, 'aiIn': aiIn, 'aiOut': aiOut,
      };

  void keepPrevious(String raw) => _prefs?.setString('habire_onceki', raw);
  String? get previous => _prefs?.getString('habire_onceki');

  /// Yedekten geri yükler. Geçersizse eldeki veri aynen kalır.
  /// [exact]: buluttaki fotoğraf listesi bu telefondakinin yerine geçer; değilse ikisi birleşir.
  bool import(String raw, {bool exact = false}) {
    try {
      final j = jsonDecode(raw);
      if (j is! Map<String, dynamic> || j['profile'] == null) return false;
      // Üstüne yazılan kayıt, yanlış seçim olursa diye telefonda bir kopya bırakır.
      final before = isEmpty ? null : jsonEncode(snapshot()), pics = photos;
      _read(j);
      final listed = j['photos'] != null;
      photos = {if (listed) ...photos, if (!listed || !exact) ...pics, ...photosUp}..removeAll(photosGone);
      if (before != null) keepPrevious(before);
      _reindex();
      change(() {});
      checkReminders(ask: true);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Bulut bilgisi kaydın kendisiyle aynı yerde durur: biri silinirse öteki de silinir,
  /// boş bir telefon kendini güncel sanıp buluttakini ezemez.
  int cloudRev = 0, edits = 0;
  bool cloudDirty = false;
  String cloudUser = '', writeId = '';

  void change(void Function() f, {bool mark = true}) {
    f();
    if (mark) {
      cloudDirty = true;
      edits++;
    }
    _days = null;
    // Hedef, kilo ya da haftanın önceki bir günü değişince bugünün payı da yenilenir.
    final k = dayKey(now());
    if (budgets.containsKey(k)) budgets[k] = _allowance(now());
    notifyListeners();
    // Cetvel kayarken her adımda diske yazma; durunca bir kez yaz.
    if (_prefs == null) return;
    _save?.cancel();
    _save = Timer(const Duration(milliseconds: 350), flush);
  }

  String _plan = '';
  /// Tartı bildirimlerini, yalnızca plan değiştiyse yeniden kurar.
  void syncReminders() {
    final l = remind && !remindBlocked ? weighReminders(now: now(), days: weighDays, minute: weighMinute, weighedToday: weighedToday, name: profile.name,
        photoFrom: photoRemind ? (bodyDays.firstOrNull ?? dayOf(now())) : null) : const <Reminder>[];
    final key = l.map((r) => r.at).join();
    if (key == _plan) return;
    _plan = key;
    scheduleReminders(l).then((ok) {
      if (!ok) _plan = ''; // kurulamadıysa bir sonraki açılışta yeniden dene
    });
  }

  Timer? _save;
  /// Uygulama arka plana geçerken de çağrılır.
  void flush() {
    syncReminders();
    if (_save == null) return;
    _save!.cancel();
    _save = null;
    _prefs?.setString('habire', jsonEncode(toJson()));
    onSaved?.call();
  }

  /// Kayıt diske yazıldıkça bulut eşitlemesini haberdar eder.
  VoidCallback? onSaved;
  bool get isEmpty => entries.isEmpty && weights.isEmpty && learned.isEmpty && skips.isEmpty && habitLog.isEmpty && water.isEmpty && photos.isEmpty;

  /// Buluta giden kopya: cihaza özgü bilgiler olmadan.
  Map<String, dynamic> snapshot() => toJson()..remove('cloud');

  // --- Yemek
  Map<String, List<Entry>>? _days; // kayıtlar değişince sıfırlanan günlük dizin
  List<Entry> on(DateTime d) {
    final all = _days ??= () {
      final m = <String, List<Entry>>{};
      for (final e in entries) {
        (m[dayKey(e.at)] ??= []).add(e);
      }
      return m;
    }();
    return all[dayKey(d)] ?? const [];
  }
  List<Entry> meal(DateTime d, Meal m) => on(d).where((e) => e.meal == m).toList();
  double? eatenOn(DateTime d) {
    final l = on(d);
    return l.isEmpty ? null : l.fold<double>(0, (a, e) => a + e.kcal);
  }
  double proteinOn(DateTime d) => on(d).fold(0.0, (a, e) => a + e.portion.protein);
  double get proteinGoal => (profile.goalWeight * 1.6 / 5).round() * 5.0;

  double get weight {
    if (weights.isEmpty) return profile.startWeight;
    final k = weights.keys.toList()..sort();
    return weights[k.last]!;
  }
  /// Günlük toplam yakım, gidişata göre düzeltilmiş.
  double get burn => tdee(profile, weight, now()) + adjustment;
  double get target => dailyTarget(profile, weight, now(), adjustment: adjustment);
  double allowance(DateTime d) => (dayOf(d).isBefore(dayOf(now())) ? budgets[dayKey(d)] : null) ?? _allowance(d);
  double _allowance(DateTime d) => allowanceFor(d, target, bmr(profile, weight, now()), eatenOn);
  void _mark(DateTime d) {
    final k = dayKey(d);
    if (k == dayKey(now()) || !budgets.containsKey(k)) budgets[k] = _allowance(d);
  }

  // --- Başlangıç ve tartı günleri
  DateTime get startDay => startedAt.isEmpty ? dayOf(now()) : DateTime.parse(startedAt);
  int get dayNumber => daysBetween(startDay, now()) + 1;
  bool get weighedToday => weights.containsKey(dayKey(now()));

  /// Kilo yalnızca tartı gününde yazılır; o gün tartılınca sıradakine kadar kilitlenir.
  bool get canWeigh => weights.isEmpty || !weighedToday && (weighDays.contains(now().weekday) || missedWeigh != null);
  DateTime get nextWeigh => addDays(dayOf(now()), daysToWeigh);

  /// Son üç günde kaçırılmış tartı günü; telafisi bugün de olur.
  DateTime? get missedWeigh {
    final t = dayOf(now());
    if (weighDays.contains(t.weekday) || weighedToday) return null;
    for (var i = 1; i <= 3; i++) {
      final d = addDays(t, -i);
      if (d.isBefore(startDay) || weights.containsKey(dayKey(d))) return null;
      if (weighDays.contains(d.weekday)) return d;
    }
    return null;
  }

  /// Sıradaki tartıya kaç gün var; bugünse ve henüz tartılmadıysan 0.
  int get daysToWeigh {
    final t = dayOf(now());
    for (var i = weighedToday ? 1 : 0; i <= 7; i++) {
      if (weighDays.contains(addDays(t, i).weekday)) return i;
    }
    return 7;
  }
  double leftOn(DateTime d) => allowance(d) - (eatenOn(d) ?? 0);
  double get left => leftOn(now());

  /// Haftanın kalan bütçesi; kaydı olmayan geçmiş gün hedefte yenmiş sayılır.
  double get weekLeft {
    final n = now(), s = weekStart(n);
    var rest = target * 7;
    for (var i = 0; i < n.weekday; i++) {
      rest -= eatenOn(addDays(s, i)) ?? (i == n.weekday - 1 ? 0 : target);
    }
    return rest;
  }

  /// Yiyeceğin son kullanılan miktarı, yoksa doğal birimi.
  Portion usual(Food f) => lastPortion(f) ?? Portion.standard(f, unsure: false);
  Portion? lastPortion(Food f) {
    final u = lastUse[f.id];
    if (u == null) return null;
    if (u.$2 != gramUnit && !f.units.any((x) => x.$1 == u.$2)) return null;
    return Portion(f, u.$1, u.$2);
  }

  List<Entry> add(List<Portion> items, {required Meal meal, required DateTime day, bool remember = true}) {
    final t = now();
    final at = dayKey(day) == dayKey(t) ? t : DateTime(day.year, day.month, day.day, t.hour, t.minute);
    final added = [
      for (final (i, p) in items.indexed) Entry('${t.microsecondsSinceEpoch}-$i', at, meal, p.copy())
    ];
    change(() {
      entries.addAll(added);
      _days = null;
      if (startedAt.isEmpty) startedAt = dayKey(day); // bir kez belirlenir, sonradan geri kaymaz
      _mark(day);
      for (final p in items) {
        if (remember) lastUse[p.food.id] = (p.qty, p.unit);
        if (!index.byId.containsKey(p.food.id)) _learn(p.food);
      }
    });
    return added;
  }

  void update(Entry e, {Portion? portion, Meal? meal}) => change(() {
        final i = entries.indexWhere((x) => x.id == e.id);
        if (i < 0) return;
        entries[i] = entries[i].copy(portion: portion, meal: meal);
        _days = null;
        _mark(entries[i].at);
        final p = entries[i].portion;
        lastUse[p.food.id] = (p.qty, p.unit);
      });
  void removeAll(Iterable<Entry> l) {
    final ids = l.map((e) => e.id).toSet();
    change(() => entries.removeWhere((e) => ids.contains(e.id)));
  }
  void restore(Entry e) => change(() {
        if (!entries.any((x) => x.id == e.id)) entries.add(e);
      });

  void _learn(Food f) {
    learned.removeWhere((x) => x.id == f.id);
    learned.add(f);
    _reindex();
  }
  void learn(Food f) => change(() => _learn(f));
  void forget(Food f) => change(() {
        learned.removeWhere((x) => x.id == f.id);
        lastUse.remove(f.id);
        _reindex();
      });

  /// "1 kase" senin kasen olsun: birimin gramını o yiyecek için kalıcı değiştirir.
  Food setUnit(Food f, String unit, double grams) {
    final n = f.withUnit(unit, grams);
    learn(n);
    return n;
  }

  double habit(Food f) => (_counts[f.id] ?? 0) * 2.0;
  Map<String, int> get _counts {
    final m = <String, int>{};
    for (final e in entries.reversed.take(400)) {
      m[e.food.id] = (m[e.food.id] ?? 0) + 1;
    }
    return m;
  }

  static const _starters = {
    Meal.kahvalti: ['yumurta', 'beyaz peynir', 'ekmek', 'zeytin', 'cay', 'domates', 'simit', 'menemen'],
    Meal.ogle: ['tavuk', 'pilav', 'mercimek corbasi', 'salata', 'ayran', 'yogurt', 'kuru fasulye', 'lahmacun'],
    Meal.aksam: ['tavuk', 'kofte', 'pilav', 'salata', 'mercimek corbasi', 'yogurt', 'makarna', 'ekmek'],
    Meal.ara: ['elma', 'muz', 'badem', 'yogurt', 'cay', 'turk kahvesi', 'cikolata', 'ceviz'],
  };

  /// O öğünde en sık ve en yakın zamanda yenenler; yeni kullanıcıda tipik yiyecekler.
  List<Portion> suggestions(Meal m, {int limit = 8}) {
    final score = <String, double>{};
    final food = <String, Food>{};
    final n = now();
    for (final e in entries) {
      final age = daysBetween(e.at, n);
      if (age > 60) continue;
      score[e.food.id] = (score[e.food.id] ?? 0) + (e.meal == m ? 3 : .6) * exp(-age / 21);
      food[e.food.id] = index.byId[e.food.id] ?? e.food;
    }
    final ids = score.keys.toList()..sort((a, b) => score[b]!.compareTo(score[a]!));
    final out = [for (final i in ids.take(limit)) food[i]!];
    for (final s in _starters[m]!) {
      final f = index.exact(s);
      if (out.length < limit && f != null && !out.any((x) => x.id == f.id)) out.add(f);
    }
    return [for (final f in out) usual(f)];
  }

  /// Bu öğünde son bir ayda yenmiş farklı sofralar, yakından uzağa. İçeriği aynı olanlar bir kez çıkar.
  List<(DateTime, List<Entry>)> recentMeals(Meal m, DateTime day, {int limit = 5}) {
    final seen = <String>{}, out = <(DateTime, List<Entry>)>[];
    for (var i = 1; i <= 30 && out.length < limit; i++) {
      final d = addDays(day, -i), l = meal(d, m);
      if (l.isNotEmpty && seen.add((l.map((e) => e.food.id).toSet().toList()..sort()).join())) out.add((d, l));
    }
    return out;
  }

  /// Seçilenlerin yanında aynı öğünde en sık yenenler.
  List<Portion> pairs(Set<String> ids, {int limit = 6}) {
    if (ids.isEmpty) return const [];
    final sets = <String, Map<String, Food>>{}, n = <String, int>{}, food = <String, Food>{};
    final from = addDays(now(), -90);
    for (final e in entries) {
      if (e.at.isAfter(from)) (sets['${dayKey(e.at)}${e.meal.name}'] ??= {})[e.food.id] = e.food;
    }
    for (final x in sets.values) {
      if (!x.keys.any(ids.contains)) continue;
      x.forEach((k, f) {
        if (ids.contains(k)) return;
        n[k] = (n[k] ?? 0) + 1;
        food[k] = index.byId[k] ?? f;
      });
    }
    final l = n.keys.where((k) => n[k]! >= 2).toList()..sort((a, b) => n[b]!.compareTo(n[a]!));
    return [for (final k in l.take(limit)) usual(food[k]!)];
  }

  /// Bir gruptaki yiyecekler: önce senin yediklerin, sonra listedeki sıra.
  List<Portion> browse(Set<String> cats, {int limit = 40}) {
    final c = _counts, l = [for (final f in [...learned, ...base]) if (cats.contains(f.cat)) f], seen = <String>{};
    final mine = l.where((f) => (c[f.id] ?? 0) > 0).toList()..sort((a, b) => c[b.id]!.compareTo(c[a.id]!));
    return [for (final f in [...mine, ...l]) if (seen.add(f.id)) f].take(limit).map(usual).toList();
  }

  /// Aynı öğünün son 7 gündeki en yakın kaydı.
  (DateTime, List<Entry>)? repeatable(Meal m, DateTime day) {
    for (var i = 1; i <= 7; i++) {
      final d = addDays(day, -i), l = meal(d, m);
      if (l.isNotEmpty) return (d, l);
    }
    return null;
  }

  /// "Ne yiyebilirim?": kalan kaloriye sığan, protein ağırlıklı seçenekler.
  List<Portion> fits(double kcal) {
    const pool = ['tavuk', 'kofte', 'menemen', 'mercimek corbasi', 'kuru fasulye', 'ton baligi', 'suzme yogurt', 'yogurt',
      'yumurta', 'salata', 'lor peyniri', 'elma', 'ayran', 'cacik', 'levrek', 'nohut', 'kefir'];
    final seen = <String>{};
    final l = [
      for (final f in [for (final p in suggestions(Meal.at(now().hour), limit: 12)) p.food,
        for (final s in pool) if (index.exact(s) case final f?) f])
        if (!f.treat && seen.add(f.id)) usual(f)
    ].where((p) => p.kcal >= 25 && p.kcal <= kcal && (p.food.cat == 'meyve' || p.protein * 4 >= p.kcal * .16)).toList()
      ..sort((a, b) => (b.protein * 6 + habit(b.food) * 4).compareTo(a.protein * 6 + habit(a.food) * 4));
    return l.take(4).toList();
  }

  int get treatsThisWeek {
    final s = weekStart(now());
    return entries.where((e) => e.food.treat && !e.at.isBefore(s) && dayOf(e.at).compareTo(now()) <= 0)
        .map((e) => '${dayKey(e.at)}${e.meal.name}').toSet().length;
  }
  void skip() => change(() => skips.add(now().toIso8601String()));

  // --- Fotoğraf
  PhotoFiles photoFiles = const PhotoFiles();
  static String photoKey(DateTime d, Meal m) => '${dayKey(d)}_${m.name}';
  Future<void> setPhoto(DateTime d, Meal m, Uint8List b) => savePhotoKey(photoKey(d, m), b);
  Future<void> removePhoto(DateTime d, Meal m) => removePhotoKey(photoKey(d, m));

  Future<void> savePhotoKey(String k, Uint8List b) async {
    await photoFiles.save(k, b);
    change(() {
      photos.add(k);
      photosUp.add(k);
      photosGone.remove(k);
      photoEdits[k] = (photoEdits[k] ?? 0) + 1;
    });
  }
  Future<void> removePhotoKey(String k) async {
    change(() {
      photos.remove(k);
      photosUp.remove(k);
      photosGone.add(k);
    });
    await photoFiles.delete(k);
  }

  // Gelişim fotoğrafları: govde_yyyy-aa-gg_on
  static String bodyKey(DateTime d, Pose p) => 'govde_${dayKey(d)}_${p.name}';
  bool hasBody(DateTime d, Pose p) => photos.contains(bodyKey(d, p));
  /// Fotoğraf çekilen günler, yeniden eskiye.
  List<DateTime> get bodyDays => ({for (final k in photos) if (k.startsWith('govde_')) k.split('_')[1]}.toList()..sort())
      .reversed.map(DateTime.parse).toList();
  bool get photoDue => photoRemind && (bodyDays.isEmpty || daysBetween(bodyDays.first, now()) >= 30);

  /// O güne en yakın bilinen kilo: aynı gün, yoksa önceki, o da yoksa sonraki tartı.
  double? weightAt(DateTime d) {
    final l = weightLog, k = l.keys.toList()..sort();
    if (k.isEmpty) return null;
    final x = k.lastWhere((x) => !x.isAfter(d), orElse: () => k.first);
    return daysBetween(x, d).abs() > 10 ? null : l[x]; // eski tartı o günün kilosu sayılmaz
  }

  // --- Kilo
  Map<DateTime, double> get weightLog => {for (final e in weights.entries) DateTime.parse(e.key): e.value};
  double? get slope {
    final from = addDays(now(), -42);
    return weightSlope({for (final e in weightLog.entries) if (!e.key.isBefore(from)) e.key: e.value});
  }
  DateTime? get arrivalDate => arrival(weight, profile.goalWeight, dayOf(now()), slope, deficit: profile.deficit);
  void setWeight(double kg) => change(() => weights[dayKey(now())] = kg);
  void removeWeight(DateTime d) => change(() {
        weights.remove(dayKey(d));
        weighNotes.remove(dayKey(d));
      });

  /// En az 14 günlük kayıt varsa önerilen yeni düzeltme; anlamlı fark yoksa null.
  double? get suggestedAdjustment {
    final days = [for (var i = 1; i <= 21; i++) eatenOn(addDays(now(), -i))].whereType<double>().toList();
    if (days.length < 14) return null;
    final a = burnAdjustment(slope: slope, avgIntake: days.reduce((x, y) => x + y) / days.length,
        formulaBurn: tdee(profile, weight, now()));
    return a == null || (a - adjustment).abs() < 60 ? null : a;
  }

  int? stepsOn(DateTime d) => stepsBy[dayKey(d)];
  int? get steps => stepsOn(now());
  Future<void> refreshSteps({bool ask = false}) async {
    final h = await readHealth(ask: ask, days: ask ? min(92, max(15, daysBetween(startDay, now()) + 1)) : 15);
    if (h == null) return;
    var changed = false;
    void put<T>(Map<String, T> from, Map<String, T> to) => from.forEach((k, v) {
          if (to[k] != v) {
            to[k] = v;
            changed = true;
          }
        });
    put(h.steps, stepsBy);
    put(h.sleep, sleepBy);
    put(h.km, kmBy);
    if (changed) change(() {});
  }

  // --- Su, uyku, not
  int waterOn(DateTime d) => water[dayKey(d)] ?? 0;
  void addWater(DateTime d, int ml) => change(() {
        final n = waterOn(d) + ml;
        n <= 0 ? water.remove(dayKey(d)) : water[dayKey(d)] = n;
      });
  void setNote(Map<String, String> notes, DateTime d, String t) => change(() {
        t.trim().isEmpty ? notes.remove(dayKey(d)) : notes[dayKey(d)] = t.trim();
      });
  static String _moodKey(DateTime d, Meal m) => '${dayKey(d)}_${m.name}';
  MealMood mood(DateTime d, Meal m) => moods[_moodKey(d, m)] ?? const MealMood();
  void setMood(DateTime d, Meal m, MealMood x) => change(() => x.isEmpty ? moods.remove(_moodKey(d, m)) : moods[_moodKey(d, m)] = x);

  // --- Yapay zekâ
  int get aiLeft => aiDay == dayKey(now()) ? aiDailyCap - aiCalls : aiDailyCap;
  bool _takeCall() {
    if (aiLeft <= 0) return false;
    change(() {
      final k = dayKey(now());
      if (aiDay != k) {
        aiDay = k;
        aiCalls = 0;
      }
      aiCalls++;
    });
    return true;
  }
  void _onUsage(int i, int o) => change(() {
        final m = dayKey(now()).substring(0, 7);
        if (aiMonth != m) {
          aiMonth = m;
          aiIn = 0;
          aiOut = 0;
        }
        aiIn += i;
        aiOut += o;
      });
  double get aiCostThisMonth => aiMonth == dayKey(now()).substring(0, 7) ? Gemini.cost(aiIn, aiOut) : 0;
}
