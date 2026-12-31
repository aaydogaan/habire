// İlk günlerin az verili hali: flutter test tool/demo/az_test.dart
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:habire/core/calorie.dart';
import 'package:habire/core/food.dart';
import 'package:habire/core/store.dart';

void main() => test('az veri', () {
      final now = DateTime.now();
      final s = Store(clock: () => now, foods: [for (final f in jsonDecode(File('assets/foods.json').readAsStringSync())['foods']) Food.fromJson(f)]);
      s.started = true;
      s.profile = s.profile.copy(name: 'Deneme');
      s.weighDays = [addDays(now, 5).weekday];
      s.startedAt = dayKey(addDays(now, -1));
      s.weights = {dayKey(addDays(now, -1)): 83};
      s.stepsBy = {dayKey(addDays(now, -1)): 10471, dayKey(now): 7432};
      s.kmBy = {dayKey(addDays(now, -1)): 6.1, dayKey(now): 4.33};
      for (final g in s.index.parse('2 yumurta, 1 dilim ekmek, 1 tabak pilav, 150 gr tavuk, 1 porsiyon iskender')) {
        s.add(g.portions, meal: Meal.ogle, day: addDays(now, -1));
      }
      File('build/web/az.json').writeAsStringSync(jsonEncode(s.toJson()));
    });
