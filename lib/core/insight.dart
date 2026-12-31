import 'calorie.dart';
import 'store.dart';

/// Ana ekrandaki tek cümle: günün şu anki halinden çıkan en işe yarar bilgi.
({String title, String body, Meal? meal}) insight(Store s, DateTime day) {
  String n(double v) => v.round().toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]}.');
  final now = s.now(), left = s.leftOn(day), eaten = s.eatenOn(day);
  if (dayKey(day) != dayKey(now)) {
    if (eaten == null) return (meal: null, title: 'Kayıt yok', body: 'Hatırlıyorsan sonradan da yazabilirsin.');
    return left >= 0
        ? (meal: null, title: 'Payının ${n(left)} altında', body: 'O günün payı ${n(s.allowance(day))} kcal idi.')
        : (meal: null, title: 'Payının ${n(-left)} üstünde', body: 'Farkı haftanın kalanı taşıdı.');
  }
  final h = now.hour, turn = daysBetween(DateTime(2026), now);
  String one(List<String> l) => l[turn % l.length];
  if (eaten == null) {
    if (h < 5) return (meal: null, title: 'Geç oldu', body: one(['Bu saatte açlık ve can sıkıntısı çok benziyor.', 'Mutfak kapalı, uyku açık.']));
    if (h < 12) return (meal: null, title: 'Bütçe dolu', body: one(['İlk öğünü yaz, gerisini ben sayarım.', 'Sabahın en rahat hali. Tadını çıkar.', 'Normal bir gün yeter. Zor olan da o zaten.']));
    return (meal: null, title: 'Bugün boş duruyor', body: one(['Aklında kaldığı kadarını yaz.', 'Eksik kayıt, hiç kayıttan iyidir.']));
  }
  if (left < 0) {
    final t = s.allowance(addDays(day, 1));
    return (meal: null, title: 'Bugünü geçtin', body: day.weekday == 7 ? 'Olur öyle. Yarın yeni hafta.' : 'Olur öyle. Yarın ${n(t)} kcal ile devam.');
  }
  final protein = s.proteinGoal - s.proteinOn(day);
  final dinner = s.meal(day, Meal.aksam).isEmpty;
  if (left < 300) return (meal: null, title: 'Az kaldı', body: one(['Hafif bir şeyle gün kapanır.', 'Yoğurt tam bu anlar için var.']));
  if (h >= 15 && protein > 35 && dinner) return (meal: Meal.aksam, title: '${n(protein)} g protein eksik', body: 'Akşam et, tavuk ya da bakliyat iyi gider.');
  if (dinner && h < 21) return (meal: Meal.aksam, title: 'Akşama yerin var', body: one(['Rahatsın. Sınırsız değil, rahat.', 'Payını akşama ayır, atıştırmaya değil.']));
  return (meal: null, title: 'Yolundasın', body: one(['Abartmıyorum, rakam öyle diyor.', 'Bozmaya çalışmayalım.', 'Bu kadar sakin de olabiliyormuş.']));
}
