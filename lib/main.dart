import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'core/calorie.dart';
import 'core/cloud.dart';
import 'core/store.dart';
import 'ui/ask.dart';
import 'ui/composer.dart';
import 'ui/liquid_h.dart';
import 'ui/profile.dart';
import 'ui/photos.dart';
import 'ui/tab_bar.dart';
import 'ui/theme.dart';
import 'ui/today.dart';
import 'ui/trend.dart';
import 'ui/welcome.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await initializeDateFormatting('tr');
  store = Store();
  await Future.wait([store.load(), loadLiquid(), loadMealArt()]);
  cloud = Cloud(store);
  cloud.load(); // açılışı bekletmez
  runApp(const HabireApp());
}

class HabireApp extends StatelessWidget {
  const HabireApp({super.key});
  ThemeData _theme(Palette p) {
    final t = _base(p);
    // Manrope değişken yazı tipi; ağırlık verilmezse sistem pencerelerinde (tarih seçici gibi) incecik çıkıyor.
    TextStyle? f(TextStyle? s, double w) => s?.copyWith(fontVariations: [FontVariation('wght', w)], fontWeight: w >= 700 ? FontWeight.w700 : FontWeight.w600);
    final x = t.textTheme;
    return t.copyWith(textTheme: x.copyWith(
        displayLarge: f(x.displayLarge, 700), displayMedium: f(x.displayMedium, 700), displaySmall: f(x.displaySmall, 700),
        headlineLarge: f(x.headlineLarge, 700), headlineMedium: f(x.headlineMedium, 700), headlineSmall: f(x.headlineSmall, 700),
        titleLarge: f(x.titleLarge, 700), titleMedium: f(x.titleMedium, 700), titleSmall: f(x.titleSmall, 700),
        bodyLarge: f(x.bodyLarge, 600), bodyMedium: f(x.bodyMedium, 600), bodySmall: f(x.bodySmall, 600),
        labelLarge: f(x.labelLarge, 700), labelMedium: f(x.labelMedium, 700), labelSmall: f(x.labelSmall, 700)));
  }

  ThemeData _base(Palette p) => ThemeData(
      useMaterial3: true,
      brightness: p.dark ? Brightness.dark : Brightness.light,
      fontFamily: 'Manrope',
      scaffoldBackgroundColor: p.bg,
      splashFactory: NoSplash.splashFactory,
      textSelectionTheme: TextSelectionThemeData(cursorColor: p.accent, selectionColor: peri.withValues(alpha: .3), selectionHandleColor: p.accent),
      switchTheme: SwitchThemeData(
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.accent : p.line),
        thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.card : p.mute),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      colorScheme: ColorScheme.fromSeed(seedColor: peri, brightness: p.dark ? Brightness.dark : Brightness.light, primary: p.accent, surface: p.card));

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'habire',
        debugShowCheckedModeBanner: false,
        locale: const Locale('tr'),
        supportedLocales: const [Locale('tr')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: _theme(Palette.light),
        darkTheme: _theme(Palette.night),
        builder: (x, child) {
          c = MediaQuery.platformBrightnessOf(x) == Brightness.dark ? Palette.night : Palette.light;
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: c.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
            child: ColoredBox(
              color: c.line,
              child: Center(
                child: ConstrainedBox(
                  // Geniş ekranda (tarayıcı) telefon genişliğinde göster.
                  constraints: const BoxConstraints(maxWidth: 430),
                  child: ClipRect(child: MediaQuery.withClampedTextScaling(maxScaleFactor: 1.25, child: child!)),
                ),
              ),
            ),
          );
        },
        home: const _Home(),
      );
}

class _Home extends StatelessWidget {
  const _Home();
  @override
  Widget build(BuildContext context) {
    // Tema değişince sabit (const) parçalar da yeni renklerle kurulsun.
    return KeyedSubtree(
      key: ValueKey(MediaQuery.platformBrightnessOf(context)),
      child: ListenableBuilder(
          listenable: store,
          builder: (_, __) => AnimatedSwitcher(duration: const Duration(milliseconds: 420), child: store.started && store.profile.name.isNotEmpty ? const Shell() : const Welcome())),
    );
  }
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  int tab = 0;
  final day = ValueNotifier<DateTime>(store.now());
  late String opened = dayKey(store.now());

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    clock.isActive; // sayacı başlat
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    clock.cancel();
    day.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s != AppLifecycleState.resumed) {
      store.flush();
      if (cloud.dirty) cloud.sync();
      return;
    }
    _rollover();
    setState(() {});
    store.refreshSteps();
    store.checkReminders();
    cloud.sync();
  }

  /// Gece yarısı geçtiyse yeni güne geç; değilse bakılan gün kalsın.
  void _rollover() {
    if (opened == dayKey(store.now())) return;
    opened = dayKey(store.now());
    day.value = store.now();
    setState(() {});
  }
  late final Timer clock = Timer.periodic(const Duration(seconds: 20), (_) => _rollover());

  void _add() {
    _rollover();
    if (tab != 0) day.value = store.now();
    openComposer(context, day: day.value);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        resizeToAvoidBottomInset: false,
        body: Stack(children: [
          Positioned.fill(
            child: ListenableBuilder(listenable: Listenable.merge([store, cloud]), builder: (_, __) => AnimatedSwitcher(
              duration: const Duration(milliseconds: 160),
              switchInCurve: Curves.easeOut,
              // Yeni sayfa kendi zeminiyle gelir; eskisi alttan görünmez.
              child: ColoredBox(key: ValueKey(tab), color: c.bg, child: switch (tab) {
                0 => TodayPage(day: day, onWeigh: () => setState(() => tab = 1)), 1 => TopVeil(child: TrendPage(key: ValueKey('gidisat'))), 2 => TopVeil(child: AskPage(key: const ValueKey('sor'))), _ => TopVeil(child: ProfilePage(key: const ValueKey('ben'), onDay: (d) {
                  day.value = dayKey(d) == dayKey(store.now()) ? store.now() : d;
                  setState(() => tab = 0);
                })),
              }),
            )),
          ),
          Positioned(
            left: 0, right: 0, bottom: 0,
            child: LiquidBar(index: tab, onAdd: _add, onTab: (i) => setState(() {
              if (i == 0 && tab == 0) day.value = store.now();
              tab = i;
            })),
          ),
        ]),
      );
}
