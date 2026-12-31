import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'cloud_config.dart';
import 'store.dart';

class CloudError implements Exception {
  final String message;
  final bool signedOut;
  const CloudError(this.message, {this.signedOut = false});
  @override
  String toString() => message;
}

/// Oturum bilgisinin saklandığı yer; testte bellekte tutulur.
abstract class Vault {
  Future<String?> read();
  Future<void> write(String? value);
}

class SecureVault implements Vault {
  static const _s = FlutterSecureStorage();
  @override
  Future<String?> read() => _s.read(key: 'bulut');
  @override
  Future<void> write(String? v) => v == null ? _s.delete(key: 'bulut') : _s.write(key: 'bulut', value: v);
}

enum CloudState { off, ready, busy, offline, conflict, expired }

typedef Remote = ({Map<String, dynamic> data, int rev, DateTime at});
typedef OldCopy = ({DateTime at, int meals, bool safe, String query});
typedef _Head = ({int rev, String id});

class _Stale implements Exception {}

/// Kaydın tamamını kullanıcının kendi Supabase projesinde tek satırda saklar.
/// Her yazma, bilinen sürüm numarasına bağlıdır: başka cihazın kaydı sessizce ezilmez.
class Cloud extends ChangeNotifier {
  final Store store;
  final http.Client client;
  final Vault vault;
  final Duration delay;
  Cloud(this.store, {http.Client? client, Vault? vault, this.delay = const Duration(seconds: 12)})
      : client = client ?? http.Client(), vault = vault ?? SecureVault();

  String url = cloudUrl, key = cloudKey, email = '';
  String _uid = '', _refresh = '', _access = '';
  DateTime _expires = DateTime(2000);
  int get rev => store.cloudRev; // bu cihazın bildiği son sürüm
  bool get dirty => store.cloudDirty;
  int _gen = 0; // oturum değişince eski isteklerin cevabı yok sayılır
  DateTime? syncedAt;
  CloudState state = CloudState.off;
  String? error;
  Remote? other; // çakışmada buluttaki kayıt
  Timer? _timer;
  Future<void>? _running;

  bool get configured => url.isNotEmpty && key.isNotEmpty;
  bool get signedIn => _refresh.isNotEmpty;

  /// Ana ekranda söylenecek kadar önemli durum; yoksa null.
  ({String title, String body})? get attention => switch (state) {
        CloudState.conflict => (title: 'Bulutta farklı bir kayıt var', body: 'Hangisi kalsın? Dokunup seç.'),
        CloudState.expired => (title: 'Bulut oturumun kapandı', body: 'Kaydın telefonda duruyor. Dokunup yeniden gir.'),
        CloudState.off when configured && store.entries.isNotEmpty =>
          (title: 'Kaydın sadece bu telefonda', body: 'Dokun, bulut kaydını bir dakikada aç.'),
        _ => dirty && signedIn && syncedAt != null && store.now().difference(syncedAt!).inHours >= 24
            ? (title: 'Bulut kaydı gecikti', body: 'Bir gündür gönderilemedi. Dokunup bak.') : null,
      };

  Future<void> load() async {
    store.onSaved = _changed;
    try {
      final raw = await vault.read();
      if (raw != null) {
        final j = jsonDecode(raw);
        url = j['url'];
        key = j['key'];
        email = j['email'];
        _uid = j['uid'];
        _refresh = j['refresh'];
        syncedAt = DateTime.tryParse(j['at'] ?? '');
        state = signedIn ? CloudState.ready : (_uid.isEmpty ? CloudState.off : CloudState.expired);
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Bulut oturumu okunamadı: $e');
    }
    if (signedIn) sync();
  }

  Future<void> _persist() => vault.write(!configured ? null : jsonEncode({'url': url, 'key': key, 'email': email, 'uid': _uid,
        'refresh': _refresh, 'at': syncedAt?.toIso8601String()}));

  static String? cleanUrl(String s) {
    final u = Uri.tryParse(s.trim().replaceFirst(RegExp(r'/+$'), ''));
    if (u == null || u.scheme != 'https' || !u.host.endsWith('.supabase.co')) return null;
    return 'https://${u.host}';
  }

  // --- Oturum
  Future<Map<String, dynamic>> _auth(String path, Map<String, dynamic> body) async {
    final r = await _send(() => client.post(Uri.parse('$url/auth/v1/$path'),
        headers: {'apikey': key, 'Content-Type': 'application/json'}, body: jsonEncode(body)));
    final j = _json(r);
    if (r.statusCode >= 400) {
      final code = '${j['error_code'] ?? j['code'] ?? ''}';
      throw CloudError(switch (code) {
        'invalid_credentials' => 'E-posta ya da şifre yanlış.',
        'email_not_confirmed' => 'E-postana gelen onay bağlantısına dokun, sonra giriş yap.',
        'user_already_exists' || 'email_exists' => 'Bu e-postayla hesap var. Giriş yap.',
        'weak_password' => 'Şifre çok zayıf. Daha uzun bir şifre seç.',
        'over_email_send_rate_limit' => 'Çok fazla e-posta istendi. Bir saat sonra dene.',
        'signup_disabled' => 'Projede kayıt kapalı. Giriş yap ya da Supabase\'de kaydı aç.',
        'refresh_token_not_found' || 'validation_failed' when path.contains('refresh_token') => 'Oturumun kapanmış. Yeniden giriş yap.',
        'refresh_token_already_used' || 'session_not_found' || 'session_expired' => 'Oturumun kapanmış. Yeniden giriş yap.',
        _ => r.statusCode == 401 ? 'Proje anahtarı kabul edilmedi. Yeniden kopyala.' : 'Supabase kabul etmedi (${r.statusCode}). ${j['msg'] ?? j['message'] ?? ''}'.trim(),
      }, signedOut: path.contains('refresh_token') && r.statusCode < 500 && r.statusCode != 429);
    }
    return j;
  }

  void _session(Map<String, dynamic> j) {
    _access = j['access_token'];
    _refresh = j['refresh_token'];
    _expires = DateTime.now().add(Duration(seconds: ((j['expires_in'] ?? 3600) as num).toInt() - 60));
    _uid = j['user']?['id'] ?? _uid;
  }

  /// true: oturum açıldı. false: hesap açıldı ama e-posta onayı bekleniyor.
  Future<bool> signUp(String mail, String password) async {
    final j = await _auth('signup', {'email': mail.trim(), 'password': password});
    if (j['access_token'] == null) return false;
    await _enter(j, mail);
    return true;
  }

  Future<void> signIn(String mail, String password) async =>
      _enter(await _auth('token?grant_type=password', {'email': mail.trim(), 'password': password}), mail);

  Future<void> _enter(Map<String, dynamic> j, String mail) async {
    _gen++;
    _running = null;
    _session(j);
    email = mail.trim();
    // Aynı hesaba dönülüyorsa bilinen sürüm geçerli; başka hesapta sıfırdan karşılaştırılır.
    if (store.cloudUser != _uid) {
      store.change(() {
        store.cloudUser = _uid;
        store.cloudRev = 0;
        store.writeId = '';
        store.photosUp = {...store.photos}; // yeni hesaba hepsi gitsin
        store.photosGone = {};
      });
    }
    other = null;
    error = null;
    syncedAt = null;
    state = CloudState.ready;
    await _persist();
    notifyListeners();
    await sync();
  }

  Future<void> signOut() async {
    _timer?.cancel();
    final token = _access;
    _gen++;
    _running = null;
    _refresh = _access = _uid = email = '';
    other = null;
    error = null;
    state = CloudState.off;
    await _persist();
    notifyListeners();
    if (token.isNotEmpty) {
      try {
        await client.post(Uri.parse('$url/auth/v1/logout?scope=local'), headers: {'apikey': key, 'Authorization': 'Bearer $token'});
      } catch (_) {
        // Cihazdaki oturum zaten silindi.
      }
    }
  }

  // --- Eşitleme
  void _changed() {
    if (!signedIn || (!dirty && photosWaiting == 0) || state == CloudState.conflict) return;
    _timer?.cancel();
    _timer = Timer(delay, sync);
  }

  /// Aynı anda tek eşitleme çalışır; arada gelen değişiklik bitince yeniden denenir.
  Future<void> sync() {
    if (_running != null) return _running!;
    late final Future<void> f;
    f = _sync(_gen).whenComplete(() {
      if (identical(_running, f)) _running = null;
    });
    return _running = f;
  }

  Future<void> _sync(int g) async {
    if (!signedIn || state == CloudState.conflict) return;
    _timer?.cancel();
    state = CloudState.busy;
    notifyListeners();
    try {
      final h = await _head(g);
      if (h == null) {
        await _push(g, insert: true);
      } else if (store.isEmpty) {
        await _take(await _full(g), exact: true); // yeni ya da sıfırlanmış telefon
      } else if (h.id.isNotEmpty && h.id == store.writeId) {
        // Bulutta duran, bu telefonun kendi yazdığı: cevabı yolda kaybolmuş olabilir.
        if (rev != h.rev) store.change(() => store.cloudRev = h.rev, mark: false);
        if (dirty) await _push(g);
      } else if (h.rev == rev) {
        if (dirty) await _push(g);
      } else {
        final r = await _full(g);
        if (!dirty) {
          await _take(r, exact: true);
        } else if (_same(r.data, store.snapshot())) {
          final extra = store.photos.difference(_photoList(r.data));
          _settle(r.rev);
          store.change(() => store.photos.addAll(_photoList(r.data)), mark: extra.isNotEmpty);
          if (extra.isNotEmpty) await _push(g);
        } else {
          other = r;
        }
      }
      if (g != _gen) return;
      syncedAt = store.now();
      error = null;
      state = other == null ? CloudState.ready : CloudState.conflict;
      await _persist();
      if (other == null) await _syncPhotos(g);
    } on _Stale {
      return;
    } on CloudError catch (e) {
      if (g != _gen) return;
      error = e.message;
      state = CloudState.offline;
      if (e.signedOut) {
        // Hesap ve proje bilgisi kalır, sadece oturum biter; değişiklikler işaretli bekler.
        _refresh = _access = '';
        state = CloudState.expired;
        await _persist();
      }
    } catch (e) {
      if (g != _gen) return;
      debugPrint('Bulut: $e');
      error = 'Bulut kaydı işlenemedi. Telefondaki kaydın duruyor.';
      state = CloudState.offline;
    }
    notifyListeners();
    if (signedIn && state != CloudState.conflict && (dirty || photosWaiting > 0)) {
      _timer?.cancel();
      _timer = Timer(state == CloudState.offline || !dirty ? const Duration(minutes: 2) : delay, sync);
    }
  }

  void _settle(int r) {
    store.change(() {
      store.cloudRev = r;
      store.cloudDirty = false;
    }, mark: false);
    store.flush();
  }

  /// Kullanıcının gördüğü içerik aynı mı; sayaç ve kimlik farkı çakışma sayılmaz.
  static bool _same(Map a, Map b) {
    String part(Map m) => jsonEncode([for (final k in const ['profile', 'entries', 'weights', 'learned', 'skips', 'weighDays', 'treatLimit', 'habits', 'habitLog', 'water', 'weighNotes', 'dayNotes', 'moods', 'measures']) _sorted(m[k])]);
    return part(a) == part(b);
  }

  static Object? _sorted(Object? v) => switch (v) {
        final Map m => {for (final k in m.keys.map((e) => '$e').toList()..sort()) k: _sorted(m[k])},
        final List l => [for (final e in l) _sorted(e)],
        final num n => n.toDouble(), // Postgres 83.0'ı 83 diye geri verebilir
        _ => v,
      };

  static Set<String> _photoList(Map d) => {for (final k in (d['photos'] ?? const []) as List) '$k'};

  Future<void> _take(Remote r, {bool exact = false}) async {
    if (!store.import(jsonEncode(r.data), exact: exact)) throw const CloudError('Buluttaki kayıt okunamadı. Telefondaki kayda dokunmadım.');
    _settle(r.rev);
  }

  /// Çakışmada kullanıcının seçimi. Seçilmeyen kayıt telefonda "önceki kayıt" olarak durur.
  Future<void> resolve({required bool useCloud}) async {
    final r = other;
    if (r == null) return;
    try {
      if (useCloud) {
        await _take(r);
      } else {
        store.keepPrevious(jsonEncode(r.data));
        store.change(() => store.cloudRev = r.rev); // buluttaki sürümün üstüne bilerek yaz
      }
    } on CloudError catch (e) {
      error = e.message;
      notifyListeners();
      return;
    }
    other = null;
    state = CloudState.ready;
    await _persist();
    notifyListeners();
    await sync();
  }

  Future<void> _ensureAccess(int g) async {
    if (_access.isNotEmpty && DateTime.now().isBefore(_expires)) return;
    final j = await _auth('token?grant_type=refresh_token', {'refresh_token': _refresh});
    if (g != _gen) throw _Stale();
    _session(j);
    await _persist(); // yenileme anahtarı tek kullanımlık, hemen sakla
  }

  /// Yetkili istek. Süresi dolmuş görünmeyen ama reddedilen anahtar bir kez yenilenir.
  Future<List> _rest(int g, Future<http.Response> Function(Map<String, String> h) f, {Set<int> pass = const {}}) async {
    for (var attempt = 0; ; attempt++) {
      await _ensureAccess(g);
      final r = await _send(() => f({'apikey': key, 'Authorization': 'Bearer $_access', 'Content-Type': 'application/json'}));
      if (g != _gen) throw _Stale();
      if (r.statusCode == 401 && attempt == 0) {
        _access = '';
        continue;
      }
      return pass.contains(r.statusCode) ? const [] : _rows(r);
    }
  }

  Uri _table(String q) => Uri.parse('$url/rest/v1/backups?$q');

  Future<_Head?> _head(int g) async {
    final l = await _rest(g, (h) => client.get(_table('select=rev,id:data->>writeId&user_id=eq.$_uid'), headers: h));
    return l.isEmpty ? null : (rev: (l[0]['rev'] as num).toInt(), id: '${l[0]['id'] ?? ''}');
  }

  Future<Remote> _full(int g) async {
    final l = await _rest(g, (h) => client.get(_table('select=data,rev,updated_at&user_id=eq.$_uid'), headers: h));
    if (l.isEmpty) throw const CloudError('Buluttaki kayıt bulunamadı.');
    return (data: Map<String, dynamic>.from(l[0]['data']), rev: (l[0]['rev'] as num).toInt(), at: DateTime.parse(l[0]['updated_at']).toLocal());
  }

  Future<void> _push(int g, {bool insert = false}) async {
    final next = insert ? 1 : rev + 1, sent = store.edits, known = rev;
    // Kimlik gönderilmeden önce saklanır: cevap kaybolursa kendi yazdığımızı tanırız.
    final id = '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${Random().nextInt(1 << 30).toRadixString(36)}';
    store.change(() => store.writeId = id, mark: false);
    store.flush();
    final body = {'data': {...store.snapshot(), 'writeId': id}, 'rev': next};
    final l = await _rest(g, (h) {
      final hs = {...h, 'Prefer': 'return=representation'};
      return insert
          ? client.post(_table('select=rev'), headers: hs, body: jsonEncode({...body, 'user_id': _uid}))
          : client.patch(_table('select=rev&user_id=eq.$_uid&rev=eq.$known'), headers: hs, body: jsonEncode(body));
    }, pass: const {409});
    if (l.isEmpty) {
      other = await _full(g); // okuma ile yazma arasında başka cihaz yazdı
      return;
    }
    // Gönderirken düzenleme yapıldıysa işaret kalır, sonraki turda o da gider.
    store.change(() {
      store.cloudRev = next;
      if (store.edits == sent) store.cloudDirty = false;
    }, mark: false);
    store.flush();
  }

  // --- Fotoğraflar
  int get photosWaiting => store.photosUp.length + store.photosGone.length;
  final _missing = <String>{}; // bu açılışta bulutta da bulunamayanlar

  Uri _photo(String key, {bool read = false}) =>
      Uri.parse('$url/storage/v1/object/${read ? 'authenticated/' : ''}ogun/$_uid/$key.jpg');

  static String _mime(Uint8List b) {
    bool at(int i, List<int> m) => b.length > i + m.length && [for (var k = 0; k < m.length; k++) b[i + k] == m[k]].every((x) => x);
    if (at(0, const [0x89, 0x50, 0x4E, 0x47])) return 'image/png';
    if (at(8, const [0x57, 0x45, 0x42, 0x50])) return 'image/webp';
    if (at(4, const [0x66, 0x74, 0x79, 0x70])) return 'image/heic';
    return 'image/jpeg';
  }

  Future<http.Response> _object(int g, Future<http.Response> Function(Map<String, String> h) f) async {
    for (var attempt = 0; ; attempt++) {
      await _ensureAccess(g);
      final r = await _send(() => f({'apikey': key, 'Authorization': 'Bearer $_access'}), seconds: 60);
      if (g != _gen) throw _Stale();
      // Storage süresi dolmuş oturumu 400 içinde de bildirebiliyor.
      final expired = r.statusCode == 401 || (r.statusCode == 400 && r.body.contains('exp'));
      if (!expired || attempt > 0) return r;
      _access = '';
    }
  }

  /// Bekleyenleri gönderir, silinenleri siler, telefonda olmayanları indirir.
  /// Bir fotoğrafın takılması ötekileri ve asıl kaydı durdurmaz.
  Future<void> _syncPhotos(int g) async {
    for (final k in store.photosUp.toList()) {
      final b = await store.photoFiles.read(k), sent = store.photoEdits[k];
      if (b != null) {
        final r = await _object(g, (h) => client.post(_photo(k), headers: {...h, 'Content-Type': _mime(b), 'x-upsert': 'true'}, body: b));
        if (r.statusCode >= 300) {
          debugPrint('Fotoğraf gönderilemedi: ${r.statusCode}');
          continue;
        }
      }
      // Gönderirken değiştirildiyse yenisi bir sonraki turda gider.
      if (store.photoEdits[k] == sent) store.change(() => store.photosUp.remove(k), mark: false);
    }
    for (final k in store.photosGone.toList()) {
      final r = await _object(g, (h) => client.delete(_photo(k), headers: h));
      if (r.statusCode < 300 || r.statusCode == 400 || r.statusCode == 404) store.change(() => store.photosGone.remove(k), mark: false);
    }
    for (final k in store.photos.toList()) {
      if (_missing.contains(k) || store.photosUp.contains(k) || await store.photoFiles.read(k) != null) continue;
      final r = await _object(g, (h) => client.get(_photo(k, read: true), headers: h));
      if (r.statusCode == 200 && store.photos.contains(k)) {
        await store.photoFiles.save(k, r.bodyBytes);
        store.change(() {}, mark: false); // kart yenilensin
      } else {
        _missing.add(k);
      }
    }
  }

  // --- Eski kopyalar
  /// Günlük kopyalar ve büyük silmelerden önceki haller, yeniden eskiye.
  Future<List<OldCopy>> copies() async {
    final g = _gen;
    final d = await _rest(g, (h) => client.get(Uri.parse('$url/rest/v1/backup_days?select=day,meals&user_id=eq.$_uid&order=day.desc&limit=200'), headers: h));
    final s = await _rest(g, (h) => client.get(Uri.parse('$url/rest/v1/backup_safe?select=id,at,meals&user_id=eq.$_uid&order=at.desc&limit=50'), headers: h));
    return [
      for (final x in s) (at: DateTime.parse(x['at']).toLocal(), meals: (x['meals'] as num).toInt(), safe: true, query: 'backup_safe?select=data&id=eq.${x['id']}'),
      for (final x in d) (at: DateTime.parse(x['day']), meals: (x['meals'] as num).toInt(), safe: false, query: 'backup_days?select=data&day=eq.${x['day']}'),
    ]..sort((a, b) => b.at.compareTo(a.at));
  }

  /// Seçilen kopyaya döner. Şimdiki hal telefonda "önceki kayıt" olarak kalır; fotoğraflar silinmez.
  Future<void> restore(OldCopy c) async {
    final l = await _rest(_gen, (h) => client.get(Uri.parse('$url/rest/v1/${c.query}&user_id=eq.$_uid'), headers: h));
    if (l.isEmpty || !store.import(jsonEncode(l[0]['data']))) throw const CloudError('Bu kopya okunamadı. Kaydına dokunmadım.');
    store.flush();
    await sync();
  }

  Future<http.Response> _send(Future<http.Response> Function() f, {int seconds = 20}) async {
    try {
      return await f().timeout(Duration(seconds: seconds));
    } catch (_) {
      throw const CloudError('Buluta ulaşılamadı. Kaydın telefonda, bağlantı gelince gönderilir.');
    }
  }

  static Map<String, dynamic> _json(http.Response r) {
    try {
      final j = jsonDecode(utf8.decode(r.bodyBytes));
      return j is Map<String, dynamic> ? j : {};
    } catch (_) {
      return {};
    }
  }

  static List _rows(http.Response r) {
    if (r.statusCode >= 400) {
      final j = _json(r);
      throw CloudError(switch ('${j['code']}') {
        'PGRST205' || '42P01' => 'Tablo bulunamadı. Supabase\'de kurulum SQL\'ini çalıştır.',
        '42501' => 'Tablo izni yok. Kurulum SQL\'ini yeniden çalıştır.',
        _ => 'Bulut kabul etmedi (${r.statusCode}).',
      });
    }
    final j = jsonDecode(utf8.decode(r.bodyBytes));
    return j is List ? j : const [];
  }

  @override
  void dispose() {
    _gen++;
    _timer?.cancel();
    super.dispose();
  }
}
