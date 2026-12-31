import 'dart:math';
import 'calorie.dart';
import 'store.dart';

/// Tartı kayıtlarından çıkan ilerleme bilgileri. Hepsi saf hesap; ekran ve rapor aynı sayıyı gösterir.
class Journey {
  final Store s;
  final List<(DateTime, double)> log; // eskiden yeniye
  Journey(this.s) : log = [for (final e in (s.weightLog.entries.toList()..sort((a, b) => a.key.compareTo(b.key)))) (e.key, e.value)];

  double get start => s.profile.startWeight;
  double get goal => s.profile.goalWeight;
  double get now => s.weight;
  double get lost => start - now;
  double get left => max(0, now - goal);
  double get percent => start <= goal ? 100 : ((start - now) / (start - goal) * 100).clamp(0, 100);

  /// Son tartının [days] gün öncesine en yakın tartı; ±yarısı kadar kayabilir, yoksa null.
  (DateTime, double)? around(int days) {
    if (log.length < 2) return null;
    final last = log.last.$1, want = addDays(last, -days);
    (DateTime, double)? best;
    for (final x in log.take(log.length - 1)) {
      final d = daysBetween(want, x.$1).abs();
      if (d <= days * .45 && (best == null || d < daysBetween(want, best.$1).abs())) best = x;
    }
    return best;
  }
  double? change(int days) => switch (around(days)) { final x? => log.last.$2 - x.$2, null => null };

  /// Son tartıdan önceki kayıt.
  (DateTime, double)? get previous => log.length < 2 ? null : log[log.length - 2];

  List<(DateTime, double)> within(int? days) => days == null ? log : [for (final x in log) if (!x.$1.isBefore(addDays(s.now(), -days))) x];

  /// Doğrusal eğilim (kg/gün) ve belirsizliği.
  static ({double slope, double error})? fit(List<(DateTime, double)> l) {
    if (l.length < 3) return null;
    final x = [for (final p in l) daysBetween(l.first.$1, p.$1).toDouble()], y = [for (final p in l) p.$2];
    final n = l.length, mx = x.reduce((a, b) => a + b) / n, my = y.reduce((a, b) => a + b) / n;
    var sxx = 0.0, sxy = 0.0;
    for (var i = 0; i < n; i++) {
      sxx += (x[i] - mx) * (x[i] - mx);
      sxy += (x[i] - mx) * (y[i] - my);
    }
    if (sxx == 0) return null;
    final b = sxy / sxx;
    var r = 0.0;
    for (var i = 0; i < n; i++) {
      final e = y[i] - my - b * (x[i] - mx);
      r += e * e;
    }
    return (slope: b, error: n > 2 ? sqrt(r / (n - 2) / sxx) : 0);
  }

  /// Aralıktaki ortalama haftalık değişim; en az 10 güne yayılmış 3 tartı ister.
  double? weekly(int? days) {
    final l = within(days);
    if (l.length < 3 || daysBetween(l.first.$1, l.last.$1) < 10) return null;
    return fit(l)!.slope * 7;
  }

  /// Son 8 haftanın hızıyla hedefe kaç hafta kaldığı, aralık olarak. Kesin tarih değildir.
  Forecast get forecast => forecastTo(goal);

  /// [w] kilosunun ilk görüldüğü tartı.
  DateTime? reached(double w) => log.where((x) => x.$2 <= w + .001).firstOrNull?.$1;

  Forecast forecastTo(double w) {
    final left = max(0.0, now - w);
    if (now <= w) return const Forecast(ForecastState.hedefte);
    final l = within(56);
    if (l.length < 4 || daysBetween(l.first.$1, l.last.$1) < 21) return const Forecast(ForecastState.veriAz);
    final f = fit(l)!;
    if (f.slope > -.012) return const Forecast(ForecastState.sabit); // haftada ~80 gramdan yavaş
    final rate = -f.slope * 7, err = min(f.error * 7, rate * .35);
    final lo = max(1, (left / (rate + err)).floor()), hi = max(lo + 1, (left / (rate - err)).ceil());
    return hi > 104 ? const Forecast(ForecastState.sabit) : Forecast(ForecastState.var_, lo, hi);
  }
}

enum ForecastState { hedefte, veriAz, sabit, var_ }

class Forecast {
  final ForecastState state;
  final int from, to; // hafta
  const Forecast(this.state, [this.from = 0, this.to = 0]);
}
