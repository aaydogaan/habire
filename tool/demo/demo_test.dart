// Önizleme için örnek kayıt üretir: flutter test tool/demo/demo_test.dart
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:habire/core/calorie.dart';
import 'package:habire/core/food.dart';
import 'package:habire/core/report.dart';
import 'package:habire/core/store.dart';

void main() => test('örnek veri', () {
      final now = DateTime.now();
      var t = now;
      final s = Store(clock: () => t, foods: [
        for (final f in jsonDecode(File('assets/foods.json').readAsStringSync())['foods']) Food.fromJson(f)
      ]);
      List<Portion> p(String x) => [for (final g in s.index.parse(x)) ...g.portions];
      s.started = true;
      s.profile = s.profile.copy(name: 'Deneme');
      s.weighDays = [1, 4];
      s.startedAt = dayKey(addDays(now, -41));
      for (var i = 41; i >= 0; i--) {
        if (i == 17 || i == 30) continue;
        final d = addDays(DateTime(now.year, now.month, now.day), -i);
        t = d.add(const Duration(hours: 9));
        s.add(p('2 yumurta, 1 dilim beyaz peynir, ${1 + i % 2} dilim ekmek, 6 zeytin, domates, 2 çay'), meal: Meal.kahvalti, day: d);
        t = d.add(const Duration(hours: 13));
        s.add(p(i.isEven ? '150 gr tavuk, 1 tabak pilav, ayran' : '1 kase mercimek çorbası, 2 dilim ekmek, 5 köfte'), meal: Meal.ogle, day: d);
        if (i == 24) continue;
        if (i > 0 && (d.weekday == 6 || i == 12)) {
          t = d.add(const Duration(hours: 21));
          s.add(p('1 porsiyon iskender, 1 porsiyon baklava, 1 kutu kola'), meal: Meal.aksam, day: d);
        } else if (i > 0) {
          t = d.add(const Duration(hours: 19));
          s.add(p(i % 3 == 0 ? '6 köfte, pilav, yoğurt' : '200 gr tavuk, 1 kase yoğurt, 2 dilim ekmek'), meal: Meal.aksam, day: d);
        }
      }
      for (var i = 40; i >= 1; i--) {
        final d = addDays(now, -i);
        if (!s.weighDays.contains(d.weekday)) continue;
        s.weights[dayKey(d)] = double.parse((82.9 - (40 - i) * .058 + (i % 3 == 0 ? .3 : -.15)).toStringAsFixed(1));
      }
      for (var i = 1; i <= 41; i++) {
        final d = addDays(DateTime(now.year, now.month, now.day), -i), k = dayKey(d);
        s.stepsBy[k] = 7200 + (i * 977) % 3900 + (d.weekday == 6 ? 3500 : 0);
        s.sleepBy[k] = 395 + (i * 37) % 80;
        if (i % 6 != 0) s.water[k] = 1500 + (i % 4) * 250;
        s.habitLog[k] = [if (i % 3 == 0) 'egzersiz', if (i % 4 != 0) 'uyku', if (i % 5 != 0) 'yuruyus'];
        if (i % 3 == 0) s.moods['${k}_aksam'] = MealMood(reason: i.isEven ? Reason.sikildim : Reason.arkadas, hunger: 3, out: i.isEven);
      }
      s.water[dayKey(now)] = 750;
      s.measures = {dayKey(addDays(now, -40)): {'bel': 98, 'kol': 33}, dayKey(addDays(now, -9)): {'bel': 95.5, 'kol': 33.5}};
      s.weighNotes = {s.weights.keys.last: 'Dün geç yedim, az uyudum.'};
      File('build/web/demo.json').writeAsStringSync(jsonEncode(s.toJson()));
    });
