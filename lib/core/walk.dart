import 'calorie.dart';
import 'habits.dart';
import 'store.dart';

/// Yürüyüşün standart enerji değeri: normal tempo (saatte 4,8 km) 3,5 MET.
/// kcal = MET x kilo x saat. Adım uzunluğu boyun yaklaşık yüzde 41'i.
const walkMet = 3.5, walkSpeed = 4.8;

double stepKm(Profile p, num steps) => steps * p.height * (p.male ? .415 : .413) / 100000;
double walkMinutes(Profile p, num steps) => stepKm(p, steps) / walkSpeed * 60;
double walkKcal(Profile p, double kg, num steps) => walkMet * kg * walkMinutes(p, steps) / 60;

class WalkDay {
  final DateTime day;
  final int steps;
  final double km, kcal, minutes;
  const WalkDay(this.day, this.steps, this.km, this.kcal, this.minutes);
  bool get reached => steps >= stepGoal;
}

extension WalkStore on Store {
  /// O günün yürüyüşü; adım okunmadıysa null. Kilo, o güne yakın tartıdan gelir.
  WalkDay? walkOn(DateTime d) {
    final n = stepsOn(d);
    return n == null ? null : WalkDay(dayOf(d), n, stepKm(profile, n), walkKcal(profile, weightAt(d) ?? weight, n), walkMinutes(profile, n));
  }

  /// Başlangıçtan beri adımı olan günler, yeniden eskiye.
  List<WalkDay> walks({int? last}) {
    final count = daysBetween(startDay, now()) + 1;
    return [for (var i = 0; i < (last == null || last > count ? count : last); i++) if (walkOn(addDays(dayOf(now()), -i)) case final w?) w];
  }
}
