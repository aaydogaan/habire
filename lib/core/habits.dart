import 'calorie.dart';
import 'store.dart';

/// Kendiliğinden işaretlenen alışkanlıklar kaydından okunur, elle uğraştırmaz.
enum HabitAuto { yok, su, kayit, adim, meyve }

class Habit {
  final String id, name;
  final int perWeek; // 7: her gün
  final HabitAuto auto;
  const Habit(this.id, this.name, {this.perWeek = 7, this.auto = HabitAuto.yok});
  Habit copy({String? name, int? perWeek}) => Habit(id, name ?? this.name, perWeek: perWeek ?? this.perWeek, auto: auto);
  Map<String, dynamic> toJson() => {'i': id, 'n': name, 'w': perWeek, 'a': auto.name};
  factory Habit.fromJson(Map<String, dynamic> j) =>
      Habit(j['i'], j['n'], perWeek: j['w'], auto: HabitAuto.values.asNameMap()[j['a']] ?? HabitAuto.yok);
}

const defaultHabits = [
  Habit('su', 'Su hedefim', auto: HabitAuto.su),
  Habit('kayit', 'Yediklerimi yazdım', auto: HabitAuto.kayit),
  Habit('yuruyus', 'Yürüyüş', auto: HabitAuto.adim),
  Habit('meyve', 'Meyve yedim', auto: HabitAuto.meyve),
  Habit('uyku', 'Erken uyudum'),
  Habit('egzersiz', 'Egzersiz', perWeek: 3),
];

const stepGoal = 10000;

extension HabitStore on Store {
  /// Kaydın kendisi mi tamamladı (elle kaldırılamaz).
  bool autoDone(Habit h, DateTime d) => switch (h.auto) {
        HabitAuto.yok => false,
        HabitAuto.su => waterOn(d) >= waterGoal,
        HabitAuto.kayit => on(d).map((e) => e.meal).where((m) => m != Meal.ara).toSet().length >= 2,
        HabitAuto.adim => (stepsOn(d) ?? 0) >= stepGoal,
        HabitAuto.meyve => on(d).any((e) => e.food.cat == 'meyve'),
      };
  bool habitDone(Habit h, DateTime d) => autoDone(h, d) || (habitLog[dayKey(d)]?.contains(h.id) ?? false);

  void toggleHabit(Habit h, DateTime d) => change(() {
        final l = habitLog[dayKey(d)] ??= [];
        l.contains(h.id) ? l.remove(h.id) : l.add(h.id);
        if (l.isEmpty) habitLog.remove(dayKey(d));
      });

  int habitCount(DateTime d) => habits.where((h) => habitDone(h, d)).length;

  /// O günün haftasında kaç kez yapıldı.
  int habitWeek(Habit h, DateTime d) {
    final s = weekStart(d);
    return [for (var i = 0; i < 7; i++) addDays(s, i)].where((x) => !x.isAfter(now()) && habitDone(h, x)).length;
  }
}
