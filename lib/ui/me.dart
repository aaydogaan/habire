import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../core/calorie.dart';
import '../core/gemini.dart';
import '../core/cloud.dart';
import '../core/reminders.dart';
import '../core/steps.dart';
import '../core/version.dart';
import 'liquid_h.dart';
import 'quantity.dart';
import 'theme.dart';

/// Profildeki dişliden açılır.
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  static const dayNames = ['Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', 'Cuma', 'Cumartesi', 'Pazar'];

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: c.bg,
        body: TopVeil(child: ListenableBuilder(listenable: store, builder: (context, _) {
          final p = store.profile, pad = MediaQuery.paddingOf(context);
          final sug = store.suggestedAdjustment;
          return ListView(padding: EdgeInsets.fromLTRB(24, pad.top + 10, 24, pad.bottom + 30), children: [
            Align(alignment: Alignment.centerLeft, child: IconBtn(Icons.arrow_back_rounded, 'Geri', size: 44, bg: c.card, onTap: () => Navigator.pop(context))),
            const SizedBox(height: 18),
            Text('Ayarlar', style: ts(30, w: 800, h: 1.15)),
            const SizedBox(height: 6),
            Text('Tahmini yakımın ${n0(tdee(p, store.weight, store.now()) + store.adjustment)} kcal, hedefin ${n0(store.target)} kcal.', style: ts(16, color: c.mute)),
            if (sug != null) ...[
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(28)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('Hedefini düzeltelim mi?', style: ts(18, w: 800)),
                  const SizedBox(height: 4),
                  Text('Tartın formülden biraz farklı söylüyor. Yeni hedefin '
                      '${n0(dailyTarget(p, store.weight, store.now(), adjustment: sug))} kcal olur.', style: ts(15.5, color: c.mute)),
                  const SizedBox(height: 14),
                  Btn('Uygula', height: 50, onTap: () => store.change(() => store.adjustment = sug)),
                ]),
              ),
            ],
            const SizedBox(height: 22),
            _Row('Bilgilerin', '${p.ageAt(store.now())} yaş, ${p.height.round()} cm', () => openProfile(context)),
            _Row('Hedef kilo', '${n1(p.goalWeight)} kg', () => openProfile(context)),
            _Row('Günlük açık', '${n0(p.deficit)} kcal', () => sheet(context, const _DeficitSheet())),
            _Row('Tartı günleri', store.weighDays.length == 1 ? dayNames[store.weighDays.first - 1] : ([...store.weighDays]..sort()).map((d) => const ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'][d - 1]).join(' ve '), () => sheet(context, const _WeighSheet())),
            _Row('Haftalık tatlı hakkı', '${store.treatLimit}', () => sheet(context, const _TreatSheet())),
            _Row('Gemini', store.hasKey ? 'Bağlı' : 'Bağlı değil', () => sheet(context, const _GeminiSheet())),
            if (stepsSupported)
              _Row('Adım ve uyku', store.steps == null ? 'Sağlık\'a bağla' : n0(store.steps!), () => store.refreshSteps(ask: true)),
            _Row('Sonradan eklenenler', '${store.learned.length}', store.learned.isEmpty ? null : () => sheet(context, const _LearnedSheet())),
            ListenableBuilder(listenable: cloud, builder: (_, __) => _Row('Bulut kaydı', cloudText(), () => sheet(context, const _CloudSheet()))),
            _Row('Yedek', 'Al ya da yükle', () => sheet(context, const _BackupSheet())),
            const SizedBox(height: 22),
            Text('Kalori ve süreler tahmindir. Besin verisi: U.S. Department of Agriculture, FoodData Central (fdc.nal.usda.gov) ve '
                '© Open Food Facts katkıcıları (openfoodfacts.org), ODbL 1.0. Yazı tipi: Manrope (OFL).', style: ts(13.5, color: c.mute)),
            const SizedBox(height: 26),
            Center(child: LogoShape.h(height: 22, color: c.mute)),
            const SizedBox(height: 8),
            Text('Her gün küçük adımlarla.', textAlign: TextAlign.center, style: ts(14, w: 700, color: c.mute)),
            const SizedBox(height: 6),
            Text('Geliştirici Recep Aydoğan\nSürüm $appVersion ($appBuild)', textAlign: TextAlign.center, style: ts(12.5, w: 600, color: c.mute)),
          ]);
        })),
      );
}

class _DeficitSheet extends StatelessWidget {
  const _DeficitSheet();
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (_, __) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Günlük açık', style: ts(26, w: 800)),
          const SizedBox(height: 14),
          DeficitPicker(),
          const SizedBox(height: 20),
          Btn('Tamam', onTap: () => Navigator.pop(context)),
        ]),
      );
}

class DeficitPicker extends StatelessWidget {
  DeficitPicker({super.key});
  @override
  Widget build(BuildContext context) {
    final d = store.arrivalDate;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        for (final k in const [400.0, 500.0, 600.0, 700.0])
          Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Tag(n0(k), pad: 0, on: store.profile.deficit == k, onTap: () => store.change(() => store.profile = store.profile.copy(deficit: k))))),
      ]),
      const SizedBox(height: 16),
      Text(store.weight <= store.profile.goalWeight ? 'Hedeftesin, açık uygulanmıyor. Günde ${n0(store.target)} kcal ile kilonu korursun.'
          : 'Günde ${n0(store.target)} kcal yersin, haftada yaklaşık ${n1(store.profile.deficit * 7 / kcalPerKg)} kilo verirsin.'
          '${d == null ? '' : ' Tahmini varış ${monthPart(d)}.'}', style: ts(16, color: c.mute)),
    ]);
  }
}

class _WeighSheet extends StatelessWidget {
  const _WeighSheet();
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (_, __) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Tartı günleri', style: ts(26, w: 800)),
          const SizedBox(height: 6),
          Text('Haftada bir ya da iki gün seç.', style: ts(15.5, color: c.mute)),
          const SizedBox(height: 16),
          WeighPicker(),
          const SizedBox(height: 20),
          Btn('Tamam', onTap: () => Navigator.pop(context)),
        ]),
      );
}

/// Gün, saat ve bildirim. En fazla iki gün: üçüncüyü seçince en eski seçim düşer.
class WeighPicker extends StatefulWidget {
  WeighPicker({super.key});
  @override
  State<WeighPicker> createState() => _WeighPickerState();
}

class _WeighPickerState extends State<WeighPicker> {
  bool denied = false, tested = false;
  bool get active => store.remind && !store.remindBlocked;

  Future<void> _test() async {
    final ok = await sendTestReminder();
    if (mounted) setState(() => ok ? tested = true : denied = true);
  }

  void _day(int d) => store.change(() {
        final l = [...store.weighDays];
        if (l.contains(d)) {
          if (l.length > 1) l.remove(d);
        } else {
          l.add(d);
          if (l.length > 2) l.removeAt(0);
        }
        store.weighDays = l;
      });

  Future<void> _remind() async {
    if (store.remind && !store.remindBlocked) return store.change(() => store.remind = false);
    final ok = await askReminderPermission();
    if (!mounted) return;
    setState(() => denied = !ok);
    if (ok) {
      store.change(() {
        store.remind = true;
        store.remindBlocked = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          for (var d = 1; d <= 7; d++)
            Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Tag(const ['Pt', 'Sa', 'Ça', 'Pe', 'Cu', 'Ct', 'Pz'][d - 1], pad: 0, min: 0, on: store.weighDays.contains(d), onTap: () => _day(d)))),
        ]),
        const SizedBox(height: 18),
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Expanded(child: Text('Bildirim saati', style: ts(17, w: 700))),
          Text(clock(store.weighMinute / 60), style: ts(34, w: 800, h: 1.1)),
        ]),
        const SizedBox(height: 4),
        // Kilo gibi kaydırılır: 5 dakikalık adımlar, saat başında belirgin titreşim.
        Ruler(value: store.weighMinute / 5, step: 1, major: 12, min: 4 * 12, max: 23 * 12 + 11, gap: 11,
            label: (v) => clock(v / 12), onChanged: (v) => store.change(() => store.weighMinute = (v * 5).round())),
        const SizedBox(height: 14),
        Press(
          onTap: _remind,
          selected: active,
          child: Container(
            constraints: const BoxConstraints(minHeight: 60),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            decoration: BoxDecoration(color: c.sunk, borderRadius: BorderRadius.circular(22)),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text('Hatırlat', style: ts(16.5, w: 700)),
                  Text(denied || store.remindBlocked
                      ? (remindersSupported ? 'İzin kapalı. Telefonun ayarlarından bildirimleri aç.' : 'Tarayıcıda çalışmaz, telefonda çalışır.')
                      : '3 gün kala, bir gün önce ve o sabah', style: ts(14, color: denied || store.remindBlocked ? c.slipText : c.mute)),
                ]),
              ),
              IgnorePointer(child: ExcludeSemantics(child: Switch.adaptive(value: active, activeTrackColor: c.accent, onChanged: (_) {}))),
            ]),
          ),
        ),
        if (active)
          Align(
            alignment: Alignment.centerLeft,
            child: Press(
              onTap: _test,
              child: Padding(padding: const EdgeInsets.fromLTRB(4, 14, 12, 10), child: Text(tested ? 'Uygulamadan çık, birazdan gelir' : 'Şimdi dene', style: ts(15.5, w: 700, color: c.accent))),
            ),
          ),
      ]);
}

String clock(double hours) {
  final m = (hours * 60).round();
  return '${(m ~/ 60).toString().padLeft(2, '0')}.${(m % 60).toString().padLeft(2, '0')}';
}

class _Row extends StatelessWidget {
  final String a, b;
  final VoidCallback? onTap;
  const _Row(this.a, this.b, this.onTap);
  @override
  Widget build(BuildContext context) => Press(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 62),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
          child: Row(children: [
            Expanded(flex: 6, child: Text(a, style: ts(17, w: 700))),
            const SizedBox(width: 12),
            Expanded(flex: 5, child: Text(b, textAlign: TextAlign.right, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15.5, color: c.mute))),
            if (onTap != null) Icon(Icons.chevron_right_rounded, color: c.mute),
          ]),
        ),
      );
}

double? _num(String s) => double.tryParse(s.trim().replaceAll(',', '.'));
Color get _bad => c.dark ? const Color(0xFFFFB3AE) : const Color(0xFFB3261E);

class _TreatSheet extends StatelessWidget {
  const _TreatSheet();
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (_, __) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Haftalık tatlı hakkı', style: ts(26, w: 800)),
          const SizedBox(height: 6),
          Text('Bu hafta ${store.treatsThisWeek} kez kullandın. "Yesem mi?" buna göre cevap verir. Aynı öğündeki tatlılar bir sayılır.', style: ts(15.5, color: c.mute)),
          const SizedBox(height: 18),
          Row(children: [
            for (final k in [1, 2, 3, 4])
              Padding(padding: const EdgeInsets.only(right: 8),
                  child: Tag('$k', on: store.treatLimit == k, onTap: () => store.change(() => store.treatLimit = k))),
          ]),
          const SizedBox(height: 20),
          Btn('Tamam', onTap: () => Navigator.pop(context)),
        ]),
      );
}

class _LearnedSheet extends StatelessWidget {
  const _LearnedSheet();
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (_, __) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Sonradan eklenenler', style: ts(26, w: 800)),
          const SizedBox(height: 8),
          if (store.learned.isEmpty) Text('Liste boş.', style: ts(16, color: c.mute)),
          for (final f in store.learned.reversed)
            Row(children: [
              Expanded(child: Text(f.name, style: ts(16.5, w: 650))),
              Text('${n0(store.usual(f).kcal)} kcal', style: ts(15, color: c.mute)),
              const SizedBox(width: 8),
              Press(onTap: () => store.forget(f),
                  child: Padding(padding: const EdgeInsets.all(13), child: Text('Unut', style: ts(15, w: 700, color: c.accent)))),
            ]),
        ]),
      );
}

class _BackupSheet extends StatefulWidget {
  const _BackupSheet();
  @override
  State<_BackupSheet> createState() => _BackupSheetState();
}

class _BackupSheetState extends State<_BackupSheet> {
  final t = TextEditingController();
  String? msg;
  bool ok = true, confirm = false;
  @override
  void dispose() {
    t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Yedek', style: ts(26, w: 800)),
        const SizedBox(height: 6),
        Text('${cloud.signedIn ? 'Kaydın buluta da gidiyor. Ek olarak elinde dursun istersen' : 'Uygulamayı silersen kayıtların da silinir.'} Yedeği kopyalayıp Notlar\'a yapıştırman yeter. '
            'Gemini anahtarı ve fotoğraflar bu metne girmez.', style: ts(15.5, color: c.mute)),
        const SizedBox(height: 18),
        Btn('Yedeği kopyala', onTap: () async {
          await Clipboard.setData(ClipboardData(text: jsonEncode(store.toJson())));
          if (mounted) setState(() { ok = true; msg = 'Kopyalandı.'; });
        }),
        const SizedBox(height: 22),
        TextField(controller: t, maxLines: 2, minLines: 1, style: ts(15), onChanged: (_) => setState(() => confirm = false),
            decoration: field('Yedeği buraya yapıştır')),
        const SizedBox(height: 10),
        Btn(confirm ? 'Şimdiki kayıtların yerine geçsin' : 'Geri yükle', primary: false,
            onTap: t.text.trim().isEmpty ? null : () => setState(() {
              if (!confirm) {
                confirm = true;
                return;
              }
              confirm = false;
              ok = store.import(t.text.trim());
              msg = ok ? 'Geri yüklendi.' : 'Bu metin bir Habire yedeği değil. Kayıtlarına dokunmadım.';
            })),
        if (store.previous != null)
          Press(
            onTap: () => setState(() {
              ok = store.import(store.previous!);
              msg = ok ? 'Önceki kayıt geri geldi. Az önceki de "önceki kayıt" oldu.' : 'Önceki kayıt okunamadı.';
            }),
            child: Padding(padding: const EdgeInsets.fromLTRB(4, 16, 4, 6), child: Text('Önceki kaydı geri getir', style: ts(15.5, w: 700, color: c.accent))),
          ),
        if (msg != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(msg!, style: ts(15, w: 650, color: ok ? c.accent : _bad))),
      ]);
}

Future<void> openCloud(BuildContext context) => sheet(context, const _CloudSheet());
String cloudText() => switch (cloud.state) {
      CloudState.off => 'Kapalı',
      CloudState.busy => 'Eşitleniyor',
      CloudState.offline => 'Bekliyor',
      CloudState.conflict => 'Karar bekliyor',
      CloudState.expired => 'Yeniden giriş gerekli',
      CloudState.ready => cloud.dirty ? 'Birazdan gönderilecek' : (cloud.photosWaiting > 0 ? '${cloud.photosWaiting} fotoğraf bekliyor' : 'Güncel'),
    };

class _CloudSheet extends StatefulWidget {
  const _CloudSheet();
  @override
  State<_CloudSheet> createState() => _CloudSheetState();
}

class _CloudSheetState extends State<_CloudSheet> {
  final url = TextEditingController(), key = TextEditingController(), mail = TextEditingController(text: cloud.email), pass = TextEditingController();
  String? msg;
  bool ok = false, busy = false;

  @override
  void dispose() {
    for (final t in [url, key, mail, pass]) {
      t.dispose();
    }
    super.dispose();
  }

  Future<void> _go(bool create) async {
    if (!cloud.configured) {
      final u = Cloud.cleanUrl(url.text), k = key.text.trim();
      if (u == null) return setState(() { ok = false; msg = 'Proje adresi https://....supabase.co biçiminde olmalı.'; });
      if (k.startsWith('sb_secret_') || k.length < 20) return setState(() { ok = false; msg = 'Publishable anahtarı yapıştır. Secret anahtar telefona konmaz.'; });
      cloud.url = u;
      cloud.key = k;
    }
    if (!mail.text.contains('@') || pass.text.length < 8) return setState(() { ok = false; msg = 'E-postanı ve en az 8 karakterlik bir şifre yaz.'; });
    setState(() { busy = true; msg = null; });
    try {
      if (create) {
        ok = await cloud.signUp(mail.text, pass.text);
        msg = ok ? null : 'E-postana bir onay bağlantısı geldi. Ona dokun, açılan sayfa hata verse de onay tamamdır. Sonra buradan Giriş yap.';
        ok = true;
      } else {
        await cloud.signIn(mail.text, pass.text);
      }
      if (cloud.signedIn) pass.clear();
    } on CloudError catch (e) {
      ok = false;
      msg = e.message;
      if (cloudFromUser && !cloud.signedIn) cloud.url = cloud.key = ''; // yanlış proje bilgisi düzeltilebilsin
    }
    if (mounted) setState(() => busy = false);
  }

  bool get cloudFromUser => url.text.isNotEmpty;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: cloud,
        builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Bulut kaydı', style: ts(26, w: 800)),
          const SizedBox(height: 6),
          if (cloud.state == CloudState.conflict) ..._conflict() else if (cloud.signedIn) ..._in() else ..._out(),
          if (msg != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(msg!, style: ts(15, w: 650, color: ok ? c.accent : _bad))),
        ]),
      );

  List<Widget> _out() => [
        Text(cloud.state == CloudState.expired ? 'Oturumun kapandı. Kaydın telefonda duruyor, giriş yapınca kaldığı yerden gönderilir.'
            : 'İlk kez kullanıyorsan e-posta ve yeni bir şifre yazıp Hesap aç. Uygulamayı silsen de aynı hesapla girince kaydın geri gelir.', style: ts(15.5, color: c.mute)),
        const SizedBox(height: 18),
        if (!cloud.configured || cloudFromUser) ...[
          TextField(controller: url, keyboardType: TextInputType.url, autocorrect: false, style: ts(16), decoration: field('Proje adresi')),
          const SizedBox(height: 10),
          TextField(controller: key, autocorrect: false, enableSuggestions: false, style: ts(16), decoration: field('Publishable anahtar')),
          const SizedBox(height: 10),
        ],
        AutofillGroup(
          child: Column(children: [
            TextField(controller: mail, keyboardType: TextInputType.emailAddress, autocorrect: false, autofillHints: const [AutofillHints.email], style: ts(16), decoration: field('E-posta')),
            const SizedBox(height: 10),
            TextField(controller: pass, obscureText: true, autofillHints: const [AutofillHints.password], style: ts(16), decoration: field('Şifre')),
          ]),
        ),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: Btn('Hesap aç', primary: false, onTap: busy ? null : () => _go(true))),
          const SizedBox(width: 10),
          Expanded(child: Btn(busy ? 'Bağlanıyor' : 'Giriş yap', onTap: busy ? null : () => _go(false))),
        ]),
      ];

  List<Widget> _in() => [
        Text(cloud.error ?? 'Her değişiklik birkaç saniye içinde buluta gider.', style: ts(15.5, color: cloud.error == null ? c.mute : _bad)),
        const SizedBox(height: 14),
        _Row('Hesap', cloud.email, null),
        _Row('Durum', cloudText(), null),
        if (cloud.syncedAt != null) _Row('Son eşitleme', DateFormat('d MMMM HH:mm', 'tr').format(cloud.syncedAt!), null),
        const SizedBox(height: 14),
        _Row('Eski bir güne dön', 'Kopyaları gör', () => sheet(context, const _CopiesSheet())),
        const SizedBox(height: 14),
        Text('Yemeklerin, kiloların, ayarların ve fotoğrafların buluta gider. Gemini anahtarın güvenlik için sadece telefonda kalır.', style: ts(14, color: c.mute)),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: Btn('Çıkış yap', primary: false, onTap: cloud.signOut)),
          const SizedBox(width: 10),
          Expanded(child: Btn('Şimdi eşitle', onTap: cloud.state == CloudState.busy ? null : cloud.sync)),
        ]),
      ];

  List<Widget> _conflict() {
    final r = cloud.other!;
    final n = (r.data['entries'] as List?)?.length ?? 0;
    return [
      Text('Bulutta başka bir kayıt var. Hangisiyle devam edelim? Seçmediğin, Yedek ekranında "önceki kayıt" olarak durur.', style: ts(15.5, color: c.mute)),
      const SizedBox(height: 14),
      _Row('Bulutta', '$n yemek, ${DateFormat('d MMMM HH:mm', 'tr').format(r.at)}', null),
      _Row('Bu telefonda', '${store.entries.length} yemek', null),
      if (cloud.error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(cloud.error!, style: ts(15, w: 650, color: _bad))),
      const SizedBox(height: 18),
      Btn('Buluttakini kullan', onTap: () => cloud.resolve(useCloud: true)),
      const SizedBox(height: 10),
      Btn('Telefondakini kullan', primary: false, onTap: () => cloud.resolve(useCloud: false)),
    ];
  }
}

class _CopiesSheet extends StatefulWidget {
  const _CopiesSheet();
  @override
  State<_CopiesSheet> createState() => _CopiesSheetState();
}

class _CopiesSheetState extends State<_CopiesSheet> {
  List<OldCopy>? list;
  OldCopy? picked;
  String? msg;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final l = await cloud.copies();
      if (mounted) setState(() => list = l);
    } catch (e) {
      if (mounted) setState(() => msg = e is CloudError ? e.message : 'Kopyalar okunamadı.');
    }
  }

  String _name(OldCopy x) => x.safe ? '${DateFormat('d MMMM HH:mm', 'tr').format(x.at)}, silmeden önce' : DateFormat('d MMMM y', 'tr').format(x.at);

  Future<void> _restore() async {
    setState(() {
      busy = true;
      msg = null;
    });
    try {
      await cloud.restore(picked!);
      if (!mounted) return;
      final nav = Navigator.of(context), name = _name(picked!);
      nav.pop();
      toast(nav.context, '$name geri geldi.');
      return;
    } catch (e) {
      msg = e is CloudError ? e.message : 'Geri alınamadı. Kaydına dokunmadım.';
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Eski bir güne dön', style: ts(26, w: 800)),
        const SizedBox(height: 6),
        Text('Son 90 günün her biri, daha eskide her ayın bir kopyası durur. Şimdiki kaydın da "önceki kayıt" olarak saklanır.', style: ts(15.5, color: c.mute)),
        const SizedBox(height: 12),
        if (picked != null) ...[
          Text('${_name(picked!)} haline dönülsün mü?', style: ts(18, w: 800)),
          const SizedBox(height: 4),
          Text('O kopyada ${picked!.meals} yemek var, şu an ${store.entries.length}.', style: ts(15.5, color: c.mute)),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(child: Btn('Vazgeç', primary: false, onTap: busy ? null : () => setState(() => picked = null))),
            const SizedBox(width: 10),
            Expanded(child: Btn(busy ? 'Getiriliyor' : 'Geri dön', onTap: busy ? null : _restore)),
          ]),
        ] else if (list == null && msg == null)
          Padding(padding: const EdgeInsets.symmetric(vertical: 20), child: Text('Kopyalar getiriliyor', style: ts(16, color: c.mute)))
        else if (list != null && list!.isEmpty)
          Padding(padding: const EdgeInsets.symmetric(vertical: 20), child: Text('Henüz kopya yok.', style: ts(16, color: c.mute)))
        else if (list != null)
          for (final x in list!) _Row(_name(x), '${x.meals} yemek', () => setState(() => picked = x)),
        if (msg != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(msg!, style: ts(15, w: 650, color: _bad))),
      ]);
}

class _GeminiSheet extends StatefulWidget {
  const _GeminiSheet();
  @override
  State<_GeminiSheet> createState() => _GeminiSheetState();
}

class _GeminiSheetState extends State<_GeminiSheet> {
  final t = TextEditingController();
  String? msg;
  bool ok = false, busy = false;
  @override
  void dispose() {
    t.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    setState(() {
      busy = true;
      msg = null;
    });
    try {
      final key = Gemini.clean(t.text);
      await store.gemini.test(key);
      await Gemini.saveKey(key);
      store.change(() => store.hasKey = true);
      ok = true;
      msg = 'Bağlandı.';
      t.clear();
    } on GeminiError catch (e) {
      ok = false;
      msg = e.message;
    } catch (_) {
      ok = false;
      msg = 'Anahtar bu cihaza kaydedilemedi.';
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Gemini', style: ts(26, w: 800)),
          const SizedBox(height: 6),
          Text('Fotoğraftan yemek tanır, listede olmayanı tahmin eder ve "Yesem mi?" cevabını yazar. Google\'a yalnızca '
              'fotoğraf ya da yazdığın yemek ve kalan kalorin gider. "Kayıtlarına sor"da ise kayıt özetin de gider, orada ayrıca sorarım.', style: ts(15.5, color: c.mute)),
          const SizedBox(height: 18),
          if (!store.hasKey) ...[
            TextField(controller: t, obscureText: true, autocorrect: false, enableSuggestions: false,
                onChanged: (_) => setState(() {}), style: ts(16), decoration: field('API anahtarını yapıştır')),
            const SizedBox(height: 12),
            Btn(busy ? 'Deniyor' : 'Bağla', onTap: busy || t.text.trim().isEmpty ? null : _connect),
          ] else ...[
            _Row('Bugün kalan', '${store.aiLeft} / ${store.aiDailyCap} istek', null),
            _Row('Bu ay harcanan', 'yaklaşık ${store.aiCostThisMonth.toStringAsFixed(3).replaceAll('.', ',')} \$', null),
            const SizedBox(height: 16),
            Text('Günlük sınır', style: ts(15, w: 650, color: c.mute)),
            const SizedBox(height: 8),
            Row(children: [
              for (final n in [10, 20, 40])
                Padding(padding: const EdgeInsets.only(right: 8),
                    child: Tag('$n', on: store.aiDailyCap == n, onTap: () => store.change(() => store.aiDailyCap = n))),
            ]),
            const SizedBox(height: 18),
            Btn('Anahtarı sil', primary: false, onTap: () async {
              await Gemini.deleteKey();
              store.change(() => store.hasKey = false);
              if (mounted) setState(() => msg = null);
            }),
          ],
          if (msg != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(msg!, style: ts(15, w: 650, color: ok ? c.accent : _bad))),
        ]),
      );
}

Future<void> openBackup(BuildContext context) => sheet(context, const _BackupSheet());

/// Karşılamadaki "Kaydım var": yeni telefonda eski kaydı getirir.
Future<void> openRestore(BuildContext context) => sheet(context, Builder(builder: (x) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Kaydını getir', style: ts(26, w: 800)),
      const SizedBox(height: 6),
      Text('Eski telefonda bulut kaydı açıksa giriş yapman yeter.', style: ts(15.5, color: c.mute)),
      const SizedBox(height: 18),
      Btn('Buluttan getir', onTap: () {
        Navigator.pop(x);
        openCloud(context);
      }),
      const SizedBox(height: 10),
      Btn('Kopyaladığım yedekten', primary: false, onTap: () {
        Navigator.pop(x);
        openBackup(context);
      }),
    ])));
Future<void> openProfile(BuildContext context) => sheet(context, const _ProfileSheet());

class _ProfileSheet extends StatefulWidget {
  const _ProfileSheet();
  @override
  State<_ProfileSheet> createState() => _ProfileSheetState();
}

class _ProfileSheetState extends State<_ProfileSheet> {
  late final name = TextEditingController(text: store.profile.name);
  late final h = TextEditingController(text: '${store.profile.height.round()}');
  late final s = TextEditingController(text: n1(store.profile.startWeight));
  late final g = TextEditingController(text: n1(store.profile.goalWeight));
  late DateTime birth = store.profile.birth;
  String? error;
  @override
  void dispose() {
    name.dispose();
    h.dispose();
    s.dispose();
    g.dispose();
    super.dispose();
  }

  void _save() {
    final a = _num(h.text), b = _num(s.text), k = _num(g.text);
    String? e;
    if (name.text.trim().isEmpty) {
      e = 'Adını yaz.';
    } else if (a == null || a < 120 || a > 230) {
      e = 'Boyunu santimetre olarak yaz.';
    } else if (b == null || b < 40 || b > 250 || k == null || k > 250) {
      e = 'Kiloları sayı olarak yaz.';
    } else if (k > b) {
      e = 'Hedefin başlangıç kilondan yüksek olamaz.';
    } else if (k < 18.5 * a * a / 10000) {
      e = 'Bu hedef boyuna göre sağlıklı aralığın altında. En az ${n1(18.5 * a * a / 10000)} olabilir.';
    }
    if (e != null) {
      setState(() => error = e);
      return;
    }
    store.change(() => store.profile = store.profile.copy(name: name.text.trim(), birth: birth, height: a!, startWeight: b!, goalWeight: k!));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Bilgilerin', style: ts(26, w: 800)),
        const SizedBox(height: 16),
        Text('Adın', style: ts(15, w: 650, color: c.mute)),
        const SizedBox(height: 6),
        TextField(controller: name, textCapitalization: TextCapitalization.words, style: ts(18, w: 700), decoration: field('Adını yaz')),
        const SizedBox(height: 14),
        for (final (l, t, u) in [('Boy', h, 'cm'), ('Başlangıç kilosu', s, 'kg'), ('Hedef kilo', g, 'kg')]) ...[
          Text(l, style: ts(15, w: 650, color: c.mute)),
          const SizedBox(height: 6),
          TextField(controller: t, keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))], style: ts(18, w: 700), decoration: field('', suffix: u)),
          const SizedBox(height: 14),
        ],
        Text('Doğum tarihi', style: ts(15, w: 650, color: c.mute)),
        const SizedBox(height: 6),
        Btn('${birth.day}.${birth.month}.${birth.year}', primary: false, onTap: () async {
          final d = await showDatePicker(context: context, initialDate: birth, firstDate: DateTime(1930), lastDate: addDays(store.now(), -365 * 18));
          if (d != null) setState(() => birth = d);
        }),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(error!, style: ts(15, w: 650, color: _bad))),
        const SizedBox(height: 18),
        Btn('Kaydet', onTap: _save),
      ]);
}
