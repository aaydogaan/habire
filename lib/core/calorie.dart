import 'dart:math';

class Profile {
  final DateTime birth;
  final bool male;
  final double height, startWeight, goalWeight;
  final double deficit; // günlük kalori açığı
  final String name;
  const Profile({this.name = '', this.deficit = 600, required this.birth, required this.male, required this.height,
    required this.startWeight, required this.goalWeight});

  int ageAt(DateTime d) {
    final had = d.month > birth.month || (d.month == birth.month && d.day >= birth.day);
    return d.year - birth.year - (had ? 0 : 1);
  }

  Map<String, dynamic> toJson() => {'b': birth.toIso8601String(), 'm': male, 'h': height,
    's': startWeight, 'g': goalWeight, 'n': name, 'x': deficit};
  Profile copy({String? name, double? deficit, DateTime? birth, bool? male, double? height, double? startWeight, double? goalWeight}) => Profile(
      name: name ?? this.name, deficit: deficit ?? this.deficit, birth: birth ?? this.birth, male: male ?? this.male,
      height: height ?? this.height, startWeight: startWeight ?? this.startWeight, goalWeight: goalWeight ?? this.goalWeight);
  factory Profile.fromJson(Map<String, dynamic> j) => Profile(birth: DateTime.parse(j['b']), male: j['m'],
      height: (j['h'] as num).toDouble(), startWeight: (j['s'] as num).toDouble(),
      goalWeight: (j['g'] as num).toDouble(), name: j['n'] ?? '', deficit: (j['x'] as num?)?.toDouble() ?? 600);
}

DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);
int daysBetween(DateTime a, DateTime b) =>
    DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
String dayKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
DateTime weekStart(DateTime d) => addDays(d, 1 - d.weekday);

/// Mifflin-St Jeor.
double bmr(Profile p, double kg, DateTime now) =>
    10 * kg + 6.25 * p.height - 5 * p.ageAt(now) + (p.male ? 5 : -161);

/// 1.5: günde ~10 bin adım ve hafif dambıl. Adımlar buna dahil, ayrıca eklenmez.
double tdee(Profile p, double kg, DateTime now) => (bmr(p, kg, now) * 1.5 / 50).round() * 50.0;

const kcalPerKg = 7700.0;

double dailyTarget(Profile p, double kg, DateTime now, {double adjustment = 0}) {
  final burn = tdee(p, kg, now) + adjustment;
  final deficit = kg > p.goalWeight ? p.deficit : 0;
  return max((burn - deficit) / 50, (bmr(p, kg, now) / 50).ceilToDouble()).round() * 50.0;
}

/// Haftalık bütçeden bugüne düşen pay. Hiç kayıt olmayan geçmiş gün hedefte yenmiş
/// sayılır; yazmamak bugüne bedava kalori kazandırmaz. Alt sınır, fazla kaçan bir günün
/// ertesi günleri aç bırakmasını engeller.
double allowanceFor(DateTime day, double target, double floor, double? Function(DateTime) eatenOn) {
  final start = weekStart(day);
  final index = day.weekday - 1;
  var spent = 0.0;
  for (var i = 0; i < index; i++) {
    spent += eatenOn(addDays(start, i)) ?? target;
  }
  final share = (target * 7 - spent) / (7 - index);
  return (share.clamp(max(floor, target - 350), target + 300) / 10).round() * 10.0;
}

/// Kilo kayıtlarının günlük eğimi (kg/gün). Güvenilir değilse null.
double? weightSlope(Map<DateTime, double> w, {int minSpan = 14, int minCount = 5}) {
  if (w.length < minCount) return null;
  final days = w.keys.toList()..sort();
  if (daysBetween(days.first, days.last) < minSpan) return null;
  final xs = days.map((d) => daysBetween(days.first, d).toDouble()).toList();
  final ys = days.map((d) => w[d]!).toList();
  final mx = xs.reduce((a, b) => a + b) / xs.length, my = ys.reduce((a, b) => a + b) / ys.length;
  var num = 0.0, den = 0.0;
  for (var i = 0; i < xs.length; i++) {
    num += (xs[i] - mx) * (ys[i] - my);
    den += (xs[i] - mx) * (xs[i] - mx);
  }
  return den == 0 ? null : num / den;
}

/// Gerçek gidişe göre yakım düzeltmesi. Farkın yarısı alınır, ±300 ile sınırlıdır.
double? burnAdjustment({required double? slope, required double avgIntake, required double formulaBurn}) {
  if (slope == null) return null;
  final observed = avgIntake - slope * kcalPerKg;
  return (((observed - formulaBurn) * .5).clamp(-300.0, 300.0) / 10).round() * 10.0;
}

/// Hedefe varış. Kilo düştükçe yakım azaldığı için plan süresine %15 pay eklenir.
DateTime? arrival(double now, double goal, DateTime today, double? slope, {double deficit = 600}) {
  if (now <= goal) return today;
  final perDay = slope == null ? deficit / kcalPerKg / 1.15 : -slope;
  if (perDay < .01) return null;
  return addDays(today, ((now - goal) / perDay).round());
}

enum Verdict { ye, yarim, dur, acsan }

/// "Yesem mi?" kararı tamamen telefonda verilir.
Verdict decide({required double kcal, required bool treat, required double left,
    required int treatsThisWeek, required int treatLimit}) {
  if (treat && treatsThisWeek >= treatLimit) return Verdict.dur;
  if (kcal <= left) return Verdict.ye;
  if (!treat) return Verdict.acsan;
  if (kcal / 2 <= left) return Verdict.yarim;
  return Verdict.dur;
}

/// Günlük tartı oynamasını yumuşatan üstel ortalama (yaklaşık bir haftalık pencere).
Map<DateTime, double> weightTrend(Map<DateTime, double> w) {
  final days = w.keys.toList()..sort();
  final out = <DateTime, double>{};
  double? t;
  DateTime? prev;
  for (final d in days) {
    if (t == null) {
      t = w[d]!;
    } else {
      final a = 1 - pow(.74, daysBetween(prev!, d)).toDouble();
      t = t + (w[d]! - t) * a;
    }
    prev = d;
    out[d] = t;
  }
  return out;
}
