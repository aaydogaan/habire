import 'calorie.dart';
import 'food.dart';
import 'report.dart';
import 'stats.dart';
import 'store.dart';

/// Kişinin kendi kaydından çıkan örüntüler. Her iki grupta da en az beş gün ve
/// belirgin bir fark yoksa hiçbir şey söylenmez.
typedef Finding = ({String title, String body});

const patternDays = 10; // örüntü aramaya başlamak için gereken tam gün

List<DateTime> completeDays(Store s, {int last = 90}) {
  final today = dayOf(s.now());
  return [
    for (var i = 1; i <= last; i++)
      if (addDays(today, -i) case final d when !d.isBefore(dayOf(s.startDay)))
        if (dayState(s, d) case DayState.payinda || DayState.fire) d
  ];
}

double _mean(Iterable<double> l) => l.reduce((a, b) => a + b) / l.length;
String _k(double v) {
  final n = (v / 10).round() * 10;
  return n < 1000 ? '$n' : '${n ~/ 1000}.${(n % 1000).toString().padLeft(3, '0')}';
}

List<Finding> findingsFor(Store s) {
  final days = completeDays(s);
  if (days.length < patternDays) return const [];
  final out = <(double, Finding)>[];
  void split(Iterable<DateTime> pool, bool Function(DateTime) yes, double least, Finding Function(double diff) say, {double Function(DateTime)? of}) {
    final value = of ?? (d) => s.eatenOn(d)!;
    final a = pool.where(yes).map(value).toList(), b = pool.where((d) => !yes(d)).map(value).toList();
    if (a.length < 5 || b.length < 5) return;
    final diff = _mean(a) - _mean(b);
    if (diff.abs() >= least) out.add((diff.abs() / least, say(diff)));
  }

  split(days.where((d) => s.sleepBy[dayKey(d)] != null), (d) => s.sleepBy[dayKey(d)]! < 420, 100, (x) => (
        title: x > 0 ? 'Az uyuduğun günlerde daha çok yiyorsun' : 'Az uyuduğun günlerde daha az yiyorsun',
        body: '7 saatten az uyuduğun günlerde ortalama ${_k(x.abs())} kcal ${x > 0 ? 'fazla' : 'az'}.'));
  split(days.where((d) => s.stepsOn(d) != null), (d) => s.stepsOn(d)! >= 10000, 100, (x) => (
        title: x > 0 ? 'Çok yürüdüğün günlerde daha çok yiyorsun' : 'Çok yürüdüğün günler daha hafif geçiyor',
        body: '10 bin adımı geçtiğin günlerde ortalama ${_k(x.abs())} kcal ${x > 0 ? 'fazla' : 'az'} yemişsin.'));
  split(days, (d) => d.weekday >= 6, 120, (x) => (
        title: x > 0 ? 'Hafta sonu ağır basıyor' : 'Hafta sonların daha sakin',
        body: 'Cumartesi ve pazar, hafta içinden günde ortalama ${_k(x.abs())} kcal ${x > 0 ? 'fazla' : 'az'}.'));
  double after(DateTime d) => s.on(d).where((e) => e.meal == Meal.aksam || e.meal == Meal.ara).fold(0, (a, e) => a + e.kcal);
  split(days.where((d) => s.meal(d, Meal.kahvalti).isNotEmpty), (d) => s.meal(d, Meal.kahvalti).fold<double>(0, (a, e) => a + e.portion.protein) >= 20, 100, of: after, (x) => (
        title: x < 0 ? 'Proteinli kahvaltı günlerinin akşamı daha hafif' : 'Proteinli kahvaltı günlerinin akşamı daha ağır',
        body: 'Kahvaltıda 20 g protein aldığın günlerin akşamı ortalama ${_k(x.abs())} kcal ${x < 0 ? 'daha hafif' : 'daha ağır'}.'));

  // Açlık dışındaki sebepler
  final by = <Reason, List<double>>{};
  for (final d in days) {
    for (final m in Meal.values) {
      final r = s.mood(d, m).reason, l = s.meal(d, m);
      if (r == null || r == Reason.aclik || l.isEmpty) continue;
      (by[r] ??= []).add(l.fold<double>(0, (a, e) => a + e.kcal));
    }
  }
  final why = by.entries.where((e) => e.value.length >= 4).toList()..sort((a, b) => b.value.length.compareTo(a.value.length));
  if (why.isNotEmpty) {
    out.add((1.2, (title: 'Açlık dışında en sık: ${why.first.key.label.toLowerCase()}', body: '${why.first.value.length} öğünde bunu seçtin, öğün başına ortalama ${_k(_mean(why.first.value))} kcal.')));
  }
  out.sort((a, b) => b.$1.compareTo(a.$1));
  return [for (final (_, f) in out.take(4)) f];
}

/// En sık yenenler: yiyecek, kaç kez, toplam kalorideki payı.
List<({Food food, int times, double share})> favorites(Store s, {int last = 90, int limit = 5}) {
  final from = addDays(dayOf(s.now()), -last), n = <String, int>{}, k = <String, double>{}, f = <String, Food>{};
  var all = 0.0;
  for (final e in s.entries) {
    if (e.at.isBefore(from)) continue;
    n[e.food.id] = (n[e.food.id] ?? 0) + 1;
    k[e.food.id] = (k[e.food.id] ?? 0) + e.kcal;
    f[e.food.id] = e.food;
    all += e.kcal;
  }
  final l = n.keys.toList()..sort((a, b) => n[b] != n[a] ? n[b]!.compareTo(n[a]!) : k[b]!.compareTo(k[a]!));
  return [for (final i in l.where((i) => n[i]! >= 2).take(limit)) (food: f[i]!, times: n[i]!, share: all == 0 ? 0 : k[i]! / all)];
}

/// İlk hafta ile son yedi gün. 15. günden önce iki hafta birbirine karışır, gösterilmez.
typedef Then = ({String label, double first, double last, String unit});
List<Then> thenAndNow(Store s) {
  if (s.dayNumber < 15) return const [];
  final start = dayOf(s.startDay), today = dayOf(s.now());
  final a = [for (var i = 0; i < 7; i++) addDays(start, i)], b = [for (var i = 1; i <= 7; i++) addDays(today, -i)];
  bool full(DateTime d) => switch (dayState(s, d)) { DayState.payinda || DayState.fire => true, _ => false };
  double? avg(List<DateTime> l, double? Function(DateTime) f) {
    final v = l.map(f).whereType<double>().toList();
    return v.length < 3 ? null : _mean(v);
  }
  final out = <Then>[];
  void put(String label, String unit, double? Function(DateTime) f) {
    final x = avg(a, f), y = avg(b, f);
    if (x != null && y != null) out.add((label: label, first: x, last: y, unit: unit));
  }
  put('Günlük kalori', 'kcal', (d) => full(d) ? s.eatenOn(d) : null);
  put('Protein', 'g', (d) => full(d) ? s.proteinOn(d) : null);
  put('Adım', '', (d) => s.stepsOn(d)?.toDouble());
  put('Su', 'ml', (d) => s.waterOn(d) == 0 ? null : s.waterOn(d).toDouble());
  put('Uyku', 'dk', (d) => s.sleepBy[dayKey(d)]?.toDouble());
  return out;
}
