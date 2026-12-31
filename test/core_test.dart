import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:habire/core/calorie.dart';
import 'package:habire/core/food.dart';
import 'package:habire/core/food_index.dart';
import 'package:habire/core/online.dart';
import 'package:habire/core/store.dart';

List<Food> small() => [for (final f in jsonDecode(File('test/foods_small.json').readAsStringSync())['foods']) Food.fromJson(f)];
final idx = FoodIndex(small());

String show(String s) => [
      for (final x in idx.parse(s)) ...[
        ...x.portions.map((p) => '${p.food.id}:${p.grams.round()}${p.unsure ? '?' : ''}'), if (x.unknown) '!${x.query}']
    ].join(' ');

void main() {
  group('yemek tanıma', () {
    const cases = {
      'sabah 2 yumurta yedim': 'yumurta:100',
      '2 yumurta, 5 kaşık pilav': 'yumurta:100 pirinc-pilavi:125',
      '2 yumurta 5 kaşık pilav': 'yumurta:100 pirinc-pilavi:125',
      'biraz pilav': 'pirinc-pilavi:108',
      'pilav': 'pirinc-pilavi:180?',
      '150 pilav': 'pirinc-pilavi:150',
      'tavuk 200 gr': 'tavuk-gogsu:200',
      '200g tavuk göğsü ve ayran': 'tavuk-gogsu:200 ayran:250?',
      '1,5 dilim ekmek': 'ekmek:42',
      'bir buçuk KÖFTE': 'kofte:53',
      'bir kase mercimek çorbası': 'mercimek:250',
      'peynirli börek': 'peynirli-borek:120?',
      '3 bardak çay': 'cay:300',
      '1 su bardağı süt': 'sut:200',
      '2 çay kaşığı yoğurt': 'yogurt:10',
      '4 kornişon turşu': 'kornison:32',
      'domatesli tavuk': '!domatesli tavuk',
      '1 ayran, 2 falafel': 'ayran:250 !falafel',
      'tavuk 150 gr pilav 100 gr': 'tavuk-gogsu:150 pirinc-pilavi:100',
      'yumurta 2 ekmek 1': 'yumurta:100 ekmek:28',
      '10-14 zeytin': 'zeytin:48',
      '2 yumurta. 1 ayran.': 'yumurta:100 ayran:250',
      'yarım ekmek': 'ekmek:100',
      '1 bütün ekmek': 'ekmek:200',
      'bi dilim ekmek': 'ekmek:28',
      '2 cay kasigi yogurt': 'yogurt:10',
      'kahvaltıda 2 yumurta yedim': 'yumurta:100',
      'şekersiz çay': 'cay:100?',
      '2x yumurta': 'yumurta:100',
      '1 köftenin yarısı': 'kofte:18',
      'yedim': '',
      '': '',
    };
    cases.forEach((k, v) => test('"$k"', () => expect(show(k), v)));
  });

  group('arama', () {
    String first(String q) => idx.search(q).firstOrNull?.$1.id ?? '-';
    const cases = {'korni': 'kornison', 'kornisonn': 'kornison', 'turşu': 'kornison', 'yumrta': 'yumurta',
      'mercmek': 'mercimek', 'cikolta': 'cikolata', 'bör': 'su-boregi', 'zzzzz': '-', 'a': '-'};
    cases.forEach((k, v) => test('"$k"', () => expect(first(k), v)));
  });

  test('birim değişince miktar korunur', () {
    final f = idx.byId['pirinc-pilavi']!;
    final p = Portion(f, 1, 'tabak').to(gramUnit);
    expect((p.qty, p.unit), (180, 'g'));
    expect(p.to('kaşık').qty, 7.25);
  });

  test('Open Food Facts ürünü okunur, bozuğu atlanır', () {
    final f = OpenFoodFacts.toFood({'code': '1', 'product_name': 'Fındık kreması', 'brands': 'Marka, B',
      'nutriments': {'energy-kcal_100g': 539, 'proteins_100g': '6.3', 'fat_100g': 30}, 'serving_quantity': '15'})!;
    expect((f.name, f.kcal, f.protein, f.units.single), ('Marka Fındık kreması', 539, 6.3, ('porsiyon', 15)));
    expect(OpenFoodFacts.toFood({'code': '2', 'product_name': 'Biskrem Extra', 'brands': ['xx:Ülker'],
      'nutriments': {'energy-kcal_100g': 518.0}})!.name, 'Ülker Biskrem Extra');
    expect(OpenFoodFacts.toFood({'code': '1', 'product_name': 'X', 'nutriments': {}}), null);
    expect(OpenFoodFacts.toFood({'code': '1', 'product_name': 'X', 'nutriments': {'energy-kcal_100g': 2200}}), null);
  });

  group('kayıt', () {
    final now = DateTime(2026, 12, 31, 13);
    Store make() => Store(clock: () => now, foods: small());
    Portion p(Store s, String id, double q, String u) => Portion(s.index.byId[id]!, q, u);

    test('ekle, düzelt, geri al, son miktarı hatırla', () {
      final s = make();
      final e = s.add([p(s, 'yumurta', 2, 'adet')], meal: Meal.ogle, day: now).single;
      expect(s.eatenOn(now), 155);
      s.update(e, portion: e.portion.copy(qty: 3));
      expect(s.eatenOn(now), closeTo(232.5, .01));
      expect(s.usual(s.index.byId['yumurta']!).qty, 3);
      s.removeAll([e]);
      expect(s.eatenOn(now), null);
    });
    test('geçmiş güne ekleme ve aynısını tekrar', () {
      final s = make(), y = DateTime(2026, 12, 30);
      s.add([p(s, 'kofte', 4, 'adet')], meal: Meal.ogle, day: y);
      expect(s.eatenOn(now), null);
      expect(s.eatenOn(y), closeTo(336, .1));
      expect(s.repeatable(Meal.ogle, now)!.$2.single.food.id, 'kofte');
      expect(s.repeatable(Meal.aksam, now), null);
    });
    test('kendi kasen kalıcı', () {
      final s = make();
      s.setUnit(s.index.byId['yogurt']!, 'kase', 320);
      expect(s.index.parse('1 kase yoğurt').single.portions.single.grams, 320);
      expect(Portion.standard(s.index.search('yogurt').first.$1).grams, 320);
    });
    test('ilk sürümün kaydı açılır, yedek gidip gelir, bozuk yedek reddedilir', () {
      final s = make();
      final old = {'profile': s.profile.toJson(), 'started': true, 'entries': [
        {'i': '1', 'd': '2026-12-31T09:00:00.000', 'n': 'Çikolata', 'g': 35.0, 'k': 189.0, 'p': 2.4, 't': true, 'e': false}],
        'weights': {'2026-12-31': 83}, 'learned': [], 'remembered': {}, 'skips': [], 'treatLimit': 1, 'adjustment': 0,
        'aiDailyCap': 20, 'aiDay': '', 'aiCalls': 0, 'aiMonth': '', 'aiIn': 0, 'aiOut': 0};
      expect(s.import(jsonEncode(old)), true);
      expect(s.eatenOn(now), closeTo(189, .01));
      expect(s.treatsThisWeek, 1);
      final t = make();
      expect(t.import(jsonEncode(s.toJson())), true);
      expect(t.eatenOn(now), closeTo(189, .01));
      expect(t.import('{"profile":{}}'), false);
      expect(t.import(jsonEncode({...s.toJson(), 'entries': [], 'treatLimit': 'x'})), false);
      expect(t.import('merhaba'), false);
      expect(t.entries.length, 1);
    });
  });

  final p = Profile(birth: DateTime(1999, 11, 6), male: true, height: 170, startWeight: 83, goalWeight: 76);
  final now = DateTime(2026, 12, 31); // perşembe

  test('600 açıkla hedef 2050, yakım 2650', () {
    expect(p.ageAt(now), 27);
    expect(p.ageAt(DateTime(2026, 11, 5)), 26);
    expect(tdee(p, 83, now), 2650);
    expect(dailyTarget(p, 83, now), 2050);
  });
  test('hedef kiloda açık verilmez, bazalın altına inilmez', () {
    expect(dailyTarget(p, 76, now), tdee(p, 76, now));
    expect(dailyTarget(p, 83, now, adjustment: -300) >= bmr(p, 83, now), true);
    expect(dailyTarget(p, 83, now, adjustment: -900) >= bmr(p, 83, now), true);
  });
  test('haftalık bütçe', () {
    final floor = bmr(p, 83, now);
    double a(double? Function(DateTime) f) => allowanceFor(now, 2150, floor, f);
    expect(a((_) => null), 2150);
    expect(a((d) => d.day == 30 ? 2550 : null), 2050); // 400 fazla, 4 güne yayılır
    expect(a((_) => 5000), 1800);
    expect(a((_) => 500), 2450);
  });
  test('varış tahmini ve düzeltme', () {
    expect(arrival(83, 76, now, null), DateTime(2027, 4, 13));
    expect(arrival(83, 76, now, 0.02), null);
    expect(arrival(75, 76, now, null), now);
    final w = {for (var i = 0; i <= 20; i += 4) addDays(now, i): 83 - i * .05};
    expect(weightSlope(w)!, closeTo(-.05, 1e-9));
    expect(weightSlope({now: 83}), null);
    expect(burnAdjustment(slope: -.05, avgIntake: 2150, formulaBurn: 2650), closeTo(-60, 5));
  });
  test('yesem mi', () {
    Verdict v(double k, bool t, double l, int n) =>
        decide(kcal: k, treat: t, left: l, treatsThisWeek: n, treatLimit: 1);
    expect(v(190, true, 500, 0), Verdict.ye);
    expect(v(190, true, 500, 1), Verdict.dur);
    expect(v(190, true, 100, 0), Verdict.yarim);
    expect(v(190, true, 20, 0), Verdict.dur);
    expect(v(400, false, 20, 3), Verdict.acsan);
  });
}
