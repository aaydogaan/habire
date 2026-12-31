import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:habire/core/calorie.dart';
import 'package:habire/core/facts.dart';
import 'package:habire/core/food.dart';
import 'package:habire/core/habits.dart';
import 'package:habire/core/journey.dart';
import 'package:habire/core/patterns.dart';
import 'package:habire/core/pdf.dart';
import 'package:habire/core/reminders.dart';
import 'package:habire/core/report.dart';
import 'package:habire/core/steps.dart';
import 'package:habire/core/store.dart';
import 'package:habire/core/walk.dart';
import 'package:habire/ui/report_page.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'core_test.dart' show small;

final now = DateTime(2026, 12, 31, 13); // perşembe

/// Altı haftalık dolu kayıt: 95'ten 89,4'e.
void fill(Store s) => s.change(() {
      s.profile = s.profile.copy(startWeight: 95, goalWeight: 80, name: 'Deneme');
      s.startedAt = '2026-11-19'; // 42 gün önce
      s.weighDays = [4];
      const kg = [95.0, 94.1, 93.0, 92.2, 91.3, 90.2, 89.4];
      s.weights = {for (var i = 0; i < 7; i++) dayKey(addDays(DateTime(2026, 11, 19), i * 7)): kg[i]};
      s.weighNotes = {'2026-12-24': 'Az uyudum'};
      final f = small();
      for (var i = 1; i <= 42; i++) {
        final d = addDays(DateTime(2026, 12, 31), -i), k = dayKey(d);
        if (i != 3) {
          for (final (m, g) in [(Meal.kahvalti, 400.0), (Meal.ogle, 700.0), (Meal.aksam, 700.0)]) {
            s.entries.add(Entry('x$i${m.name}', d.add(const Duration(hours: 13)), m, Portion(f[1], g / 1.65, gramUnit)));
          }
        }
        s.stepsBy[k] = (i <= 7 ? 9000 : 8000) + (d.weekday == 6 ? 4000 : 0);
        s.water[k] = i.isEven ? 2250 : 1500;
        s.sleepBy[k] = 430;
        if (i % 3 == 0) s.habitLog[k] = ['egzersiz', 'uyku'];
        if (i % 2 == 0) s.moods['${k}_aksam'] = const MealMood(reason: Reason.sikildim, hunger: 2, out: true);
      }
      s.measures = {'2026-11-19': {'bel': 98.0}, '2026-12-20': {'bel': 94.5, 'kol': 33.0}};
      s.photos = {'govde_2026-11-19_on', 'govde_2026-12-20_on', 'govde_2026-12-20_yan'};
      s.dayNotes = {'2026-12-30': 'Güzel gündü'};
    });

Store full() {
  final s = Store(clock: () => now, foods: small())..started = true;
  fill(s);
  return s;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => initializeDateFormatting('tr'));

  test('ilerleme tablosu', () {
    final j = Journey(full());
    expect((j.start, j.now, j.goal), (95, 89.4, 80));
    expect(j.lost, closeTo(5.6, .001));
    expect(j.left, closeTo(9.4, .001));
    expect(j.percent, closeTo(37.33, .01));
    expect(full().dayNumber, 43);
    expect(j.change(7), closeTo(-.8, .001));
    expect(j.change(30), closeTo(89.4 - 93.0, .001)); // 28 gün önceki tartı
    expect(j.weekly(null), closeTo(-.94, .03));
  });

  test('hedef tahmini aralıktır; veri azsa ve düz gidiyorsa tarih verilmez', () {
    final f = Journey(full()).forecast;
    expect(f.state, ForecastState.var_);
    expect(f.from, inInclusiveRange(8, 10));
    expect(f.to, inInclusiveRange(f.from + 1, 13));
    final s = full()..weights = {'2026-12-24': 90, '2026-12-31': 89};
    expect(Journey(s).forecast.state, ForecastState.veriAz);
    s.weights = {for (var i = 0; i < 6; i++) dayKey(addDays(now, -i * 7)): 89.4 + (i.isEven ? .1 : 0)};
    expect(Journey(s).forecast.state, ForecastState.sabit);
    s.weights = {for (var i = 0; i < 6; i++) dayKey(addDays(now, -i * 7)): 79.0};
    expect(Journey(s).forecast.state, ForecastState.hedefte);
  });

  test('haftalık rapor', () {
    final s = full(), days = reportDays(s);
    expect(days.first, DateTime(2026, 12, 31));
    expect(days.length, 6);
    final r = reportFor(s, days.first);
    expect((r.week, r.days, r.logged), (6, 7, 6));
    expect(r.change, closeTo(-.8, .001));
    expect(r.steps, 7 * 9000 + 4000);
    expect(r.avgWater, closeTo((1500 * 4 + 2250 * 3) / 7, .01));
    expect((r.eatenOut, r.exercise, r.waterDays), (3, 2, 3));
    expect(r.notes.first, contains('%'));
    expect(r.notes, contains('En hareketli günün cumartesi oldu.'));
    expect(r.notes, contains('Üç öğünde sebep olarak "Sıkıldım" seçtin.'));
    expect(r.next, isNotEmpty);
    expect(reportHeadline(r), 'Geçen haftaya göre 800 gram azaldın.');
    expect(reportRows(r, reportFor(s, days[1])).first, ('Kilo değişimi', '−0,8 kg', '−1,1 kg'));
  });

  test('ilk günlerde rapor yok, boş haftada uydurma cümle yok', () {
    final s = Store(clock: () => now, foods: small())..startedAt = '2026-12-30'..weighDays = [4];
    expect(reportDays(s), isEmpty);
    s.startedAt = '2026-12-20';
    final r = reportFor(s, reportDays(s).first);
    expect(r.notes, isEmpty);
    expect((r.steps, r.avgWater, r.change), (null, null, null));
    expect(reportRows(r, null).map((x) => x.$1), ['Yemek yazılan gün']);
  });

  test('PDF Türkçe harflerle üretilir', () async {
    final s = full(), r = reportFor(s, reportDays(s).first);
    final b = await reportPdf(name: 'Şükrü Iğdır', r: r, headline: reportHeadline(r), rows: reportRows(r, null));
    expect(latin1.decode(b.sublist(0, 5)), '%PDF-');
    expect(b.length, greaterThan(8000));
    // Dolu bir hafta tek sayfaya sığar; uzarsa kırpılmaz, ikinci sayfaya geçer.
    int pages(List<int> x) => RegExp(r'/Type\s*/Page\b').allMatches(latin1.decode(x)).length;
    expect(pages(b), 1);
    final many = [for (var i = 0; i < 40; i++) ('Satır $i', '1', null as String?)];
    expect(pages(await reportPdf(name: '', r: r, headline: 'x', rows: many)), greaterThan(1));
  });

  test('alışkanlıklar: kendiliğinden ve elle', () {
    final s = full(), d = DateTime(2026, 12, 30);
    Habit h(String id) => s.habits.firstWhere((x) => x.id == id);
    expect((s.habitDone(h('kayit'), d), s.habitDone(h('meyve'), d), s.habitDone(h('uyku'), d)), (true, false, false));
    s.checkHabit(h('uyku'), d);
    s.checkHabit(h('uyku'), d);
    expect(s.habitLog['2026-12-30'], ['uyku']);
    expect(s.autoDone(h('su'), DateTime(2026, 12, 29)), true); // 2.250 ml
    expect(s.autoDone(h('yuruyus'), DateTime(2026, 12, 26)), true); // cumartesi 13.000
    expect(s.habitWeek(h('egzersiz'), DateTime(2026, 12, 31)), 1);
  });

  test('uyku: çakışan kayıtlar iki kez sayılmaz, uyanılan güne yazılır', () {
    final m = sleepByDay([
      (DateTime(2026, 12, 30, 23, 30), DateTime(2026, 12, 31, 3)),
      (DateTime(2026, 12, 31, 2), DateTime(2026, 12, 31, 7)), // saat ve telefon çakışıyor
      (DateTime(2026, 12, 31, 14), DateTime(2026, 12, 31, 14, 30)),
      (DateTime(2026, 12, 29, 1), DateTime(2026, 12, 29, 8)),
    ]);
    expect(m, {'2026-12-31': 450 + 30, '2026-12-29': 420});
  });

  test('yeni alanlar saklanır, eski kayıt sorunsuz açılır', () {
    final s = full(), t = Store(clock: () => now, foods: small());
    expect(t.import(jsonEncode(s.snapshot())), true);
    // Paylar açılışta eski günler için dondurulur, gerisi birebir aynı olmalı.
    final a = jsonDecode(jsonEncode(t.snapshot())) as Map, b = jsonDecode(jsonEncode(s.snapshot())) as Map;
    for (final k in b.keys.where((k) => k != 'budgets')) {
      expect(jsonEncode(a[k]) == jsonEncode(b[k]), true, reason: '$k');
    }
    final old = s.snapshot()..removeWhere((k, _) => const {'stepsBy', 'kmBy', 'sleepBy', 'water', 'waterGoal', 'weighNotes', 'dayNotes', 'moods', 'measures', 'habits', 'habitLog', 'photoRemind', 'askOk'}.contains(k));
    final u = Store(clock: () => now, foods: small());
    expect(u.import(jsonEncode(old)), true);
    expect((u.habits.length, u.waterGoal, u.askOk), (6, 2000, false));
  });

  test('yürüyüş kalorisi: 10 bin adım, 83 kilo, 170 cm', () {
    final s = Store(clock: () => now, foods: small())..startedAt = '2026-12-30'..stepsBy = {'2026-12-31': 10000, '2026-12-01': 4000};
    final w = s.walkOn(now)!;
    expect(w.km, closeTo(7.06, .01));
    expect(w.minutes, closeTo(88.2, .1));
    expect(w.kcal, closeTo(464, 1));
    expect(s.walks().length, 1); // başlangıçtan öncesi sayılmaz
  });

  test('eski güne yemek yazmak başlangıcı geri kaydırmaz', () {
    final s = Store(clock: () => now, foods: small())..startedAt = '2026-12-31';
    s.add([Portion.standard(small().first)], meal: Meal.ogle, day: DateTime(2026, 12, 30));
    expect(s.startDay, DateTime(2026, 12, 31));
  });

  test("yürüyüş kalorisi boy ve kilodan, mesafe iPhone'dan; açığa iki kez eklenmez", () {
    final s = Store(clock: () => now, foods: small())..startedAt = '2026-12-31'..weights = {'2026-12-31': 83};
    s.stepsBy = {'2026-12-31': 10471};
    s.kmBy = {'2026-12-31': 6.10};
    final w = s.walkOn(now)!;
    expect((w.steps, w.km), (10471, 6.10)); // mesafe iPhone'dan
    expect(w.kcal, inInclusiveRange(470, 515)); // kalori boy ve kilodan
    expect(w.kcal, closeTo(485, 1));
    expect(s.balanceOn(now), null); // yemek yok, hesap da yok
    s.change(() => s.entries.add(Entry('a', now, Meal.ogle, Portion(small()[1], 2050 / small()[1].kcal * 100, gramUnit))));
    final b = s.balanceOn(now)!;
    expect(s.target, 2050);
    expect(b.plannedWalk, closeTo(342, 1));
    expect(b.gap, closeTo(616, 2)); // 600 + plandan fazla 471 adım, 1.085 değil
    s.stepsBy = {'2026-12-31': 20942};
    expect(s.balanceOn(now)!.gap, closeTo(974, 3)); // iki katı yürüyünce açık gerçekten büyür
    s.stepsBy = {};
    expect(s.balanceOn(now)!.gap, 600);
    expect(s.target, 2050); // yeme payı yürüyüşle oynamaz
  });

  test('kilo kilidi: tartı günü, tartıldıktan sonra ve kaçırılan gün', () {
    Store at(DateTime d, Map<String, double> w) => Store(clock: () => d, foods: small())..startedAt = '2026-12-10'..weighDays = [3]..weights = w;
    expect(at(DateTime(2026, 12, 30), {'2026-12-23': 82}).canWeigh, true); // çarşamba
    expect(at(DateTime(2026, 12, 30), {'2026-12-30': 82}).canWeigh, false);
    expect(at(DateTime(2027, 1, 1), {'2026-12-30': 82}).canWeigh, false);
    expect(at(DateTime(2027, 1, 1), {'2026-12-23': 82}).canWeigh, true); // kaçırdı, telafi
    expect(at(DateTime(2027, 1, 1), {'2026-12-30': 82}).nextWeigh, DateTime(2027, 1, 6));
  });

  test('ara duraklar: geçilen tarih ve kalan süre', () {
    final j = Journey(full());
    expect(j.reached(92.2), DateTime(2026, 12, 10));
    expect(j.reached(85), null);
    expect(j.forecastTo(88).to, lessThan(j.forecast.to));
  });

  test('örüntü: yeterli veri ve belirgin fark yoksa susar', () {
    final s = full();
    expect(findingsFor(Store(clock: () => now, foods: small())), isEmpty);
    // Her gün aynı kalori: hafta sonu ya da uyku üstüne cümle kurulmaz.
    expect(findingsFor(s).map((x) => x.title), ['Açlık dışında en sık: sıkıldım']);
    s.change(() {
      for (var i = 1; i <= 42; i++) {
        final d = addDays(DateTime(2026, 12, 31), -i);
        if (d.weekday >= 6) s.entries.add(Entry('hs$i', d.add(const Duration(hours: 20)), Meal.ara, Portion(small()[1], 300, gramUnit)));
      }
    });
    expect(findingsFor(s).first.title, 'Hafta sonu ağır basıyor');
  });

  test('ilk hafta ve şimdi, sık yenenler, eski sofralar, yanındakiler', () {
    final s = full();
    expect(thenAndNow(s).firstWhere((x) => x.label == 'Adım').last, greaterThan(9000));
    expect(thenAndNow(s..startedAt = '2026-12-25'), isEmpty);
    expect(favorites(s).single.times, greaterThan(80));
    expect(s.recentMeals(Meal.ogle, now).length, 1); // hepsi aynı sofra
    final a = small()[0], b = small()[1];
    for (var i = 1; i <= 3; i++) {
      s.add([Portion.standard(a), Portion.standard(b)], meal: Meal.kahvalti, day: addDays(now, -i));
    }
    expect(s.pairs({a.id}).first.food.id, b.id);
    expect(s.browse({b.cat}).first.food.cat, b.cat);
  });

  test('soru özeti kayıttan çıkar; ad ve fotoğraf içermez', () {
    final f = factsFor(full());
    expect(f, contains('2026-12-31 89.4'));
    expect(f, contains('Az uyudum'));
    expect(f, contains('(dışarıda)'));
    expect(f.contains('Deneme') || f.contains('govde'), false);
    expect(f.length, lessThan(16001));
  });

  test('gelişim fotoğrafı hatırlatması ve o günün kilosu', () {
    final s = full()..photoRemind = true;
    expect(s.bodyDays, [DateTime(2026, 12, 20), DateTime(2026, 11, 19)]);
    expect((s.photoDue, s.weightAt(DateTime(2026, 12, 20))), (false, 90.2 + 1.1));
    expect(s.weightAt(DateTime(2027, 1, 20)), null); // 20 gün önceki tartı bugünün kilosu değildir
    final l = weighReminders(now: now, days: [4], minute: 480, weighedToday: true, name: 'Recep', photoFrom: s.bodyDays.first);
    expect(l.where((x) => x.title == 'Bu ayın fotoğrafı').map((x) => x.at), [DateTime(2027, 1, 19, 11), DateTime(2027, 1, 26, 11)]);
    expect(l.firstWhere((x) => x.body.startsWith('Bugün tartı')).title, 'Günaydın Recep');
  });
}
