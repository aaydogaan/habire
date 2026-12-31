import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/store.dart';
import 'theme.dart';

final _cache = <String, Uint8List>{};
void rememberPhoto(DateTime d, Meal m, Uint8List b) => _cache[Store.photoKey(d, m)] = b;
void forgetPhoto(String key) => _cache.remove(key);

/// Kayıttaki bir fotoğraf; henüz buluttan inmediyse boş zemin.
class KeyPhoto extends StatefulWidget {
  final String photoKey;
  const KeyPhoto(this.photoKey, {super.key});
  @override
  State<KeyPhoto> createState() => _KeyPhotoState();
}

class _KeyPhotoState extends State<KeyPhoto> {
  Uint8List? bytes;
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(KeyPhoto o) {
    super.didUpdateWidget(o);
    if (o.photoKey != widget.photoKey || bytes == null || _cache[widget.photoKey] != bytes) _load();
  }

  Future<void> _load() async {
    final k = widget.photoKey;
    bytes = _cache[k];
    if (bytes != null) return;
    final b = await store.photoFiles.read(k);
    if (b != null) _cache[k] = b;
    if (mounted && k == widget.photoKey) setState(() => bytes = b);
  }

  @override
  Widget build(BuildContext context) => bytes == null
      ? ColoredBox(color: c.sunk, child: const SizedBox.expand())
      : Image.memory(bytes!, fit: BoxFit.cover, gaplessPlayback: true, width: double.infinity, height: double.infinity);
}

class MealPhoto extends StatelessWidget {
  final DateTime day;
  final Meal meal;
  const MealPhoto({super.key, required this.day, required this.meal});
  @override
  Widget build(BuildContext context) => KeyPhoto(Store.photoKey(day, meal));
}

/// assets/meals içinde bulunan hazır görseller.
Set<String> mealArt = {};
Future<void> loadMealArt() async {
  final m = await AssetManifest.loadFromAssetBundle(rootBundle);
  mealArt = m.listAssets().where((a) => a.startsWith('assets/meals/') && !a.endsWith('.txt')).toSet();
}
String? artFor(Meal m) => mealArt.where((a) => a.split('/').last.startsWith('${m.name}.')).firstOrNull;
