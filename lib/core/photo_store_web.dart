import 'dart:typed_data';

/// Tarayıcı önizlemesinde fotoğraflar sadece oturum boyunca durur.
final _mem = <String, Uint8List>{};
Future<void> savePhoto(String key, Uint8List bytes) async => _mem[key] = bytes;
Future<Uint8List?> readPhoto(String key) async => _mem[key];
Future<void> deletePhoto(String key) async => _mem.remove(key);
