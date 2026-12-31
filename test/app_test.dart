import 'package:habire/core/gemini.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show PointerDeviceKind;
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habire/core/food.dart';
import 'package:habire/core/store.dart';
import 'package:habire/main.dart';
import 'package:habire/core/report.dart';
import 'package:habire/ui/body_photos.dart';
import 'package:habire/ui/chat.dart';
import 'package:habire/ui/history.dart';
import 'package:habire/ui/report_page.dart';
import 'package:habire/ui/routine.dart';
import 'package:habire/ui/steps_page.dart';
import 'package:habire/ui/today.dart';
import 'package:habire/ui/weigh_result.dart';
import 'journey_test.dart' show fill;
import 'package:habire/ui/me.dart' show clock;
import 'package:habire/ui/photos.dart';
import 'package:habire/ui/quantity.dart';
import 'package:habire/ui/theme.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:habire/core/cloud.dart';
import 'package:habire/core/version.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'cloud_test.dart' show MemVault;
import 'core_test.dart' show small;

void main() {
  final now = DateTime(2026, 12, 31, 13);
  setUpAll(() async {
    final b = File('assets/fonts/Manrope.ttf').readAsBytesSync();
    await (FontLoader('Manrope')..addFont(Future.value(ByteData.sublistView(b)))).load();
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await initializeDateFormatting('tr');
    store = Store(clock: () => now, foods: small());
    await store.load();
    cloud = Cloud(store, vault: MemVault(), client: MockClient((_) async => http.Response('', 500)));
  });

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 120));
    }
  }

  Future<void> start(WidgetTester t, {Size size = const Size(390, 844), Brightness b = Brightness.light}) async {
    t.view.physicalSize = size * 3;
    t.view.devicePixelRatio = 3;
    t.platformDispatcher.platformBrightnessTestValue = b;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    await t.pumpWidget(const HabireApp());
    await settle(t);
    await t.tap(find.text('Başlayalım'));
    await settle(t);
    await t.enterText(find.byType(TextField), 'Deneme');
    await settle(t);
    for (final b in ['Devam', 'Devam', 'Devam', 'Planım hazır, başla']) {
      await t.tap(find.text(b));
      await settle(t);
    }
    await settle(t);
  }

  Future<void> write(WidgetTester t, String s) async {
    await t.tap(find.bySemanticsLabel('Yemek ekle'));
    await settle(t);
    await t.enterText(find.byType(TextField), s);
    await settle(t);
  }

  for (final size in const [Size(390, 844), Size(430, 932), Size(320, 568)]) {
    for (final b in Brightness.values) {
      testWidgets('sekmeler taşmadan açılır $size $b', (t) async {
        await start(t, size: size, b: b);
        expect(find.text('2.050'), findsOneWidget);
        await t.tap(find.text('Gidişat'));
        await settle(t);
        expect(find.text('Hedefe 7,0 kilo'), findsOneWidget);
        await t.tap(find.text('Yesem mi?'));
        await settle(t);
        expect(find.text('Şimdi ne yiyebilirim?'), findsOneWidget);
        await t.tap(find.text('Profil'));
        await settle(t);
        expect(find.text('Deneme'), findsOneWidget);
      });
    }
  }

  testWidgets('yaz, ekle, geri al', (t) async {
    await start(t);
    await write(t, '2 yumurta, 5 kaşık pilav');
    expect(find.text('361 kcal'), findsOneWidget);
    await t.tap(find.text('Ekle'));
    await settle(t);
    expect(store.entries.length, 2);
    expect(store.entries.first.meal, Meal.ogle);
    await t.tap(find.text('Geri al'));
    await settle(t);
    expect(store.entries, isEmpty);
  });

  testWidgets('miktar: artır, hazır değer, birim, tuş takımı', (t) async {
    await start(t);
    await write(t, '1 tabak pilav');
    await t.tap(find.text('1 tabak'));
    await settle(t);
    expect(find.byType(QuantityPanel), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Artır'));
    await settle(t);
    expect(find.text('1½ tabak'), findsWidgets);
    await t.tap(find.text('gram'));
    await settle(t);
    expect(find.text('270 g'), findsWidgets);
    await t.tap(find.bySemanticsLabel(RegExp('^Miktarı yaz')));
    await settle(t);
    for (final k in ['1', '2', '0', '+', '3', '5', 'Tamam']) {
      await t.tap(find.bySemanticsLabel(k).last);
      await t.pump(const Duration(milliseconds: 60));
    }
    await settle(t);
    expect(find.text('155 g'), findsWidgets);
    await t.tap(find.text('Ekle'));
    await settle(t);
    expect(store.entries.single.portion.grams, 155);
  });

  testWidgets('cetvel parmağı izler', (t) async {
    await start(t);
    await write(t, '100 gr tavuk');
    await t.tap(find.text('100 g'));
    await settle(t);
    final g = await t.startGesture(t.getCenter(find.byType(Ruler)), kind: PointerDeviceKind.touch);
    for (var i = 0; i < 9; i++) {
      await g.moveBy(const Offset(-10, 0), timeStamp: Duration(milliseconds: 40 * i));
      await t.pump(const Duration(milliseconds: 40));
    }
    await g.moveBy(Offset.zero, timeStamp: const Duration(milliseconds: 900));
    await g.up(timeStamp: const Duration(milliseconds: 1000));
    await settle(t);
    await t.tap(find.text('Ekle'));
    await settle(t);
    expect(store.entries.single.portion.qty, closeTo(145, 10)); // 90 px / 9 px * 5 g
  });

  testWidgets('kornişon yazım hatasıyla da bulunur', (t) async {
    await start(t);
    await write(t, 'kornisn');
    await t.tap(find.text('Kornişon turşu'));
    await settle(t);
    await t.tap(find.text('Ekle'));
    await settle(t);
    expect(store.entries.single.food.id, 'kornison');
  });

  testWidgets('ikinci çikolatada hayır der', (t) async {
    await start(t);
    for (final expected in ['Ye.', 'Bu hafta olmaz.']) {
      await t.tap(find.text('Yesem mi?').last);
      await settle(t);
      await t.tap(find.text('Aklındaki ne?'));
      await settle(t);
      await t.enterText(find.byType(TextField), '35 gr çikolata');
      await settle(t);
      await t.tap(find.text('Yesem mi?').last);
      await settle(t);
      expect(find.text(expected), findsOneWidget);
      await t.tap(find.text(expected == 'Ye.' ? 'Yedim, yaz' : 'Vazgeçtim'));
      await settle(t);
      ScaffoldMessenger.of(t.element(find.byType(Scaffold).first)).clearSnackBars();
      await settle(t);
    }
    expect(store.treatsThisWeek, 1);
    expect(store.skips.length, 1);
  });

  testWidgets('kaydedilmiş öğünde gram düzeltilir', (t) async {
    await start(t);
    store.add([store.usual(small().first)], meal: Meal.aksam, day: now);
    await settle(t);
    await t.tapAt(const Offset(370, 300)); // akşam kartının görünen kenarı
    await settle(t);
    await t.tapAt(const Offset(195, 300));
    await settle(t);
    await t.tap(find.text('1 adet'));
    await settle(t);
    await t.tap(find.bySemanticsLabel('Artır'));
    await settle(t);
    expect(store.entries.single.portion.qty, 1.5);
  });

  testWidgets('öğün şeridi iki yana da dokunuş ve kaydırmayla döner', (t) async {
    await start(t);
    await t.tapAt(const Offset(20, 300));
    await settle(t);
    expect(find.text('Öğle boş').hitTestable(), findsOneWidget);
    await t.dragFrom(const Offset(300, 300), const Offset(-200, 0), kind: PointerDeviceKind.mouse);
    await settle(t);
    await t.tapAt(const Offset(195, 300));
    await settle(t);
    expect(find.byType(TextField), findsNothing); // gün kartı bir şey açmaz
  });

  testWidgets('açılışta ilk dokunuş şeritte çalışır', (t) async {
    store.change(() {
      store.started = true;
      store.profile = store.profile.copy(name: 'Deneme');
    });
    t.view.physicalSize = const Size(390, 844) * 3;
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(const HabireApp());
    await settle(t);
    await t.tapAt(const Offset(20, 300), kind: PointerDeviceKind.mouse);
    await settle(t);
    expect(t.getCenter(find.text('Öğle boş')).dx, greaterThan(60));
  });

  testWidgets('tanınmayan yemek sessizce kaybolmaz', (t) async {
    await start(t);
    await write(t, '2 yumurta, qwxz');
    await t.tap(find.text('Ekle'));
    await settle(t);
    expect(store.entries, isEmpty);
    expect(find.textContaining('Bunu anlamadım: qwxz'), findsOneWidget);
    await t.tap(find.text('Kalorisini kendim yazayım'));
    await settle(t);
    await t.enterText(find.byType(TextField).last, '120');
    await t.tap(find.text('Ekle').first);
    await settle(t);
    await t.tap(find.text('Ekle').last);
    await settle(t);
    expect(store.entries.length, 2);
    expect(store.eatenOn(now)!.round(), 275);
  });

  testWidgets('kayıt değişince ana sayı yenilenir', (t) async {
    await start(t);
    store.add([store.usual(small().first)], meal: Meal.ogle, day: now);
    await settle(t);
    expect(find.text('1.973'), findsOneWidget);
    store.removeAll(store.entries.toList());
    await settle(t);
    expect(find.text('2.050'), findsOneWidget);
  });

  testWidgets('kayıt diske yazılır ve geri okunur', (t) async {
    await start(t);
    store.add([store.usual(small().first)], meal: Meal.ogle, day: now);
    await settle(t);
    final again = Store(clock: () => now, foods: small());
    await t.runAsync(again.load);
    expect(again.entries.single.food.id, 'yumurta');
  });

  testWidgets('klavye açıkken Ekle görünür, büyük yazıyla da taşmaz', (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 1.25;
    await start(t);
    t.view.padding = const FakeViewPadding(top: 47 * 3, bottom: 34 * 3);
    await settle(t);
    await write(t, '2 yumurta, 5 kaşık pilav, ayran');
    t.view.viewInsets = const FakeViewPadding(bottom: 336 * 3);
    await settle(t);
    expect(t.getRect(find.text('Ekle')).bottom, lessThan(844 - 336));
    expect(find.text('Haşlanmış yumurta').hitTestable(), findsOneWidget);
    t.view.viewInsets = FakeViewPadding.zero;
    await settle(t);
    await t.tap(find.text('2 adet'));
    await settle(t);
    await t.tap(find.text('gram'));
    await settle(t);
    expect(find.byType(Ruler), findsOneWidget);
  });

  test('dört öğünün görseli de pakette', () async {
    await loadMealArt();
    for (final m in Meal.values) {
      expect(artFor(m), 'assets/meals/${m.name}.webp');
    }
  });

  testWidgets('ad boşken devam edilmez, yarım kalan karşılama kaydı bozmaz', (t) async {
    t.view.physicalSize = const Size(390, 844) * 3;
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(const HabireApp());
    await settle(t);
    await t.tap(find.text('Başlayalım'));
    await settle(t);
    await t.tap(find.text('Devam'), warnIfMissed: false);
    await settle(t);
    expect(find.text('Adın'), findsOneWidget);
    expect(store.started, false);
  });

  testWidgets('profil dolu veriyle taşmaz, takvimden güne gidilir, ayarlar açılır', (t) async {
    for (final size in const [Size(390, 844), Size(320, 568)]) {
      await start(t, size: size);
      store.change(() {
        store.startedAt = '2026-12-01';
        for (var d = 1; d <= 30; d++) {
          if (d % 9 == 0) continue;
          store.entries.add(Entry('x$d', DateTime(2026, 12, d, 13), Meal.values[d % 4],
              Portion(small()[2], d % 5 == 0 ? 1700 : 1150, 'g')));
          if (d % 7 == 0) store.weights['2026-12-${d.toString().padLeft(2, '0')}'] = 83 - d * .06;
        }
      });
      await t.tap(find.text('Profil'));
      await settle(t);
      expect(find.text('31.'), findsOneWidget);
      for (final x in ['Hesap ve tartı', 'Hangi gün zorluyor?', 'Kalorin nereden geliyor?', 'Fire verdiğin günler']) {
        await t.scrollUntilVisible(find.text(x), 200, scrollable: find.byType(Scrollable).first);
        await settle(t);
      }
      t.state<ScrollableState>(find.byType(Scrollable).first).position.jumpTo(0);
      await settle(t);
      expect(t.getSemantics(find.byIcon(CupertinoIcons.gear_alt)).label, contains('Ayarlar'));
      await t.tap(find.byIcon(CupertinoIcons.gear_alt));
      await settle(t);
      expect(find.text('Ayarlar'), findsOneWidget);
      await t.tap(find.byIcon(Icons.arrow_back_rounded));
      await settle(t);
      await t.scrollUntilVisible(find.bySemanticsLabel(RegExp('^10 Aralık')), 100, scrollable: find.byType(Scrollable).first);
      await settle(t);
      await t.tap(find.bySemanticsLabel(RegExp('^10 Aralık')).first);
      await settle(t);
      await t.scrollUntilVisible(find.text('Güne git'), 100, scrollable: find.byType(Scrollable).first);
      await settle(t);
      expect(find.text('10 Aralık, Perşembe'), findsOneWidget);
      await t.tap(find.text('Güne git'));
      await settle(t);
      expect(find.text('Bugüne dön'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      store = Store(clock: () => now, foods: small());
    }
  });

  testWidgets('tartı günü ve saati seçilince ekranda da değişir', (t) async {
    t.view.physicalSize = const Size(390, 844) * 3;
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(const HabireApp());
    await settle(t);
    await t.tap(find.text('Başlayalım'));
    await settle(t);
    await t.enterText(find.byType(TextField), 'Deneme');
    await settle(t);
    await t.tap(find.text('Devam'));
    await settle(t);
    await t.tap(find.text('Devam'));
    await settle(t);
    // Tempo adımı da aynı hatayı taşıyordu.
    bool on(String l) => t.widget<Tag>(find.widgetWithText(Tag, l)).on;
    expect((on('600'), on('500')), (true, false));
    await t.tap(find.text('500'));
    await settle(t);
    expect((on('600'), on('500')), (false, true));
    expect(find.text('2.150'), findsOneWidget);
    await t.tap(find.text('Devam'));
    await settle(t);
    expect((on('Pt'), on('Pe')), (true, false));
    await t.tap(find.text('Pe'));
    await settle(t);
    expect((on('Pt'), on('Pe')), (true, true));
    await t.tap(find.text('Cu'));
    await settle(t);
    expect((on('Pt'), on('Pe'), on('Cu')), (false, true, true)); // en fazla iki gün
    expect(find.text('08.00'), findsWidgets);
    final g = await t.startGesture(t.getCenter(find.byType(Ruler)));
    for (var i = 0; i < 11; i++) {
      await g.moveBy(const Offset(-11, 0), timeStamp: Duration(milliseconds: 40 * i));
      await t.pump(const Duration(milliseconds: 40));
    }
    await g.moveBy(Offset.zero, timeStamp: const Duration(milliseconds: 900));
    await g.up(timeStamp: const Duration(milliseconds: 1000));
    await settle(t);
    expect(store.weighMinute, inInclusiveRange(8 * 60 + 40, 9 * 60));
    expect(find.text(clock(store.weighMinute / 60)), findsWidgets);
  });

  test('sürüm pubspec ile aynı', () {
    expect(File('pubspec.yaml').readAsStringSync(), contains('version: $appVersion+$appBuild'));
  });

  testWidgets('yeni ekranlar dolu veriyle, dar ekranda ve büyük yazıda taşmaz', (t) async {
    for (final (size, scale) in const [(Size(390, 844), 1.0), (Size(320, 568), 1.0), (Size(390, 844), 1.25)]) {
      t.platformDispatcher.textScaleFactorTestValue = scale;
      await start(t, size: size);
      fill(store);
      await settle(t);
      for (final page in <Widget>[const WeighResultPage(), const ReportPage(), const BodyPhotosPage(), const ComparePage(), const MeasuresPage(), const WeighLogPage(),
          RoutinePage(day: now), StepsPage(day: now), const ChatPage()]) {
        final nav = t.state<NavigatorState>(find.byType(Navigator).first);
        go(nav.context, page);
        await settle(t);
        final list = find.descendant(of: find.byWidget(page), matching: find.byType(Scrollable)).first;
        for (var k = 0; k < 5; k++) {
          await t.drag(list, const Offset(0, -500), warnIfMissed: false);
          await settle(t);
        }
        nav.pop();
        await settle(t);
      }
      for (final tab in ['Gidişat', 'Profil']) {
        await t.tap(find.text(tab));
        await settle(t);
        for (var k = 0; k < 12; k++) {
          await t.drag(find.byType(ListView).first, const Offset(0, -450), warnIfMissed: false);
          await settle(t);
        }
      }
      await t.tap(find.bySemanticsLabel('Yemek ekle'));
      await settle(t);
      await t.tap(find.text('Dün'));
      await settle(t);
      expect(store.meal(now, Meal.ogle), isNotEmpty);
      await t.pumpWidget(const SizedBox());
      store = Store(clock: () => now, foods: small());
    }
  });

  testWidgets('tartı kaydedilince sonuç açılır, not saklanır', (t) async {
    await start(t);
    store.change(() {
      store.weights = {'2026-12-24': 83.8};
      store.weighDays = [4]; // bugün
    });
    await t.tap(find.text('Gidişat'));
    await settle(t);
    await t.tap(find.text('Bugünü kaydet'));
    await settle(t);
    expect(find.text('Geçen hafta'), findsOneWidget);
    expect(find.textContaining('Deneme'), findsWidgets);
    await t.enterText(find.byType(TextField), 'Az uyudum');
    await t.tap(find.text('Tamam'));
    await settle(t);
    expect(store.weighNotes['2026-12-31'], 'Az uyudum');
  });

  testWidgets('tartı günü değilse kilo kilitli, gün gelince açılır', (t) async {
    await start(t); // perşembe, tartı günü pazartesi
    await t.tap(find.text('Gidişat'));
    await settle(t);
    expect(find.text('Bugünü kaydet'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('Kilo kilitli. Pazartesi')), findsWidgets);
    store.change(() => store.weighDays = [4]);
    await settle(t);
    expect(find.text('Bugünü kaydet'), findsNothing); // bugün zaten tartıldı
    store.change(() => store.weights = {'2026-12-24': 83});
    await settle(t);
    expect(find.text('Bugünü kaydet'), findsOneWidget);
  });

  testWidgets('gün şeridi başlangıçtan öncesine gitmez', (t) async {
    await start(t);
    expect(find.bySemanticsLabel(RegExp('^30 Aralık')), findsNothing);
    await t.drag(find.byType(DayDial), const Offset(400, 0));
    await settle(t);
    expect(find.text('Perşembe, 31 Aralık'), findsOneWidget);
    store.change(() => store.startedAt = '2026-12-29');
    await settle(t);
    for (var i = 0; i < 3; i++) {
      await t.drag(find.byType(DayDial), const Offset(400, 0));
      await settle(t);
    }
    expect(find.text('Salı, 29 Aralık'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^28 Aralık')), findsNothing);
  });

  testWidgets('ana ekrandan adımlara: gün, adım ve kalori', (t) async {
    await start(t);
    store.change(() {
      store.startedAt = '2026-12-30';
      store.stepsBy = {'2026-12-28': 5000, '2026-12-30': 12000, '2026-12-31': 7432};
    });
    await settle(t);
    await t.tap(find.text('7.432 adım'));
    await settle(t);
    expect(find.text('Adımların'), findsOneWidget);
    expect(find.text('345 kcal'), findsWidgets);
    await t.scrollUntilVisible(find.text('12.000 adım'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('5.000 adım'), findsNothing); // başlangıçtan önce
  });

  testWidgets('biten günün hesabı ana ekranda ve pencerede', (t) async {
    await start(t);
    store.change(() {
      store.startedAt = '2026-12-30';
      store.stepsBy = {'2026-12-30': 10471};
      final f = small()[1];
      store.entries.add(Entry('a', DateTime(2026, 12, 30, 13), Meal.ogle, Portion(f, 2050 / f.kcal * 100, gramUnit)));
    });
    await settle(t);
    await t.tap(find.bySemanticsLabel(RegExp('^30 Aralık')));
    await settle(t);
    await t.tap(find.text('O gün 616 kcal açık'));
    await settle(t);
    expect(find.text('616 kcal açık'), findsOneWidget);
    expect(find.textContaining('10.471 adım toplam 485 kcal'), findsOneWidget);
    expect(find.text('+358'), findsOneWidget);
  });

  testWidgets('listeden dokundukça miktar artar, eksiye basınca azalır', (t) async {
    await start(t);
    await t.tap(find.bySemanticsLabel('Yemek ekle'));
    await settle(t);
    final x = find.bySemanticsLabel(RegExp('^Izgara tavuk.*(ekle|artır)\$')).first;
    await t.tap(x);
    await settle(t);
    await t.tap(find.bySemanticsLabel(RegExp('^Izgara tavuk.*artır\$')).first);
    await settle(t);
    final one = small().firstWhere((f) => f.name.startsWith('Izgara tavuk'));
    await t.tap(find.bySemanticsLabel(RegExp('^Izgara tavuk.*azalt\$')).first);
    await settle(t);
    await t.tap(find.bySemanticsLabel(RegExp('^Izgara tavuk.*artır\$')).first);
    await settle(t);
    await t.tap(find.text('Ekle'));
    await settle(t);
    expect(store.entries.single.kcal, closeTo(Portion.standard(one).kcal * 2, .1));
  });

  testWidgets('kayıtlarına sor: önce izin, sonra soru; hata olursa soru kaybolmaz', (t) async {
    FlutterSecureStorage.setMockInitialValues({'gemini_key': 'x'});
    await start(t);
    fill(store);
    store.hasKey = true;
    var fail = true, calls = 0;
    store.gemini = Gemini(takeCall: () => true, onUsage: (_, __) {}, client: MockClient((q) async {
      calls++;
      return fail ? http.Response('', 500) : http.Response.bytes(utf8.encode(jsonEncode({
        'steps': [{'type': 'model_output', 'content': [{'type': 'text', 'text': '**5,6 kilo** azaldın.'}]}],
      })), 200);
    }));
    go(t.state<NavigatorState>(find.byType(Navigator).first).context, const ChatPage());
    await settle(t);
    expect(find.byType(TextField), findsNothing);
    await t.tap(find.text('Tamam, sorabilirim'));
    await settle(t);
    expect((store.askOk, calls), (true, 0));
    await t.enterText(find.byType(TextField), 'Nasılım?');
    await t.pump();
    await t.tap(find.byIcon(Icons.arrow_upward_rounded));
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(seconds: 1));
    }
    expect(find.widgetWithText(TextField, 'Nasılım?'), findsOneWidget);
    fail = false;
    await t.tap(find.byIcon(Icons.arrow_upward_rounded));
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(seconds: 1));
    }
    expect(find.text('5,6 kilo azaldın.'), findsOneWidget);
  });

  testWidgets('düzen: su, alışkanlık ve sebep kaydolur', (t) async {
    await start(t);
    await t.tap(find.text('Düzen'));
    await settle(t);
    await t.tap(find.text('Bardak'));
    await settle(t);
    expect(store.waterOn(now), 250);
    await t.tap(find.text('Erken uyudum'));
    await settle(t);
    expect(store.habitLog['2026-12-31'], ['uyku']);
    await t.tap(find.text('Erken uyudum')); // ikinci dokunuş tiki kaldırmaz
    await settle(t);
    expect(store.habitLog['2026-12-31'], ['uyku']);
    await t.tap(find.byIcon(Icons.arrow_back_rounded));
    await settle(t);
    await write(t, '2 yumurta');
    await t.scrollUntilVisible(find.text('Neden yedin?'), 60, scrollable: find.byType(Scrollable).last);
    await t.tap(find.text('Neden yedin?'));
    await settle(t);
    await t.tap(find.text('Sıkıldım'));
    await settle(t);
    await t.tap(find.text('Ekle'));
    await settle(t);
    expect(store.mood(now, Meal.ogle).reason, Reason.sikildim);
  });

  testWidgets('kilo kadranı izler ve kaydeder', (t) async {
    await start(t);
    store.change(() {
      store.weights = {'2026-12-24': 83};
      store.weighDays = [4];
    });
    await t.tap(find.text('Gidişat'));
    await settle(t);
    final g = await t.startGesture(const Offset(150, 300));
    for (var i = 0; i < 11; i++) {
      await g.moveBy(const Offset(10, 0), timeStamp: Duration(milliseconds: 40 * i));
      await t.pump(const Duration(milliseconds: 40));
    }
    await g.moveBy(Offset.zero, timeStamp: const Duration(milliseconds: 900));
    await g.up(timeStamp: const Duration(milliseconds: 1000));
    await settle(t);
    await t.tap(find.text('Bugünü kaydet'));
    await settle(t);
    expect(store.weights['2026-12-31'], closeTo(82, .3));
  });
}
