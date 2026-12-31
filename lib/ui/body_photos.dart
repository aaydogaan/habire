import 'dart:async';
import 'package:camera/camera.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../core/calorie.dart';
import '../core/reminders.dart';
import '../core/store.dart';
import 'photos.dart';
import 'theme.dart';

String _weightLine(DateTime d) => switch (store.weightAt(d)) { final w? => '${n1(w)} kg', null => 'tartı yok' };

/// Zaman akışı: her çekim günü, kilosu ve üç poz.
class BodyPhotosPage extends StatelessWidget {
  const BodyPhotosPage({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final days = store.bodyDays;
          return SubPage(
            bottom: Row(children: [
              if (days.length > 1) ...[
                Expanded(child: Btn('Karşılaştır', primary: false, onTap: () => go(context, const ComparePage()))),
                const SizedBox(width: 10),
              ],
              Expanded(child: Btn('Fotoğraf çek', onTap: () => go(context, const CapturePage()))),
            ]),
            children: [
              Text('Gelişim fotoğrafları', style: ts(30, w: 800, h: 1.15)),
              const SizedBox(height: 6),
              Text('Ayda bir, aynı yerde, aynı ışıkta. Önceki pozun silüeti ekranda durur, aynı duruşu yakalarsın.', style: ts(16, color: c.mute)),
              const SizedBox(height: 16),
              Panel(child: _RemindRow()),
              const SizedBox(height: 24),
              if (days.isEmpty)
                Text(cloud.signedIn ? 'Fotoğrafların bu telefonda ve kendi bulut hesabında durur. Herkese açık değildir.' : 'Fotoğrafların bu telefonda durur. Bulut kaydını açarsan hesabına da yedeklenir.', style: ts(16, color: c.mute)),
              for (final d in days) ...[
                Row(children: [
                  Expanded(child: Text(DateFormat('d MMMM y', 'tr').format(d), style: ts(18, w: 800))),
                  Text(_weightLine(d), style: ts(16, w: 700, color: c.mute)),
                ]),
                const SizedBox(height: 10),
                Row(children: [
                  for (final p in Pose.values) ...[
                    if (p != Pose.on) const SizedBox(width: 8),
                    Expanded(
                        child: Press(
                          label: '${p.label} fotoğrafı',
                          onTap: store.hasBody(d, p)
                              ? () => go(context, _PhotoView(day: d, pose: p))
                              : daysBetween(d, store.now()) == 0 ? () => go(context, CapturePage(pose: p)) : null,
                          child: AspectRatio(
                            aspectRatio: 3 / 4,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(20),
                              child: store.hasBody(d, p) ? KeyPhoto(Store.bodyKey(d, p))
                                  : ColoredBox(color: c.sunk, child: Center(child: Text(p.label, style: ts(14, w: 650, color: c.mute)))),
                            ),
                          ),
                        ),
                    ),
                  ],
                ]),
                const SizedBox(height: 26),
              ],
            ],
          );
        },
      );
}

class _RemindRow extends StatefulWidget {
  @override
  State<_RemindRow> createState() => _RemindRowState();
}

class _RemindRowState extends State<_RemindRow> {
  String? note;
  Future<void> _tap() async {
    if (!store.photoRemind) {
      final ok = await askReminderPermission();
      if (!mounted) return;
      note = ok ? null : (remindersSupported ? 'Bildirim izni kapalı, telefonun ayarlarından açabilirsin.' : 'Bildirim telefonda çalışır.');
    }
    store.change(() => store.photoRemind = !store.photoRemind);
    store.syncReminders();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => Press(
        onTap: _tap,
        selected: store.photoRemind,
        child: Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Ayda bir hatırlat', style: ts(16.5, w: 700)),
            Text(note ?? 'Son çekimden 30 gün sonra', style: ts(14, color: c.mute)),
          ])),
          IgnorePointer(child: ExcludeSemantics(child: Switch.adaptive(value: store.photoRemind, activeTrackColor: c.accent, onChanged: (_) {}))),
        ]),
      );
}

class _PhotoView extends StatelessWidget {
  final DateTime day;
  final Pose pose;
  const _PhotoView({required this.day, required this.pose});
  @override
  Widget build(BuildContext context) => SubPage(
        actions: [
          IconBtn(CupertinoIcons.trash, 'Fotoğrafı sil', size: 44, bg: c.card, onTap: () async {
            final yes = await sheet<bool>(context, Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Fotoğraf silinsin mi?', style: ts(24, w: 800)),
              const SizedBox(height: 6),
              Text('Telefondan ve buluttan silinir, geri alınamaz.', style: ts(16, color: c.mute)),
              const SizedBox(height: 18),
              Row(children: [
                Expanded(child: Btn('Kalsın', primary: false, onTap: () => Navigator.pop(context, false))),
                const SizedBox(width: 10),
                Expanded(child: Btn('Sil', onTap: () => Navigator.pop(context, true))),
              ]),
            ]));
            if (yes != true || !context.mounted) return;
            store.removePhotoKey(Store.bodyKey(day, pose));
            Navigator.pop(context);
          }),
        ],
        children: [
          Text('${pose.label}, ${DateFormat('d MMMM y', 'tr').format(day)}', style: ts(24, w: 800, h: 1.2)),
          Text(_weightLine(day), style: ts(16, color: c.mute)),
          const SizedBox(height: 16),
          ClipRRect(borderRadius: BorderRadius.circular(28), child: AspectRatio(aspectRatio: 3 / 4, child: KeyPhoto(Store.bodyKey(day, pose)))),
        ],
      );
}

/// İki tarihi yan yana ya da üst üste kaydırarak karşılaştırır.
class ComparePage extends StatefulWidget {
  const ComparePage({super.key});
  @override
  State<ComparePage> createState() => _ComparePageState();
}

class _ComparePageState extends State<ComparePage> {
  late Pose pose = Pose.values.firstWhere((p) => _days(p).length > 1, orElse: () => Pose.on);
  late DateTime? a = _days(pose).lastOrNull, b = _days(pose).firstOrNull;
  bool slide = true;
  double cut = .5;

  List<DateTime> _days(Pose p) => store.bodyDays.where((d) => store.hasBody(d, p)).toList();
  static final _f = DateFormat('d MMM y', 'tr');

  Future<void> _choose(bool first) async {
    final d = await sheet<DateTime>(context, Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(first ? 'Önce' : 'Sonra', style: ts(24, w: 800)),
      const SizedBox(height: 8),
      for (final x in _days(pose)) InfoRow(DateFormat('d MMMM y', 'tr').format(x), _weightLine(x), strong: false, onTap: () => Navigator.pop(context, x)),
    ]));
    if (d != null) setState(() => first ? a = d : b = d);
  }

  @override
  Widget build(BuildContext context) {
    final l = _days(pose), ready = l.length > 1 && a != null && b != null;
    final wa = a == null ? null : store.weightAt(a!), wb = b == null ? null : store.weightAt(b!);
    return SubPage(children: [
      Text('Önce ve sonra', style: ts(30, w: 800, h: 1.15)),
      const SizedBox(height: 14),
      Row(children: [
        for (final p in Pose.values)
          Padding(padding: const EdgeInsets.only(right: 6), child: Tag(p.label, bg: c.card, on: p == pose, onTap: () => setState(() {
            pose = p;
            a = _days(p).lastOrNull;
            b = _days(p).firstOrNull;
          }))),
      ]),
      const SizedBox(height: 14),
      if (!ready)
        Text('${pose.label} pozdan iki ayrı günün fotoğrafı olunca burada karşılaştırırsın.', style: ts(16, color: c.mute))
      else ...[
        Row(children: [
          Expanded(child: _date('Önce', a!, () => _choose(true))),
          const SizedBox(width: 10),
          Expanded(child: _date('Sonra', b!, () => _choose(false))),
        ]),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: AspectRatio(
            aspectRatio: slide ? 3 / 4 : 3 / 2,
            child: slide ? _slider() : Row(children: [
              Expanded(child: KeyPhoto(Store.bodyKey(a!, pose))),
              const SizedBox(width: 3),
              Expanded(child: KeyPhoto(Store.bodyKey(b!, pose))),
            ]),
          ),
        ),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: Tag('Kaydırmalı', bg: c.card, on: slide, onTap: () => setState(() => slide = true))),
          const SizedBox(width: 8),
          Expanded(child: Tag('Yan yana', bg: c.card, on: !slide, onTap: () => setState(() => slide = false))),
        ]),
        if (wa != null && wb != null) ...[
          const SizedBox(height: 18),
          Text('${daysBetween(a!, b!).abs()} günde ${signedKg(wb - wa)}', style: ts(22, w: 800)),
        ],
      ],
    ]);
  }

  Widget _date(String l, DateTime d, VoidCallback f) => Press(
        onTap: f,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
          decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(20)),
          child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('$l, ${_weightLine(d)}', style: ts(14, w: 600, color: c.mute)),
              Text(_f.format(d), style: ts(16, w: 800)),
            ])),
            Icon(Icons.expand_more_rounded, color: c.mute),
          ]),
        ),
      );

  Widget _slider() => LayoutBuilder(
        builder: (_, box) => Semantics(
          slider: true,
          label: 'Önce ve sonra kaydırıcısı',
          value: '%${(cut * 100).round()}',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => setState(() => cut = (d.localPosition.dx / box.maxWidth).clamp(0, 1)),
            onHorizontalDragUpdate: (d) => setState(() => cut = (d.localPosition.dx / box.maxWidth).clamp(0, 1)),
            child: Stack(fit: StackFit.expand, children: [
              KeyPhoto(Store.bodyKey(b!, pose)),
              ClipRect(clipper: _Left(cut), child: KeyPhoto(Store.bodyKey(a!, pose))),
              Positioned(left: box.maxWidth * cut - 1.5, top: 0, bottom: 0, width: 3, child: const ColoredBox(color: Colors.white)),
              Positioned(
                left: box.maxWidth * cut - 23, bottom: 24,
                child: Container(width: 46, height: 46, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                    child: const Icon(Icons.unfold_more_rounded, color: navy).rotated),
              ),
            ]),
          ),
        ),
      );
}

extension on Widget {
  Widget get rotated => RotatedBox(quarterTurns: 1, child: this);
}

class _Left extends CustomClipper<Rect> {
  final double f;
  const _Left(this.f);
  @override
  Rect getClip(Size s) => Rect.fromLTWH(0, 0, s.width * f, s.height);
  @override
  bool shouldReclip(_Left o) => o.f != f;
}

/// Kamera: önceki fotoğraf yarı saydam üstte durur. Tek başına çekim için geri sayım var.
class CapturePage extends StatefulWidget {
  final Pose pose;
  const CapturePage({super.key, this.pose = Pose.on});
  @override
  State<CapturePage> createState() => _CapturePageState();
}

class _CapturePageState extends State<CapturePage> with WidgetsBindingObserver {
  late Pose pose = widget.pose;
  List<CameraDescription> cams = [];
  CameraController? cam;
  bool front = false, busy = false, failed = false;
  double ghost = .35;
  int delay = 3, left = 0;
  Timer? timer;
  Uint8List? shot;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _open();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    cam?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.inactive || s == AppLifecycleState.paused) {
      final old = cam;
      timer?.cancel();
      setState(() {
        cam = null;
        left = 0;
      });
      old?.dispose();
    } else if (s == AppLifecycleState.resumed && cam == null && shot == null) {
      _open();
    }
  }

  /// Aynı anda tek kamera açılır. Açılırken kapatma ya da çevirme gelirse bitince yeniden bakılır.
  bool opening = false, again = false;
  Future<void> _open() async {
    if (opening) {
      again = true;
      return;
    }
    opening = true;
    final old = cam;
    if (old != null) setState(() => cam = null);
    CameraController? x;
    try {
      await old?.dispose();
      if (cams.isEmpty) cams = await availableCameras();
      if (cams.isEmpty) throw CameraException('yok', 'kamera yok');
      final want = front ? CameraLensDirection.front : CameraLensDirection.back;
      x = CameraController(cams.firstWhere((e) => e.lensDirection == want, orElse: () => cams.first), ResolutionPreset.high,
          enableAudio: false, imageFormatGroup: ImageFormatGroup.jpeg);
      await x.initialize();
      final life = WidgetsBinding.instance.lifecycleState;
      if (!mounted || again || life == AppLifecycleState.paused || life == AppLifecycleState.hidden) {
        await x.dispose();
      } else {
        setState(() {
          cam = x;
          failed = false;
        });
      }
    } catch (e) {
      debugPrint('Kamera: $e');
      x?.dispose().ignore();
      if (mounted && !again) setState(() => failed = true);
    }
    opening = false;
    if (again) {
      again = false;
      if (mounted) await _open();
    }
  }

  void _press() {
    if (left > 0) {
      timer?.cancel();
      return setState(() => left = 0);
    }
    if (delay == 0) {
      _shoot();
      return;
    }
    setState(() => left = delay);
    timer = Timer.periodic(const Duration(seconds: 1), (t) {
      HapticFeedback.lightImpact();
      setState(() => left--);
      if (left == 0) {
        t.cancel();
        _shoot();
      }
    });
  }

  Future<void> _shoot() async {
    final x = cam;
    if (x == null || busy) return;
    setState(() => busy = true);
    try {
      final f = await x.takePicture();
      final b = await f.readAsBytes();
      HapticFeedback.heavyImpact();
      if (mounted) setState(() => shot = b);
    } catch (e) {
      debugPrint('Çekilemedi: $e');
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _gallery() async {
    try {
      final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1400, maxHeight: 1800, imageQuality: 85);
      if (x == null) return;
      final b = await x.readAsBytes();
      if (mounted) setState(() => shot = b);
    } on PlatformException catch (e) {
      debugPrint('Galeri: $e');
    }
  }

  Future<void> _save() async {
    if (busy) return;
    busy = true;
    final k = Store.bodyKey(store.now(), pose);
    forgetPhoto(k);
    try {
      await store.savePhotoKey(k, shot!);
    } finally {
      busy = false;
    }
    store.syncReminders();
    if (!mounted) return;
    final next = Pose.values.where((p) => !store.hasBody(store.now(), p)).firstOrNull;
    if (next == null) return Navigator.pop(context);
    setState(() {
      shot = null;
      pose = next;
    });
    if (cam == null) _open();
  }

  /// Aynı pozun bugünden önceki son fotoğrafı.
  String? get _ghost {
    final d = store.bodyDays.where((d) => daysBetween(d, store.now()) > 0 && store.hasBody(d, pose)).firstOrNull;
    return d == null ? null : Store.bodyKey(d, pose);
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context), old = _ghost;
    Widget light(String t, bool on, VoidCallback f) => Press(onTap: f, selected: on, child: Container(
        height: 44, padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: ShapeDecoration(color: on ? Colors.white : const Color(0x33FFFFFF), shape: const StadiumBorder()),
        child: Center(widthFactor: 1, child: Text(t, style: ts(15, w: 700, color: on ? navy : Colors.white)))));
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xFF000324),
        body: Column(children: [
          Padding(
            padding: EdgeInsets.fromLTRB(16, pad.top + 8, 16, 10),
            child: Row(children: [
              IconBtn(Icons.close_rounded, 'Kapat', size: 44, bg: const Color(0x33FFFFFF), fg: Colors.white, onTap: () => Navigator.pop(context)),
              const Spacer(),
              for (final p in Pose.values) Padding(padding: const EdgeInsets.only(left: 6), child: light(p.label, p == pose, () => setState(() => pose = p))),
            ]),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Center(
                child: AspectRatio(
                  aspectRatio: 3 / 4,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(28),
                    child: Stack(fit: StackFit.expand, children: [
                      const ColoredBox(color: Color(0xFF0E1A58)),
                      if (shot != null)
                        Image.memory(shot!, fit: BoxFit.cover)
                      else if (cam != null && cam!.value.isInitialized)
                        FittedBox(fit: BoxFit.cover, clipBehavior: Clip.hardEdge, child: SizedBox(
                            width: cam!.value.previewSize!.shortestSide, height: cam!.value.previewSize!.longestSide, child: CameraPreview(cam!)))
                      else
                        Center(child: Padding(padding: const EdgeInsets.all(30), child: Text(failed ? 'Kamera açılamadı. İzni kontrol et ya da galeriden seç.' : 'Kamera açılıyor',
                            textAlign: TextAlign.center, style: ts(16, w: 600, color: Colors.white)))),
                      if (shot == null && old != null) IgnorePointer(child: Opacity(opacity: ghost, child: Transform.flip(flipX: front, child: KeyPhoto(old)))),
                      if (left > 0) Center(child: Text('$left', style: ts(130, w: 800, h: 1, color: Colors.white))),
                    ]),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(20, 12, 20, pad.bottom + 14),
            child: shot != null
                // Yükseklik çekim öncesiyle aynı kalır, kare yerinden oynamaz.
                ? SizedBox(height: old == null ? 78 : 126, child: Row(children: [
                    Expanded(child: light('Yeniden', false, () {
                      setState(() => shot = null);
                      if (cam == null) _open();
                    })),
                    const SizedBox(width: 10),
                    Expanded(child: light('Kaydet', true, _save)),
                  ]))
                : Column(children: [
                    if (old != null)
                      SizedBox(height: 48, child: Row(children: [
                        Text('Silüet', style: ts(15, w: 650, color: Colors.white)),
                        Expanded(child: Slider(value: ghost, max: .7, activeColor: periSoft, inactiveColor: const Color(0x44FFFFFF), onChanged: (v) => setState(() => ghost = v))),
                      ])),
                    Row(children: [
                      Expanded(child: Align(alignment: Alignment.centerLeft, child: light(delay == 0 ? 'Hemen' : '$delay sn', false, () => setState(() => delay = switch (delay) { 0 => 3, 3 => 10, _ => 0 })))),
                      Press(
                        label: left > 0 ? 'Geri sayımı durdur' : 'Çek',
                        onTap: cam == null || busy ? null : _press,
                        child: Container(width: 78, height: 78, padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 4)),
                            child: DecoratedBox(decoration: BoxDecoration(color: left > 0 ? peri : Colors.white, shape: BoxShape.circle))),
                      ),
                      Expanded(child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                        IconBtn(CupertinoIcons.photo, 'Galeriden seç', size: 44, bg: const Color(0x33FFFFFF), fg: Colors.white, onTap: _gallery),
                        const SizedBox(width: 8),
                        IconBtn(CupertinoIcons.switch_camera, 'Kamerayı çevir', size: 44, bg: const Color(0x33FFFFFF), fg: Colors.white, onTap: () {
                          front = !front;
                          _open();
                        }),
                      ])),
                    ]),
                  ]),
          ),
        ]),
      ),
    );
  }
}
