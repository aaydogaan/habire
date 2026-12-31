import 'package:flutter/foundation.dart';
import 'package:health/health.dart';
import 'calorie.dart';

bool get stepsSupported => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

typedef HealthDays = ({Map<String, int> steps, Map<String, int> sleep});

const _sleep = [HealthDataType.SLEEP_ASLEEP, HealthDataType.SLEEP_LIGHT, HealthDataType.SLEEP_DEEP, HealthDataType.SLEEP_REM];

/// Son günlerin adımını ve uykusunu (dakika, uyanılan güne yazılır) Apple Sağlık'tan okur.
/// Okunamayan gün sonuçta yer almaz; sıfır diye yazılmaz.
Future<HealthDays?> readHealth({bool ask = false, int days = 15}) async {
  if (!stepsSupported) return null;
  try {
    final h = Health();
    await h.configure();
    if (ask) {
      const types = [HealthDataType.STEPS, ..._sleep];
      await h.requestAuthorization(types, permissions: [for (final _ in types) HealthDataAccess.READ]);
    }
    final now = DateTime.now(), today = dayOf(now);
    final steps = <String, int>{};
    for (var i = 0; i < days; i++) {
      final d = addDays(today, -i);
      final n = await h.getTotalStepsInInterval(d, i == 0 ? now : addDays(d, 1));
      if (n != null && n > 0) steps[dayKey(d)] = n;
    }
    var sleep = <String, int>{};
    try {
      final l = await h.getHealthDataFromTypes(types: _sleep, startTime: addDays(today, -days), endTime: now);
      sleep = sleepByDay([for (final x in l) (x.dateFrom, x.dateTo)]);
    } catch (e) {
      debugPrint('Uyku okunamadı: $e');
    }
    return (steps: steps, sleep: sleep);
  } catch (e) {
    debugPrint('Sağlık verisi okunamadı: $e');
    return null;
  }
}

/// Saat ve telefon aynı uykuyu iki kez yazabilir; çakışan aralıklar birleştirilir.
Map<String, int> sleepByDay(List<(DateTime, DateTime)> spans) {
  final l = [...spans]..sort((a, b) => a.$1.compareTo(b.$1));
  final merged = <(DateTime, DateTime)>[];
  for (final (a, b) in l) {
    if (!b.isAfter(a)) continue;
    if (merged.isNotEmpty && !a.isAfter(merged.last.$2)) {
      if (b.isAfter(merged.last.$2)) merged.last = (merged.last.$1, b);
    } else {
      merged.add((a, b));
    }
  }
  final out = <String, int>{};
  for (final (a, b) in merged) {
    // Akşam 18'den sonra başlayan uyku ertesi güne aittir.
    final k = dayKey(a.hour >= 18 ? addDays(a, 1) : b);
    out[k] = (out[k] ?? 0) + b.difference(a).inMinutes;
  }
  return out;
}
