import 'dart:math';
import 'food.dart';

String fold(String s) {
  const m = {'İ': 'i', 'I': 'i', 'ı': 'i', 'ş': 's', 'Ş': 's', 'ğ': 'g', 'Ğ': 'g', 'ü': 'u', 'Ü': 'u', 'ö': 'o',
    'Ö': 'o', 'ç': 'c', 'Ç': 'c', 'â': 'a', 'Â': 'a', 'î': 'i', 'Î': 'i', 'û': 'u', 'Û': 'u', 'é': 'e'};
  return s.split('').map((c) => m[c] ?? c).join().toLowerCase();
}

const _numbers = <String, double>{
  'bir': 1, 'bi': 1, 'iki': 2, 'uc': 3, 'dort': 4, 'bes': 5, 'alti': 6, 'yedi': 7, 'sekiz': 8, 'dokuz': 9, 'on': 10,
  'yarim': .5, 'ceyrek': .25, 'birkac': 3, '1/2': .5, '1/4': .25, '3/4': .75, '½': .5, '¼': .25, 'cift': 2,
};
const _sizes = <String, double>{
  'az': .6, 'biraz': .6, 'azicik': .5, 'kucuk': .7, 'cok': 1.5, 'buyuk': 1.4, 'kocaman': 1.7, 'orta': 1,
};
const _units = <String, String>{
  'adet': 'adet', 'tane': 'adet', 'kasik': 'kaşık', 'kasigi': 'kaşık', 'tatlikasik': 'tatlı kaşığı',
  'caykasik': 'çay kaşığı', 'kepce': 'kepçe', 'tabak': 'tabak', 'tabagi': 'tabak', 'kase': 'kase',
  'porsiyon': 'porsiyon', 'bardak': 'bardak', 'bardagi': 'bardak', 'kupa': 'bardak', 'fincan': 'fincan', 'kutu': 'kutu',
  'sise': 'şişe', 'dilim': 'dilim', 'avuc': 'avuç', 'paket': 'paket', 'top': 'top', 'kare': 'kare', 'sis': 'şiş',
  'butun': 'adet', 'somun': 'adet', 'parca': 'adet', 'duble': 'duble', 'kadeh': 'kadeh', 'olcek': 'ölçek', 'salkim': 'salkım',
};
const _filler = {
  'yedim', 'ictim', 'yiyecegim', 'icecegim', 'yesem', 'icsem', 'mi', 'sabah', 'ogle', 'oglen', 'ogleyin', 'aksam',
  'gece', 'bugun', 'dun', 'simdi', 'de', 'da', 'ile', 've', 'iste', 'sonra', 'kahvaltida', 'yaninda', 'yanina',
  'ekstra', 'canim', 'cekti', 'cekiyor', 'olarak', 'falan', 'vardi', 'icinde', 'ev', 'yapimi', 'arasi', 'boy', 'x', 'oglenleyin', 'kahvaltiya',
  'sekersiz', 'sade', 'sicak', 'soguk', 'taze', 'tuzsuz', 'tuzlu',
};

bool _suffixOk(String token, String stem) {
  if (token == stem) return true;
  if (stem.length < 3 || !token.startsWith(stem)) return false;
  final x = token.substring(stem.length);
  if (stem.length == 3 && x.length > 1 && !x.startsWith('l')) return false;
  if (_units.containsKey(token) || _filler.contains(token)) return false; // "dilim" dil değil, "kahvaltıda" kahvaltı değil
  // "peynirli", "sütlü", "şekersiz" yiyeceğin kendisi değil, sıfattır.
  if (RegExp(r'^(li|lu|siz|suz)').hasMatch(x)) return false;
  return RegExp(r'^(y|s|n)?[aeiu]?(n|m|si|mi)?$|^l[ae]r[iu]?$|^[td][ae]n?$').hasMatch(x);
}

/// Yazılan cümlenin virgül/ve ile ayrılmış bir parçası.
class Segment {
  final String raw;
  final List<Portion> portions;
  final String query; // miktar ve dolgu sözcükleri atılmış ad
  final Portion Function(Food f) apply; // seçilen yiyeceğe yazılan miktarı uygular
  const Segment(this.raw, this.portions, this.query, this.apply);
  bool get unknown => portions.isEmpty && query.length > 1;
}

class FoodIndex {
  final Map<String, Food> byId = {};
  final Map<String, Food> _alias = {};
  final Map<String, List<(List<String>, Food)>> _bucket = {};
  final List<(String, Food)> _flat = [];
  final Map<String, List<(Food, double)>> _cache = {};

  FoodIndex(Iterable<Food> foods) {
    for (final f in foods) {
      add(f);
    }
  }

  /// Sonradan eklenen (öğretilen) yiyecek aynı takma ada sahip olanın önüne geçer.
  void add(Food f) {
    _cache.clear();
    if (byId.containsKey(f.id)) _flat.removeWhere((e) => e.$2.id == f.id); // eski ölçüler aramada kalmasın
    byId[f.id] = f;
    for (final a in {fold(f.name), ...f.aliases}) {
      if (a.isEmpty) continue;
      _alias[a] = f;
      final t = a.split(' ');
      final b = _bucket.putIfAbsent(_key(t.first), () => []);
      b.removeWhere((e) => e.$1.join(' ') == a);
      b.add((t, f));
      _flat.add((a, f));
    }
  }

  static String _key(String s) => s.length <= 2 ? s : s.substring(0, 3);
  Food? exact(String s) => _alias[fold(s).trim()];

  static List<String> split(String text) => text
      .replaceAllMapped(RegExp(r'(\d),(\d)'), (m) => '${m[1]}.${m[2]}')
      // "10-15 badem" ortalamadır, 1015 değil.
      .replaceAllMapped(RegExp(r'(\d+(?:\.\d+)?)\s*[-–]\s*(\d+(?:\.\d+)?)'), (m) => '${(double.parse(m[1]!) + double.parse(m[2]!)) / 2}')
      .split(RegExp(r'[,;\n+]|\.(?=\s|$)|\s+(?:ve|bir de|artı)\s+', caseSensitive: false))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();

  List<Segment> parse(String text, {Portion? Function(Food f)? last}) =>
      [for (final s in split(text)) _segment(s, last ?? (_) => null)];

  Segment _segment(String raw, Portion? Function(Food) last) {
    if (exact(raw) case final f?) return Segment(raw, [last(f) ?? Portion.standard(f)], fold(raw).trim(), (x) => last(x) ?? Portion.standard(x));
    final merged = raw
        .replaceAllMapped(RegExp(r'(\d)(?=[a-zA-ZçğıöşüÇĞİÖŞÜ])'), (m) => '${m[1]} ')
        .replaceAll(RegExp(r'(\d+|bir|iki|üç|uc)\s+yumurtal[ıi]', caseSensitive: false), '')
        .replaceAllMapped(RegExp(r'(dilim ekmek)\s+aras[ıi]', caseSensitive: false), (m) => m[1]!) // yarım ekmek değil, iki dilim
        .replaceAll(RegExp(r'[çc]ay\s+ka[şs][ıi](k|[ğg][ıi])', caseSensitive: false), 'caykasik')
        .replaceAll(RegExp(r'tatl[ıi]\s+ka[şs][ıi](k|[ğg][ıi])', caseSensitive: false), 'tatlikasik')
        .replaceAll(RegExp(r'(su|[çc]ay|yemek|kahve)\s+(?=(ka[şs][ıi]|barda|finca))', caseSensitive: false), '');
    final tokens = merged.split(RegExp(r'\s+')).map((w) => fold(w).replaceAll(RegExp(r'[^a-z0-9./½¼%]'), ''))
        .where((w) => w.isNotEmpty).toList();

    final hits = <(Food, int, int, int)>[];
    for (var i = 0; i < tokens.length; i++) {
      for (final (at, f) in _bucket[_key(tokens[i])] ?? const <(List<String>, Food)>[]) {
        if (i + at.length > tokens.length) continue;
        var exact = 0;
        var ok = true;
        for (var j = 0; j < at.length && ok; j++) {
          ok = _suffixOk(tokens[i + j], at[j]);
          if (tokens[i + j] == at[j]) exact++;
        }
        if (ok) hits.add((f, i, i + at.length, at.join().length * 4 + at.length * 6 + exact));
      }
    }
    hits.sort((a, b) => b.$4.compareTo(a.$4));
    final chosen = <(Food, int, int, int)>[];
    for (final h in hits) {
      // "2 su bardağı", "1 top" gibi yerlerde birim sözcüğü yiyecek sayılmaz.
      if (h.$3 - h.$2 == 1 && _units.containsKey(tokens[h.$2]) && tokens.length > 1) continue;
      if (chosen.every((c) => h.$3 <= c.$2 || h.$2 >= c.$3)) chosen.add(h);
    }
    chosen.sort((a, b) => a.$2.compareTo(b.$2));

    bool noise(String w) => _filler.contains(w) || _numbers.containsKey(w) || _sizes.containsKey(w) ||
        _units.containsKey(w) || w == 'yarisi' || double.tryParse(w) != null || const {'g', 'gr', 'gram', 'ml', 'kg', 'kilo', 'lt', 'litre', 'bucuk'}.contains(w);
    final query = tokens.where((w) => !noise(w)).join(' ');
    final portions = <Portion>[];
    // Sıfat ya da bilinmeyen sözcük kaldıysa ve eşleşme kısaysa yanlış yiyeceğe razı olma.
    final covered = <int>{for (final c in chosen) for (var i = c.$2; i < c.$3; i++) i};
    final leftover = [for (var i = 0; i < tokens.length; i++) if (!covered.contains(i) && !noise(tokens[i])) tokens[i]];
    if (leftover.isEmpty) {
      // "tavuk 150 gr pilav 100 gr": miktarlar addan sonra yazılmışsa hepsi öyle okunur.
      final after = chosen.isNotEmpty && _amount(tokens.sublist(0, chosen.first.$2), chosen.first.$1) == null &&
          _amount(tokens.sublist(chosen.last.$3), chosen.last.$1) != null;
      for (var i = 0; i < chosen.length; i++) {
        final c = chosen[i];
        final before = tokens.sublist(i == 0 ? 0 : chosen[i - 1].$3, c.$2);
        // Tek yiyecekte miktar adın iki yanına dağılabilir: "1 elmanın yarısı".
        final p = _amount(chosen.length == 1 ? [...before, ...tokens.sublist(c.$3)] : after ? tokens.sublist(c.$3, i + 1 < chosen.length ? chosen[i + 1].$2 : null) : before, c.$1) ??
            (i == chosen.length - 1 ? _amount(tokens.sublist(c.$3), c.$1) : null);
        portions.add(p ?? last(c.$1) ?? Portion.standard(c.$1));
      }
    }
    return Segment(raw, portions, query, (f) => _amount(tokens, f) ?? last(f) ?? Portion.standard(f));
  }

  static Portion? _amount(List<String> words, Food f) {
    double? n, metric;
    double size = 1;
    String? unit;
    for (final w in words) {
      final d = double.tryParse(w) ?? _numbers[w];
      if (w == 'yarisi') {
        size = .5;
      } else if (w == 'bucuk') {
        n = (n ?? 0) + .5;
      } else if (d != null) {
        n = d;
      } else if (_sizes.containsKey(w)) {
        size = _sizes[w]!;
      } else if (const {'g', 'gr', 'gram', 'ml'}.contains(w)) {
        metric = 1;
      } else if (const {'kg', 'kilo', 'lt', 'litre'}.contains(w)) {
        metric = 1000;
      } else if (_units.containsKey(w)) {
        unit = _units[w];
      }
    }
    if (metric != null && n != null) return Portion(f, n * metric, gramUnit);
    if (n == null && unit == null && size == 1) return null;
    // "150 pilav" gram demektir.
    if (n != null && n >= 20 && unit == null) return Portion(f, n, gramUnit);
    // Yarım ya da çeyrek ekmek, dilimin değil somunun parçasıdır.
    if (unit == null && n != null && n < 1 && f.units.length > 1 && f.units.first.$1 == 'dilim' && f.units.any((u) => u.$1 == 'adet')) {
      unit = 'adet';
    }
    final std = Portion.standard(f, unsure: false);
    if (unit == null) {
      return std.unit == gramUnit ? Portion(f, std.qty * (n ?? 1) * size, gramUnit) : Portion(f, (n ?? 1) * size, std.unit);
    }
    final known = f.units.any((u) => u.$1 == unit);
    return Portion(known ? f : f.withUnit(unit, genericUnits[unit] ?? 100), (n ?? 1) * size, unit);
  }

  /// Yazarken öneri: baştan eşleşme, sözcük başı, içerme, sonra yazım hatası.
  List<(Food, double)> search(String query, {int limit = 8, double Function(Food)? boost}) {
    final q = fold(query).replaceAll(RegExp(r'[^a-z0-9% ]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (q.length < 2) return const [];
    final base = _cache[q] ??= _rank(q);
    final l = [for (final (f, s) in base) (f, s + min(14.0, boost?.call(f) ?? 0) - (f.cat == 'malzeme' || f.cat == 'sos' ? 7 : 0))]
      ..sort((a, b) => b.$2.compareTo(a.$2));
    return l.take(limit).toList();
  }

  List<(Food, double)> _rank(String q) {
    final words = q.split(' ');
    final best = <String, (Food, double)>{};
    void put(Food f, double s) {
      final cur = best[f.id];
      if (cur == null || cur.$2 < s) best[f.id] = (f, s);
    }
    for (final (a, f) in _flat) {
      final short = a.length * .15;
      if (a == q) {
        put(f, 100);
      } else if (a.startsWith(q)) {
        put(f, 80 - short);
      } else {
        final at = a.split(' ');
        if (words.every((w) => at.any((t) => t.startsWith(w)))) {
          put(f, 66 - short);
        } else if (words.every((w) => w.length > 2 && at.any((t) => _suffixOk(w, t) || t.startsWith(w)))) {
          put(f, 60 - short);
        } else if (q.length > 3 && a.contains(q)) {
          put(f, 48 - short);
        }
      }
    }
    if (best.length < 3 && q.length >= 4) {
      for (final (a, f) in _flat) {
        final d = _prefixDistance(q, a);
        if (d <= (q.length >= 8 ? 2 : 1)) put(f, 44 - d * 6 - (a.length - q.length).abs() * .4);
      }
    }
    return best.values.toList();
  }

  /// q ile a'nın q uzunluğundaki (±1) başlarından en yakınının uzaklığı. Yazım bitmemiş olabilir.
  static int _prefixDistance(String q, String a) {
    if (a.length < q.length - 2) return 9;
    final m = min(a.length, q.length + 1);
    var p2 = <int>[], p = List.generate(m + 1, (i) => i);
    for (var i = 1; i <= q.length; i++) {
      final c = List.filled(m + 1, i);
      var low = i;
      for (var j = 1; j <= m; j++) {
        final same = q.codeUnitAt(i - 1) == a.codeUnitAt(j - 1);
        c[j] = min(min(c[j - 1] + 1, p[j] + 1), p[j - 1] + (same ? 0 : 1));
        if (i > 1 && j > 1 && q.codeUnitAt(i - 1) == a.codeUnitAt(j - 2) && q.codeUnitAt(i - 2) == a.codeUnitAt(j - 1)) {
          c[j] = min(c[j], p2[j - 2] + 1);
        }
        low = min(low, c[j]);
      }
      if (low > 2) return 9;
      p2 = p;
      p = c;
    }
    var best = p[m];
    for (var j = max(1, q.length - 1); j <= m; j++) {
      best = min(best, p[j]);
    }
    return best;
  }
}
