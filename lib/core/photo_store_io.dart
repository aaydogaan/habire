import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';

Future<File> _file(String key) async {
  final d = Directory('${(await getApplicationDocumentsDirectory()).path}/ogun');
  await d.create(recursive: true);
  return File('${d.path}/$key.jpg');
}

Future<void> savePhoto(String key, Uint8List bytes) async => (await _file(key)).writeAsBytes(bytes, flush: true);
Future<Uint8List?> readPhoto(String key) async {
  final f = await _file(key);
  return await f.exists() ? f.readAsBytes() : null;
}
Future<void> deletePhoto(String key) async {
  final f = await _file(key);
  if (await f.exists()) await f.delete();
}
