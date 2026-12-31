import 'dart:ui' show Color;
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'calorie.dart';

typedef Reminder = ({DateTime at, String title, String body});

/// Önümüzdeki haftaların tartı bildirimleri. Uygulama her açıldığında yeniden kurulur.
List<Reminder> weighReminders({required DateTime now, required List<int> days, required int minute,
    required bool weighedToday, int weeks = 5, String name = '', DateTime? photoFrom}) {
  final out = <Reminder>[];
  final today = dayOf(now);
  for (var i = 0; i <= weeks * 7; i++) {
    final d = addDays(today, i);
    if (!days.contains(d.weekday) || (i == 0 && weighedToday)) continue;
    // Bir önceki tartıdan bu yana kaç gün geçecek: sık tartılıyorsan "3 gün kaldı" gereksiz.
    var gap = 1;
    while (gap < 7 && !days.contains(addDays(d, -gap).weekday)) {
      gap++;
    }
    DateTime at(DateTime x, int h) => DateTime(x.year, x.month, x.day, h);
    if (gap >= 5) out.add((at: at(addDays(d, -3), 12), title: 'Tartıya 3 gün kaldı', body: 'Acele yok, sadece haberin olsun.'));
    if (gap >= 2) out.add((at: at(addDays(d, -1), 20), title: 'Yarın tartı günü', body: 'Tartıyı göz önüne koy, sabah aramayalım.'));
    out.add((at: DateTime(d.year, d.month, d.day, minute ~/ 60, minute % 60), title: 'Günaydın${name.isEmpty ? '' : ' $name'}', body: 'Bugün tartı günün. Bakalım bu hafta neler değişmiş.'));
  }
  // Ayda bir gelişim fotoğrafı: son çekimden 30 gün sonra, o gün çekilmediyse bir hafta sonra bir kez daha.
  if (photoFrom != null) {
    for (final n in const [30, 37]) {
      final d = addDays(photoFrom, n);
      out.add((at: DateTime(d.year, d.month, d.day, 11), title: 'Bu ayın fotoğrafı', body: 'Aynı yerde, aynı ışıkta bir kare. Yan yana koyunca fark görünüyor.'));
    }
  }
  return out.where((r) => r.at.isAfter(now)).toList()..sort((a, b) => a.at.compareTo(b.at));
}

bool get remindersSupported => !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.android);

final _plugin = FlutterLocalNotificationsPlugin();
bool _ready = false;
IOSFlutterLocalNotificationsPlugin? get _ios => _plugin.resolvePlatformSpecificImplementation();
AndroidFlutterLocalNotificationsPlugin? get _android => _plugin.resolvePlatformSpecificImplementation();
const _details = NotificationDetails(
    iOS: DarwinNotificationDetails(),
    android: AndroidNotificationDetails('tarti', 'Tartı günleri', channelDescription: 'Tartı günü hatırlatmaları',
        importance: Importance.high, priority: Priority.high, color: Color(0xFF727BDD)));

Future<void> _init() async {
  if (_ready) return;
  tzdata.initializeTimeZones();
  // İzin, uygulama açılırken değil kullanıcı istediğinde sorulur.
  await _plugin.initialize(const InitializationSettings(android: AndroidInitializationSettings('ic_bildirim'), iOS: DarwinInitializationSettings(
      requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false)));
  _ready = true;
}

/// Bildirim iznini sorar. Desteklenmeyen platformda ya da reddedilirse false.
Future<bool> askReminderPermission() async {
  if (!remindersSupported) return false;
  try {
    await _init();
    return await _android?.requestNotificationsPermission() ?? await _ios?.requestPermissions(alert: true, sound: true) ?? false;
  } catch (e) {
    debugPrint('Bildirim izni alınamadı: $e');
    return false;
  }
}

Future<bool> reminderAllowed() async {
  if (!remindersSupported) return false;
  try {
    await _init();
    return await _android?.areNotificationsEnabled() ?? (await _ios?.checkPermissions())?.isEnabled ?? false;
  } catch (e) {
    debugPrint('Bildirim izni okunamadı: $e');
    return true; // okunamadıysa kullanıcının seçimine dokunma
  }
}

Future<bool> _queue = Future.value(true);
/// İşler sıraya girer: kapatma, sürmekte olan bir kurulumun altında kalmaz.
Future<bool> scheduleReminders(List<Reminder> list) => _queue = _queue.then((_) => _schedule(list));

Future<bool> _schedule(List<Reminder> list) async {
  if (!remindersSupported) return true;
  try {
    await _init();
    for (final p in await _plugin.pendingNotificationRequests()) {
      if (p.id < 900) await _plugin.cancel(p.id);
    }
    for (final (i, r) in list.take(40).indexed) {
      await _plugin.zonedSchedule(i, r.title, r.body, tz.TZDateTime.from(r.at.toUtc(), tz.UTC),
          _details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle);
    }
    return true;
  } catch (e) {
    debugPrint('Bildirim kurulamadı: $e');
    return false;
  }
}

/// Ayarlardaki "Şimdi dene": bildirimin gerçekten geldiğini birkaç saniye sonra gösterir.
Future<bool> sendTestReminder() async {
  if (!remindersSupported || !await askReminderPermission()) return false;
  try {
    // Kimlik 900: tartı planı yeniden kurulsa da bu deneme ayrı kalır.
    await _plugin.zonedSchedule(900, 'Bugün tartı günü', 'Bu bir deneme. Gerçeği tam bu şekilde gelecek.',
        tz.TZDateTime.now(tz.UTC).add(const Duration(seconds: 8)), _details, androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle);
    return true;
  } catch (e) {
    debugPrint('Deneme bildirimi kurulamadı: $e');
    return false;
  }
}
