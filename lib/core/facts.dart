import 'calorie.dart';
import 'habits.dart';
import 'store.dart';

/// Soruların cevaplanacağı kayıt özeti. Yapay zekâ bunun dışında bir şey bilmez.
String factsFor(Store s) {
  final today = dayOf(s.now()), b = StringBuffer();
  const wd = ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'];
  b.writeln('BUGÜN: ${dayKey(today)} ${wd[today.weekday - 1]}');
  b.writeln('BAŞLANGIÇ: ${dayKey(s.startDay)}, ${s.profile.startWeight} kg. HEDEF: ${s.profile.goalWeight} kg. GÜNLÜK KALORİ HEDEFİ: ${s.target.round()}. PROTEİN HEDEFİ: ${s.proteinGoal.round()} g.');
  final w = s.weightLog.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
  b.writeln('TARTILAR (tarih kg): ${w.skip(w.length > 160 ? w.length - 160 : 0).map((e) {
    final n = s.weighNotes[dayKey(e.key)];
    return '${dayKey(e.key)} ${e.value}${n == null ? '' : ' [not: $n]'}';
  }).join('; ')}');

  b.writeln('HAFTALAR (pazartesi tarihi: kayıtlı gün, ortalama kcal, ortalama adım, dışarıda öğün):');
  for (var m = weekStart(today), i = 0; i < 26 && !addDays(m, 6).isBefore(dayOf(s.startDay)); i++, m = addDays(m, -7)) {
    final d = [for (var k = 0; k < 7; k++) addDays(m, k)].where((x) => !x.isAfter(today));
    final k = d.map(s.eatenOn).whereType<double>().toList(), st = d.map(s.stepsOn).whereType<int>().toList();
    final out = [for (final x in d) for (final e in Meal.values) if (s.mood(x, e).out) 1].length;
    if (k.isEmpty && st.isEmpty) continue;
    b.writeln('${dayKey(m)}: ${k.length} gün, ${k.isEmpty ? 'kcal yok' : '${(k.reduce((a, b) => a + b) / k.length).round()} kcal'}, '
        '${st.isEmpty ? 'adım yok' : '${(st.reduce((a, b) => a + b) / st.length).round()} adım'}, dışarıda $out');
  }

  final top = <String, int>{};
  for (final e in s.entries) {
    if (daysBetween(e.at, today) <= 90) top[e.food.name] = (top[e.food.name] ?? 0) + 1;
  }
  final l = top.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  b.writeln('SON 90 GÜNDE EN ÇOK YENENLER: ${l.take(15).map((e) => '${e.key} ${e.value} kez').join(', ')}');

  b.writeln('SON 42 GÜN (yazılmayan gün listede yok):');
  for (var i = 0; i < 42; i++) {
    final d = addDays(today, -i), e = s.on(d), k = dayKey(d);
    final extra = [
      if (s.waterOn(d) > 0) 'su ${s.waterOn(d)} ml', if (s.stepsOn(d) != null) 'adım ${s.stepsOn(d)}', if (s.sleepBy[k] != null) 'uyku ${s.sleepBy[k]} dk',
      if (s.habitLog[k] != null) 'alışkanlık: ${s.habits.where((h) => s.habitDone(h, d)).map((h) => h.name).join('/')}', if (s.dayNotes[k] != null) 'not: ${s.dayNotes[k]}',
    ];
    if (e.isEmpty && extra.isEmpty) continue;
    b.write('$k ${wd[d.weekday - 1]}');
    if (e.isNotEmpty) b.write(' ${s.eatenOn(d)!.round()}/${s.allowance(d).round()} kcal');
    for (final m in Meal.values) {
      final x = s.meal(d, m), md = s.mood(d, m);
      if (x.isEmpty) continue;
      b.write(' | ${m.label}${md.out ? ' (dışarıda)' : ''}${md.reason == null ? '' : ' (${md.reason!.label})'}: ${x.map((e) => e.food.name).join(', ')}');
    }
    b.writeln(extra.isEmpty ? '' : ' | ${extra.join(', ')}');
  }
  final t = b.toString();
  return t.length > 16000 ? t.substring(0, 16000) : t;
}
