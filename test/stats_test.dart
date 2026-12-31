import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:habire/core/calorie.dart';
import 'package:habire/core/food.dart';
import 'package:habire/core/reminders.dart';
import 'package:habire/core/stats.dart';
import 'package:habire/core/store.dart';
import 'core_test.dart' show small;

void main() {
  final now = DateTime(2026, 12, 31, 13); // perşembe
  const food = Food(id: 'x', name: 'Yemek', kcal: 100);
  const big = Food(id: 'y', name: 'Pasta', kcal: 100, treat: true);

  Store make() {
    var t = now;
    final s = Store(clock: () => t, foods: small())..startedAt = '2026-12-21';
    void eat(int day, double kcal, [Food f = food]) {
      t = DateTime(2026, 12, day, 13);
      s.add([Portion(f, kcal, gramUnit)], meal: Meal.ogle, day: t);
      t = now;
    }
    eat(21, 2000);
    eat(22, 2000);
    eat(23, 1900);
    eat(23, 900, big); // fire
    eat(24, 400); // eksik
    // 25 boş
    for (final d in [26, 27, 28, 29, 30]) {
      eat(d, 1800);
    }
    eat(31, 500); // bugün, sürüyor
    return s;
  }

  test('günler doğru sınıflanır', () {
    final s = make();
    expect(dayState(s, DateTime(2026, 12, 21)), DayState.payinda);
    expect(dayState(s, DateTime(2026, 12, 23)), DayState.fire);
    expect(dayState(s, DateTime(2026, 12, 24)), DayState.eksik);
    expect(dayState(s, DateTime(2026, 12, 25)), DayState.bos);
    expect(dayState(s, now), DayState.suruyor);
    expect(s.dayNumber, 11);
  });

  test('özet bugünü ve eksik günleri ortalamaya katmaz', () {
    final x = statsFor(make());
    expect((x.days, x.within, x.over, x.partial, x.missing), (10, 7, 1, 1, 1));
    expect(x.avgKcal, closeTo((2000 * 2 + 2800 + 1800 * 5) / 8, .01));
    expect(x.deficit, closeTo(2650 * 8 - 15800, .01));
    expect(x.avgDeficit, closeTo((2650 * 8 - 15800) / 8, .01));
    expect(x.expectedKg, null);
    expect(x.slips.single.foods.first, 'Yemek');
    expect(x.slips.single.excess, greaterThan(600));
    expect(x.mealShare[Meal.ogle], 1);
    expect(statsFor(make(), last: 7).days, 7);
  });

  test('hedef sonradan değişince geçmiş günlerin sonucu değişmez', () {
    final s = make();
    final before = [for (var d = 21; d <= 30; d++) dayState(s, DateTime(2026, 12, d))];
    s.change(() => s.profile = s.profile.copy(deficit: 400));
    expect([for (var d = 21; d <= 30; d++) dayState(s, DateTime(2026, 12, d))], before);
  });

  test('tartı karşılaştırması bir haftadan kısa farkı göstermez', () {
    final s = make();
    s.weights = {'2026-12-28': 83, '2026-12-30': 82};
    expect(statsFor(s).actualKg, null);
    s.weights = {'2026-12-21': 83, '2026-12-30': 82};
    final x = statsFor(s);
    expect(x.actualKg, lessThan(0));
    // 21-29 arası 7 tam gün, 9 takvim gününe ölçeklenir.
    expect(x.expectedKg, closeTo(-(2650 * 7 - 2000 * 2 - 2800 - 1800 * 4) / 7 * 9 / 7700, .001));
  });

  test('gün içinde hedef değişince bugünün payı da yenilenir', () {
    final s = make();
    s.change(() => s.profile = s.profile.copy(deficit: 400));
    expect(s.budgets['2026-12-31'], s.allowance(now));
  });

  test('payı saklanmamış eski kayıt yeni açıkla fire olmaz', () {
    final s = make();
    final j = s.toJson()..remove('budgets');
    final p = Map<String, dynamic>.from(j['profile'])..remove('x');
    final entry = (j['entries'] as List).first;
    final t = Store(clock: () => now, foods: small());
    expect(t.import(jsonEncode({...j, 'profile': p, 'entries': [{...entry, 'd': '2026-12-21T13:00:00.000', 'q': 2240.0}]})), true);
    expect(t.target, 2050);
    expect(dayState(t, DateTime(2026, 12, 21)), DayState.payinda); // o günkü pay 2150, %5 tolerans
  });

  test('başlangıçtan önceye yazılan gün başlangıcı geri çekmez', () {
    final s = make();
    s.add([const Portion(food, 1900, gramUnit)], meal: Meal.ogle, day: DateTime(2026, 12, 18));
    expect(s.startedAt, '2026-12-21');
  });

  test('kaçan tartı hatırlatılır', () {
    final s = make()..weighDays = [2];
    expect(s.missedWeigh, DateTime(2026, 12, 29));
    s.setWeight(82);
    expect(s.missedWeigh, null);
  });

  test('yeni kullanıcıda boş özet', () {
    final x = statsFor(Store(clock: () => now, foods: small()));
    expect((x.days, x.complete, x.avgKcal), (0, 0, null));
  });

  test('tartıya kalan gün', () {
    final s = make()..weighDays = [1, 4];
    expect(s.daysToWeigh, 0);
    s.setWeight(82.5);
    expect(s.daysToWeigh, 4); // pazartesi
    s.weighDays = [4];
    expect(s.daysToWeigh, 7);
  });

  test('bildirimler: haftada bir gün', () {
    final l = weighReminders(now: now, days: [1], minute: 480, weighedToday: false, weeks: 1);
    expect(l.map((r) => (r.at, r.title)).toList(), [
      (DateTime(2027, 1, 1, 12), 'Tartıya 3 gün kaldı'),
      (DateTime(2027, 1, 3, 20), 'Yarın tartı günü'),
      (DateTime(2027, 1, 4, 8), 'Günaydın'),
    ]);
  });
  test('bildirimler: iki gün sıkışıksa 3 gün kala atlanır, tartıldıysan bugün susar', () {
    final l = weighReminders(now: DateTime(2026, 12, 31, 6), days: [1, 4], minute: 480, weighedToday: true, weeks: 1);
    expect(l.any((r) => r.title.contains('3 gün')), false);
    expect(l.first.at, DateTime(2027, 1, 3, 20));
    expect(weighReminders(now: DateTime(2026, 12, 31, 6), days: [1, 4], minute: 480, weighedToday: false, weeks: 1).first.at, DateTime(2026, 12, 31, 8));
  });
  test('5 haftada iOS sınırının altında kalır', () {
    expect(weighReminders(now: now, days: [1, 5], minute: 480, weighedToday: false).length, lessThan(40));
  });
  test('izin olmayan cihaz hatırlatma seçimini kapatmaz; geri yüklerken izin sorulur', () async {
    var asked = 0, allow = false;
    final s = make()
      ..hasPermission = (() async => allow)
      ..askPermission = () async {
        asked++;
        return allow;
      };
    final j = jsonEncode({...s.snapshot(), 'remind': true});
    expect(s.import(j), true);
    await Future<void>.delayed(Duration.zero);
    expect((asked, s.remind, s.remindBlocked, s.snapshot()['remind']), (1, true, true, true));
    allow = true;
    await s.checkReminders();
    expect((asked, s.remindBlocked), (1, false));
  });

  test('açık seçimi hedefi ve varışı değiştirir', () {
    final s = make();
    expect(s.target, 2050);
    s.change(() => s.profile = s.profile.copy(deficit: 500));
    expect(s.target, 2150);
    expect(dailyTarget(s.profile.copy(deficit: 1500), 83, now) >= bmr(s.profile, 83, now), true);
  });
}
