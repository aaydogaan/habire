import 'dart:typed_data';
import 'photo_store_web.dart' if (dart.library.io) 'photo_store_io.dart' as impl;

/// Öğün fotoğraflarının telefondaki dosyaları; testte bellekte tutulur.
class PhotoFiles {
  const PhotoFiles();
  Future<Uint8List?> read(String key) => impl.readPhoto(key);
  Future<void> save(String key, Uint8List bytes) => impl.savePhoto(key, bytes);
  Future<void> delete(String key) => impl.deletePhoto(key);
}
