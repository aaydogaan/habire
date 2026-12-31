import 'calorie.dart';
import 'habits.dart';
import 'store.dart';

/// Kalori boya ve kiloya göre: adım uzunluğu boydan, normal tempo (saatte 4,8 km) 3,8 MET.
/// Bu toplam rakamdır; yürümeden de harcanacak dinlenme payını (1 MET) içerir.
/// Mesafe, varsa iPhone'un ölçümüdür.
const walkMet = 3.8, walkSpeed = 4.8;

double stepKm(Profile p, num steps) => steps * p.height * (p.male ? .415 : .413) / 100000;
double walkKcal(double kg, double km) => walkMet * kg * km / walkSpeed;

class WalkDay {
  final DateTime day;
  final int steps;
  final double km, kcal, minutes;
  const WalkDay(this.day, this.steps, this.km, this.kcal, this.minutes);
  /// Yürüyüşün, oturmaya göre eklediği kısım. Açık hesabına yalnızca bu girer.
  double get extra => kcal * (walkMet - 1) / walkMet;
  bool get reached => steps >= stepGoal;
}

extension WalkStore on Store {
  /// O günün yürüyüşü; adım okunmadıysa null. Kilo, o güne yakın tartıdan gelir.
  WalkDay? walkOn(DateTime d) {
    final n = stepsOn(d), k = dayKey(d);
    if (n == null) return null;
    final km = stepKm(profile, n);
    return WalkDay(dayOf(d), n, kmBy[k] ?? km, walkKcal(weightAt(d) ?? weight, km), km / walkSpeed * 60);
  }

  /// Başlangıçtan beri adımı olan günler, yeniden eskiye.
  List<WalkDay> walks({int? last}) {
    final count = daysBetween(startDay, now()) + 1;
    return [for (var i = 0; i < (last == null || last > count ? count : last); i++) if (walkOn(addDays(dayOf(now()), -i)) case final w?) w];
  }

  /// Günlük yakımın içinde varsayılan yürüyüş: 10 bin adımın sendeki karşılığı.
  /// Yakım tartıya göre düzeltildiyse o düzeltme gerçek ortalamanı zaten içerir.
  double get plannedWalk {
    final l = [for (var i = 1; i <= 30; i++) if (walkOn(addDays(dayOf(now()), -i)) case final w? when w.steps >= 1000) w];
    final ten = walkKcal(weight, stepKm(profile, stepGoal)) * (walkMet - 1) / walkMet;
    return adjustment == 0 || l.isEmpty ? ten : l.fold(0.0, (a, w) => a + w.extra) / l.length;
  }

  /// O günün gerçek yakımı: varsayılan yürüyüş çıkar, gerçeği girer.
  double burnOn(DateTime d) => switch (walkOn(d)) { final w? => burn - plannedWalk + w.extra, null => burn };

  Balance? balanceOn(DateTime d) {
    final e = eatenOn(d);
    if (e == null) return null;
    final p = plannedWalk, w = walkOn(d);
    return Balance(rest: burn - p, walk: w?.extra ?? p, plannedWalk: p, eaten: e, measured: w != null);
  }
}

class Balance {
  final double rest, walk, plannedWalk, eaten;
  final bool measured;
  const Balance({required this.rest, required this.walk, required this.plannedWalk, required this.eaten, required this.measured});
  /// Ekrandaki satırlar toplanınca aynı sayı çıksın diye yuvarlanmışlardan.
  double get gap => (rest.round() + walk.round() - eaten.round()).toDouble();
}
