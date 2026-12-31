import 'calorie.dart';
import 'habits.dart';
import 'stats.dart';
import 'store.dart';

/// Neden yedin? Öğün başına, isteğe bağlı.
enum Reason {
  aclik('Acıktım'), canim('Canım istedi'), sikildim('Sıkıldım'), stres('Stresliydim'), arkadas('Arkadaşlarla'), aliskanlik('Alışkanlık');

  final String label;
  const Reason(this.label);
}

class MealMood {
  final Reason? reason;
  final int? hunger, fullness; // 1-5
  final bool out; // dışarıda yendi
  const MealMood({this.reason, this.hunger, this.fullness, this.out = false});
  bool get isEmpty => reason == null && hunger == null && fullness == null && !out;
  Map<String, dynamic> toJson() => {if (reason != null) 'r': reason!.name, if (hunger != null) 'h': hunger, if (fullness != null) 'f': fullness, if (out) 'o': true};
  factory MealMood.fromJson(Map j) => MealMood(reason: Reason.values.asNameMap()[j['r']], hunger: j['h'], fullness: j['f'], out: j['o'] == true);
}

/// Tartı gününden önceki 7 günün özeti.
class WeekReport {
  final DateTime anchor, from, to; // anchor: raporun hazırlandığı tartı günü
  final int week, days; // days: başlangıçtan sonrasına düşen gün sayısı
  final double? weightNow, weightBefore;
  final int? steps;
  final double? avgSteps, avgWater, avgSleep, avgKcal, avgDeficit, avgProtein;
  final int logged, eatenOut, exercise, waterDays, lateDays;
  final List<String> notes;
  final String next;
  const WeekReport({required this.anchor, required this.from, required this.to, required this.week, required this.days,
    this.weightNow, this.weightBefore, this.steps, this.avgSteps, this.avgWater, this.avgSleep, this.avgKcal, this.avgDeficit,
    this.avgProtein, required this.logged, required this.eatenOut, required this.exercise, required this.waterDays,
    required this.lateDays, this.notes = const [], this.next = ''});
  double? get change => weightNow == null || weightBefore == null ? null : weightNow! - weightBefore!;
}

/// Rapor günleri, yeniden eskiye. Haftada iki tartı varsa rapor ilkinde hazırlanır.
List<DateTime> reportDays(Store s) {
  final day = s.weighDays.reduce((a, b) => a < b ? a : b), today = dayOf(s.now());
  var d = today;
  while (d.weekday != day) {
    d = addDays(d, -1);
  }
  final out = <DateTime>[];
  while (daysBetween(dayOf(s.startDay), d) >= 3) {
    out.add(d);
    d = addDays(d, -7);
  }
  return out;
}

const _dayNames = ['pazartesi', 'salı', 'çarşamba', 'perşembe', 'cuma', 'cumartesi', 'pazar'];
String _count(int n) => const {1: 'Bir', 2: 'İki', 3: 'Üç', 4: 'Dört', 5: 'Beş', 6: 'Altı', 7: 'Yedi'}[n] ?? '$n';

double? _avg(Iterable<num> l) => l.isEmpty ? null : l.fold<double>(0, (a, b) => a + b) / l.length;

WeekReport reportFor(Store s, DateTime anchor) {
  final now = _raw(s, anchor), before = _raw(s, addDays(anchor, -7));
  final (notes, next) = _read(s, now, before);
  return WeekReport(anchor: now.anchor, from: now.from, to: now.to, week: now.week, days: now.days, weightNow: now.weightNow,
      weightBefore: now.weightBefore, steps: now.steps, avgSteps: now.avgSteps, avgWater: now.avgWater, avgSleep: now.avgSleep,
      avgKcal: now.avgKcal, avgDeficit: now.avgDeficit, avgProtein: now.avgProtein, logged: now.logged, eatenOut: now.eatenOut,
      exercise: now.exercise, waterDays: now.waterDays, lateDays: now.lateDays, notes: notes, next: next);
}

List<DateTime> _span(Store s, DateTime from) =>
    [for (var i = 0; i < 7; i++) addDays(from, i)].where((d) => !d.isBefore(dayOf(s.startDay))).toList();

/// Gece atıştırması yalnızca o gece yazılmışsa sayılır; sonradan eklenen öğünün saati gerçek değildir.
bool _late(Entry e) {
  final typed = int.tryParse(e.id.split('-').first);
  if (typed == null || dayKey(DateTime.fromMicrosecondsSinceEpoch(typed)) != dayKey(e.at)) return false;
  return e.at.hour >= 22 && (e.meal == Meal.ara || e.food.treat);
}

WeekReport _raw(Store s, DateTime anchor) {
  final from = addDays(anchor, -7), to = addDays(anchor, -1), days = _span(s, from);
  final log = s.weightLog;
  double? last(DateTime until, DateTime after) {
    final k = log.keys.where((d) => !d.isAfter(until) && d.isAfter(after)).toList()..sort();
    return k.isEmpty ? null : log[k.last];
  }
  final steps = days.map(s.stepsOn).whereType<int>().toList();
  final full = [for (final d in days) if (const {DayState.payinda, DayState.fire}.contains(dayState(s, d))) d];
  final burn = tdee(s.profile, s.weight, s.now()) + s.adjustment;
  final ex = s.habits.where((h) => h.id == 'egzersiz').firstOrNull;
  return WeekReport(
    anchor: anchor, from: from, to: to, days: days.length,
    week: (daysBetween(dayOf(s.startDay), to) ~/ 7) + 1,
    weightNow: last(anchor, addDays(from, 1)), weightBefore: last(addDays(from, 1), addDays(from, -6)),
    steps: steps.length < 4 ? null : steps.reduce((a, b) => a + b), avgSteps: steps.length < 4 ? null : _avg(steps),
    avgWater: _avg(days.map(s.waterOn).where((w) => w > 0)), avgSleep: _avg(days.map((d) => s.sleepBy[dayKey(d)]).whereType<int>()),
    avgKcal: _avg(full.map((d) => s.eatenOn(d)!)), avgDeficit: full.isEmpty ? null : burn - _avg(full.map((d) => s.eatenOn(d)!))!,
    avgProtein: _avg(full.map(s.proteinOn)),
    logged: days.where((d) => s.on(d).isNotEmpty).length,
    eatenOut: [for (final d in days) for (final m in Meal.values) if (s.mood(d, m).out && s.meal(d, m).isNotEmpty) 1].length,
    exercise: ex == null ? 0 : days.where((d) => s.habitDone(ex, d)).length,
    waterDays: days.where((d) => s.waterOn(d) >= s.waterGoal).length,
    lateDays: days.where((d) => s.on(d).any(_late)).length,
  );
}

/// Dikkat çekenler ve tek küçük öneri. Yalnızca kayıtta yeterince dayanağı olan cümle kurulur.
(List<String>, String) _read(Store s, WeekReport a, WeekReport b) {
  final days = _span(s, a.from), out = <String>[];
  double? walk;
  if (a.avgSteps != null && b.avgSteps != null && b.avgSteps! > 0) {
    walk = (a.avgSteps! / b.avgSteps! - 1) * 100;
    if (walk.abs() >= 5) out.add('Geçen haftaya göre %${walk.abs().round()} ${walk > 0 ? 'daha fazla' : 'daha az'} yürüdün.');
  }
  if (a.avgSteps != null) {
    final top = days.where((d) => s.stepsOn(d) != null).reduce((x, y) => s.stepsOn(x)! >= s.stepsOn(y)! ? x : y);
    out.add('En hareketli günün ${_dayNames[top.weekday - 1]} oldu.');
  }
  if (a.lateDays >= 2) out.add('${_count(a.lateDays)} akşam 22.00\'den sonra atıştırmalık yazdın.');
  if (a.waterDays >= 1) out.add('Su hedefini ${_count(a.waterDays).toLowerCase()} gün tamamladın.');
  final reasons = <Reason, int>{};
  for (final d in days) {
    for (final m in Meal.values) {
      if (s.mood(d, m).reason case final r? when r != Reason.aclik) reasons[r] = (reasons[r] ?? 0) + 1;
    }
  }
  if (reasons.isNotEmpty) {
    final r = reasons.entries.reduce((x, y) => x.value >= y.value ? x : y);
    if (r.value >= 2) out.add('${_count(r.value)} öğünde sebep olarak "${r.key.label}" seçtin.');
  }
  final full = [for (final d in days) if (const {DayState.payinda, DayState.fire}.contains(dayState(s, d))) d];
  final we = full.where((d) => d.weekday >= 6), wd = full.where((d) => d.weekday < 6);
  if (we.isNotEmpty && wd.length >= 3) {
    final x = _avg(we.map((d) => s.eatenOn(d)!))!, y = _avg(wd.map((d) => s.eatenOn(d)!))!;
    if (x > y * 1.15) out.add('Hafta sonu, hafta içinden günde ${((x - y) / 10).round() * 10} kcal fazla yedin.');
  }
  if (out.length < 2 && a.avgProtein != null) out.add('Günde ortalama ${a.avgProtein!.round()} g protein aldın.');
  final water = s.water.isNotEmpty;
  final next = a.logged < a.days * .7 ? 'Bir gün fazla yazmayı dene. Eksik yazmak da sayılır.'
      : a.lateDays >= 3 ? 'Bir akşam 22.00\'den sonrasını sadece çayla geçirmeyi dene.'
      : (a.avgProtein ?? s.proteinGoal) < s.proteinGoal * .8 ? 'Kahvaltıya bir yumurta ya da bir kase yoğurt eklemeyi dene.'
      : walk != null && walk <= -10 ? 'Üç gün, öğle yemeğinden sonra on dakika yürümeyi dene.'
      : water && a.waterDays < 4 ? 'Masana bir şişe su koy, su hedefini bir gün daha tuttur.'
      : a.avgSleep != null && a.avgSleep! < 390 ? 'Bir akşam yarım saat erken yatmayı dene.'
      : 'Yeni bir şey eklemene gerek yok, bu düzeni koru.';
  return (out.take(4).toList(), next);
}
