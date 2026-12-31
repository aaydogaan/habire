import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:habire/core/food.dart';
import 'package:habire/core/food_index.dart';

/// Gerçek veritabanıyla: gündelik cümleler tek seferde anlaşılmalı.
void main() {
  final foods = [for (final f in jsonDecode(File('assets/foods.json').readAsStringSync())['foods']) Food.fromJson(f)];
  final idx = FoodIndex(foods);

  test('kapsam ve tutarlılık', () {
    expect(foods.length, greaterThan(900));
    expect(foods.map((f) => f.id).toSet().length, foods.length);
    for (final f in foods) {
      expect(f.units, isNotEmpty, reason: f.id);
      expect(f.units.every((u) => u.$2 > 0 && genericUnits.containsKey(u.$1)), true, reason: '${f.id} ${f.units}');
    }
  });

  const sentences = {
    '4 kornişon turşu': 1, 'sabah 2 yumurta yedim': 1, '2 yumurta, 1 dilim beyaz peynir, 5 zeytin ve çay': 4,
    '1 tabak kuru fasulye, pilav, cacık': 3, 'yarım ekmek döner ve ayran': 2, '3 dilim karpuz': 1, 'bir kase tarhana çorbası': 1,
    '2 lahmacun ayran': 2, '1 porsiyon iskender': 1, '10 adet yaprak sarma': 1, 'karışık turşu': 1, 'lahana turşusu': 1,
    'mıhlama': 1, 'su böreği': 1, '2 dilim baklava': 1, 'türk kahvesi': 1, '1 kase yayla çorbası': 1, 'çiğ köfte dürüm': 1,
    'sucuklu yumurta': 1, 'kaşarlı tost': 1, 'etli ekmek': 1, 'zeytinyağlı taze fasulye': 1, 'fırın makarna': 1,
    'tavuk sote': 1, 'mercimek köftesi': 1, 'patates kızartması': 1, '200 gr izgara somon': 1, 'peynirli gözleme': 1,
    'künefe': 1, 'ezogelin': 1, 'hünkar beğendi': 1, 'şakşuka': 1, 'imam bayıldı': 1, 'kısır': 1, 'şalgam': 1, 'karnıyarık': 1,
    'bir avuç badem': 1, 'yarım simit': 1, 'yarım ekmek arası köfte': 1, 'çeyrek ekmek arası sucuk': 1, '2 yumurtalı menemen': 1, 'domates salatalık': 2,
    'simit peynir': 2, '2 dilim peynir': 1, '1 duble rakı': 1, '2 kadeh şarap': 1, '3ü1 arada': 1, 'aryan': 1, 'tavuklu salata': 1,
    '1 salkım üzüm': 1, 'şekersiz latte': 1, 'küçük boy pizza': 1, '2 dilim ekmek arası peynir': 2, '1 tatli kasigi bal': 1, 'süzme yoğurt': 1, 'haşlanmış patates': 1, 'mısır': 1, 'ton balığı': 1,
  };
  sentences.forEach((s, n) => test('"$s"', () {
        final l = idx.parse(s);
        expect(l.where((x) => x.unknown).map((x) => x.raw), isEmpty);
        expect(l.expand((x) => x.portions).map((p) => p.food.name).toList(), hasLength(n));
      }));

  test('arama hızlı ve yazım hatasına dayanıklı', () {
    final t = Stopwatch()..start();
    for (final q in ['kornisn', 'mercmek', 'patlcan', 'lahmcun', 'yogrt', 'cikolta', 'tavk', 'bakalva']) {
      expect(idx.search(q), isNotEmpty, reason: q);
    }
    expect(t.elapsedMilliseconds / 8, lessThan(60));
  });
}
