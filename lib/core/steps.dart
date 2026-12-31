import 'package:flutter/foundation.dart';
import 'package:health/health.dart';
import 'calorie.dart';

bool get stepsSupported => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

typedef HealthDays = ({Map<String, int> steps, Map<String, int> sleep, Map<String, double> km});

const _sleep = [HealthDataType.SLEEP_ASLEEP, HealthDataType.SLEEP_LIGHT, HealthDataType.SLEEP_DEEP, HealthDataType.SLEEP_REM];

/// Son günlerin adımını, mesafesini ve uykusunu (dakika, uyanılan güne yazılır) Apple Sağlık'tan okur.
/// Okunamayan gün sonuçta yer almaz; sıfır diye yazılmaz.
Future<HealthDays?> readHealth({bool ask = false, int days = 15}) async {
  if (!stepsSupported) return null;
  try {
    final h = Health();
    await h.configure();
    if (ask) {
      const types = [HealthDataType.STEPS, HealthDataType.DISTANCE_WALKING_RUNNING, ..._sleep];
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
    // Günlük toplamlar: saat ve telefonun çakışan kayıtlarını Sağlık kendisi ayıklar.
    Future<Map<String, double>> daily(HealthDataType t) async {
      final out = <String, double>{};
      try {
        final l = await h.getHealthIntervalDataFromTypes(startDate: addDays(today, 1 - days), endDate: now, types: [t], interval: 86400);
        for (final x in l) {
          final v = x.value;
          if (v is! NumericHealthValue || v.numericValue <= 0) continue;
          // Saat değişimi olan haftada aralık bir saat kayabilir; ortası her zaman doğru gündedir.
          final k = dayKey(x.dateFrom.add(const Duration(hours: 12)));
          out[k] = (out[k] ?? 0) + v.numericValue.toDouble();
        }
      } catch (e) {
        debugPrint('$t okunamadı: $e');
      }
      return out;
    }
    final km = await daily(HealthDataType.DISTANCE_WALKING_RUNNING);
    return (steps: steps, sleep: sleep, km: km.map((k, v) => MapEntry(k, (v / 10).round() / 100)));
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
