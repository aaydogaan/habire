import 'dart:math';
import 'calorie.dart';
import 'store.dart';
import 'walk.dart';

/// Bir günün sonucu. Eksik: yazılan kalori, bütün bir gün için inandırıcı değil.
enum DayState { payinda, fire, eksik, bos, suruyor }

class Slip {
  final DateTime day;
  final double excess;
  final List<String> foods; // o gün en çok kalori getirenler
  const Slip(this.day, this.excess, this.foods);
}

class Stats {
  final int days; // aralıktaki biten gün sayısı
  final int within, over, partial, missing;
  final double? avgKcal, avgBudget, avgProtein;
  final double deficit; // tam günlerin toplam açığı
  final double? expectedKg, actualKg;
  final double? avgDeficit; // yakım - yenen, tam günlerde
  final Map<int, double> weekday; // gün -> payından ortalama fark, en az 3 örnekle
  final Map<Meal, double> mealShare;
  final List<Slip> slips;
  const Stats({required this.days, required this.within, required this.over, required this.partial, required this.missing,
    required this.avgKcal, required this.avgBudget, required this.avgProtein, required this.deficit, required this.expectedKg,
    required this.actualKg, required this.avgDeficit, required this.weekday, required this.mealShare, required this.slips});
  int get complete => within + over;
  double get consistency => complete == 0 ? 0 : within / complete;
}

/// Payın %5 üstüne kadar tolerans: tahmini kaloride bu kadar oynama gürültüdür.
const tolerance = 1.05;

DayState dayState(Store s, DateTime d) {
  final today = dayOf(s.now()), day = dayOf(d);
  final eaten = s.eatenOn(day);
  if (!day.isBefore(today)) return DayState.suruyor; // gün bitmeden hüküm yok
  if (eaten == null) return DayState.bos;
  if (eaten > s.allowance(day) * tolerance) return DayState.fire;
  return eaten < bmr(s.profile, s.weight, s.now()) * .55 ? DayState.eksik : DayState.payinda;
}

/// [last] gün; null ise başlangıçtan beri. Bugün bitmediği için hesaba girmez.
Stats statsFor(Store s, {int? last}) {
  final today = dayOf(s.now());
  var from = dayOf(s.startDay);
  if (last != null && addDays(today, -last).isAfter(from)) from = addDays(today, -last);
  final count = max(0, daysBetween(from, today));
  var within = 0, over = 0, partial = 0, missing = 0;
  var kcal = 0.0, budget = 0.0, protein = 0.0, deficit = 0.0;
  final byDay = <int, List<double>>{};
  final byMeal = {for (final m in Meal.values) m: 0.0};
  final slips = <Slip>[];
  final daily = <DateTime, double>{}; // tam günlerin açığı
  for (var i = 0; i < count; i++) {
    final d = addDays(from, i);
    final st = dayState(s, d);
    if (st == DayState.bos) missing++;
    if (st == DayState.eksik) partial++;
    if (st != DayState.payinda && st != DayState.fire) continue;
    final l = s.on(d), e = s.eatenOn(d)!, b = s.allowance(d);
    st == DayState.fire ? over++ : within++;
    kcal += e;
    budget += b;
    protein += s.proteinOn(d);
    final gap = s.burnOn(d) - e; // o günün gerçek adımıyla
    deficit += gap;
    daily[d] = gap;
    (byDay[d.weekday] ??= []).add(e - b);
    for (final x in l) {
      byMeal[x.meal] = byMeal[x.meal]! + x.kcal;
    }
    if (st == DayState.fire) {
      final sum = <String, double>{};
      for (final x in l) {
        sum[x.food.name] = (sum[x.food.name] ?? 0) + x.kcal;
      }
      final top = sum.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
      slips.add(Slip(d, e - b, [for (final t in top.take(2)) t.key]));
    }
  }
  final n = within + over;
  final log = {for (final e in s.weightLog.entries) if (!e.key.isBefore(from)) e.key: e.value};
  final trend = weightTrend(log);
  final wd = trend.keys.toList()..sort();
  // Hesap ile tartı aynı dönemi ölçmeli: ilk ve son tartının arası. Bir haftadan kısa farkı su belirler.
  double? expected, actual;
  if (wd.length > 1) {
    final span = daysBetween(wd.first, wd.last);
    final seen = [for (final x in daily.entries) if (!x.key.isBefore(wd.first) && x.key.isBefore(wd.last)) x.value];
    if (span >= 6 && seen.length >= span * .7) {
      expected = -seen.reduce((a, b) => a + b) / seen.length * span / kcalPerKg;
      actual = trend[wd.last]! - trend[wd.first]!;
    }
  }
  final all = byMeal.values.fold(0.0, (a, b) => a + b);
  return Stats(
    days: count, within: within, over: over, partial: partial, missing: missing,
    avgKcal: n == 0 ? null : kcal / n, avgBudget: n == 0 ? null : budget / n, avgProtein: n == 0 ? null : protein / n,
    deficit: deficit, avgDeficit: n == 0 ? null : deficit / n, expectedKg: expected, actualKg: actual,
    weekday: {for (final e in byDay.entries) if (e.value.length >= 3) e.key: e.value.reduce((a, b) => a + b) / e.value.length},
    mealShare: all == 0 ? {} : {for (final e in byMeal.entries) e.key: e.value / all},
    slips: slips.reversed.toList(),
  );
}
