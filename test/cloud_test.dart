import 'dart:convert';
import 'dart:typed_data';
import 'package:habire/core/photo_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habire/core/cloud.dart';
import 'package:habire/core/food.dart';
import 'package:habire/core/store.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core_test.dart' show small;

class MemPhotos extends PhotoFiles {
  final m = <String, Uint8List>{};
  @override
  Future<Uint8List?> read(String k) async => m[k];
  @override
  Future<void> save(String k, Uint8List b) async => m[k] = b;
  @override
  Future<void> delete(String k) async => m.remove(k);
}

class MemVault implements Vault {
  String? v;
  @override
  Future<String?> read() async => v;
  @override
  Future<void> write(String? x) async => v = x;
}

/// PostgREST ve Auth'un kullandığımız kadarı.
class FakeSupabase {
  Map<String, dynamic>? row;
  bool down = false, confirm = false, expired = false, noTable = false;
  final files = <String, List<int>>{};
  final types = <String?>[];
  bool noStorage = false;
  Map<String, dynamic>? oldDay;
  int writes = 0, reject401 = 0;
  bool loseReply = false;
  void Function()? beforePatch;
  late final client = MockClient((q) async {
    if (down) throw http.ClientException('yok');
    http.Response j(Object o, [int s = 200]) => http.Response.bytes(utf8.encode(jsonEncode(o)), s);
    final p = q.url.path;
    if (q.headers['apikey'] != 'anahtar') return j({}, 401);
    if (p.startsWith('/auth/v1/')) {
      final session = {'access_token': 'a', 'refresh_token': 'r', 'expires_in': 3600, 'user': {'id': 'u1'}};
      if (p.endsWith('signup')) return j(confirm ? {'id': 'u1'} : session);
      if (q.url.queryParameters['grant_type'] == 'refresh_token') {
        return expired ? j({'error_code': 'refresh_token_not_found'}, 400) : j(session);
      }
      return jsonDecode(q.body)['password'] == 'dogrusifre' ? j(session) : j({'error_code': 'invalid_credentials'}, 400);
    }
    if (p.startsWith('/storage/v1/object/')) {
      if (q.headers['Authorization'] != 'Bearer a') return j({}, 401);
      if (noStorage) return j({}, 500);
      final k = p.replaceFirst('/storage/v1/object/', '').replaceFirst('authenticated/', '');
      if (q.method == 'POST') {
        files[k] = q.bodyBytes;
        types.add(q.headers['Content-Type']);
        return j({});
      }
      if (q.method == 'DELETE') return files.remove(k) == null ? j({}, 404) : j({});
      return files[k] == null ? j({}, 400) : http.Response.bytes(files[k]!, 200);
    }
    if (p.endsWith('backup_safe')) return j([]);
    if (p.endsWith('backup_days')) {
      if (oldDay == null) return j([]);
      return q.url.query.contains('select=data') ? j([{'data': oldDay}]) : j([{'day': '2026-12-30', 'meals': (oldDay!['entries'] as List).length}]);
    }
    if (noTable) return j({'code': 'PGRST205'}, 404);
    expect(q.headers['Authorization'], 'Bearer a');
    if (reject401 > 0) {
      reject401--;
      return j({}, 401);
    }
    if (q.method == 'GET') {
      if (row == null) return j([]);
      return q.url.query.contains('writeId') ? j([{'rev': row!['rev'], 'id': row!['data']['writeId']}]) : j([row!]);
    }
    final b = jsonDecode(q.body);
    if (q.method == 'POST') {
      if (row != null) return j({'code': '23505'}, 409);
    } else {
      beforePatch?.call();
      if ('eq.${row?['rev']}' != q.url.queryParameters['rev']) return j([]);
    }
    writes++;
    row = {'data': b['data'], 'rev': b['rev'], 'updated_at': '2026-12-31T10:00:00Z'};
    if (loseReply) throw http.ClientException('cevap kayboldu');
    return j([{'rev': b['rev']}]);
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime(2026, 12, 31, 13);
  Store make([int n = 0]) {
    final s = Store(clock: () => now, foods: small())
      ..started = true
      ..photoFiles = MemPhotos();
    for (var i = 0; i < n; i++) {
      s.add([Portion(small().first, 1, 'adet')], meal: Meal.ogle, day: now);
    }
    return s;
  }
  Cloud link(Store s, FakeSupabase f, [MemVault? v]) => Cloud(s, client: f.client, vault: v ?? MemVault(), delay: const Duration(days: 1))
    ..url = 'https://x.supabase.co'
    ..key = 'anahtar';

  test('ilk girişte telefondaki kayıt buluta gider, sonraki değişiklik sürümü artırır', () async {
    final f = FakeSupabase(), s = make(2), k = link(s, f);
    await k.signIn('a@b.c', 'dogrusifre');
    expect((k.state, k.rev, f.row!['data']['entries'].length), (CloudState.ready, 1, 2));
    s.add([Portion(small().first, 1, 'adet')], meal: Meal.ara, day: now);
    k.store.change(() {});
    await k.sync();
    expect((k.rev, f.row!['data']['entries'].length, k.dirty), (2, 3, false));
    await k.sync();
    expect(f.writes, 2); // değişiklik yoksa yazmaz
    k.dispose();
  });

  test('yeni telefonda giriş yapınca kayıt geri gelir', () async {
    final f = FakeSupabase();
    final a = link(make(3), f);
    await a.signIn('a@b.c', 'dogrusifre');
    final s = make(), b = link(s, f);
    await b.signIn('a@b.c', 'dogrusifre');
    expect((s.entries.length, b.state, b.dirty), (3, CloudState.ready, false));
    a.dispose();
    b.dispose();
  });

  test('iki tarafta da kayıt varsa sorar, hiçbirini kendiliğinden ezmez', () async {
    for (final useCloud in [true, false]) {
      final f = FakeSupabase();
      final a = link(make(3), f);
      await a.signIn('a@b.c', 'dogrusifre');
      final s = make(1), b = link(s, f);
      await b.signIn('a@b.c', 'dogrusifre');
      expect((b.state, s.entries.length, f.row!['data']['entries'].length), (CloudState.conflict, 1, 3));
      await b.sync();
      expect(f.writes, 1); // karar verilmeden yazılmaz
      await b.resolve(useCloud: useCloud);
      expect(b.state, CloudState.ready);
      expect(s.entries.length, useCloud ? 3 : 1);
      expect(f.row!['data']['entries'].length, useCloud ? 3 : 1);
      a.dispose();
      b.dispose();
    }
  });

  test('okuma ile yazma arasında başkası yazarsa ezmez', () async {
    final f = FakeSupabase(), k = link(make(1), f);
    await k.signIn('a@b.c', 'dogrusifre');
    f.beforePatch = () => f.row = {...f.row!, 'rev': 9};
    k.store.change(() {});
    await k.sync();
    expect((k.state, k.dirty, k.other!.rev), (CloudState.conflict, true, 9));
    k.dispose();
  });

  test('internet yokken kayıt durur, gelince gider; oturum yeniden açılışta sürer', () async {
    final f = FakeSupabase(), v = MemVault(), k = link(make(1), f, v);
    await k.signIn('a@b.c', 'dogrusifre');
    f.down = true;
    k.store.change(() {});
    await k.sync();
    expect((k.state, k.dirty, k.signedIn), (CloudState.offline, true, true));
    f.down = false;
    await k.sync();
    expect((k.state, k.rev), (CloudState.ready, 2));
    final again = Cloud(make(1)..cloudUser = 'u1'..cloudRev = 2..cloudDirty = false, client: f.client, vault: v, delay: const Duration(days: 1));
    await again.load();
    await again.sync();
    expect((again.signedIn, again.email, again.rev), (true, 'a@b.c', 2));
    k.dispose();
    again.dispose();
  });

  test('hatalar anlaşılır', () async {
    final f = FakeSupabase(), k = link(make(1), f);
    await expectLater(k.signIn('a@b.c', 'yanlis'), throwsA(isA<CloudError>().having((e) => e.message, 'm', contains('şifre yanlış'))));
    f.confirm = true;
    expect(await k.signUp('a@b.c', 'dogrusifre'), false);
    f.noTable = true;
    await k.signIn('a@b.c', 'dogrusifre');
    expect((k.state, k.dirty), (CloudState.offline, true));
    expect(k.error, contains('SQL'));
    k.dispose();
  });

  test('oturum düşerse kayıt ve hesap bilgisi kalır, ana ekrana haber verilir', () async {
    final f = FakeSupabase()..expired = true;
    final v = MemVault()..v = jsonEncode({'url': 'https://x.supabase.co', 'key': 'anahtar', 'email': 'a', 'uid': 'u1', 'refresh': 'r', 'at': null});
    final s = make(2), k = Cloud(s, client: f.client, vault: v, delay: const Duration(days: 1));
    await k.load();
    await k.sync();
    expect((k.state, k.signedIn, k.configured, k.email, k.dirty, s.entries.length), (CloudState.expired, false, true, 'a', true, 2));
    expect(k.attention, isNotNull);
    final again = Cloud(make(2), client: f.client, vault: v, delay: const Duration(days: 1));
    await again.load();
    expect((again.state, again.configured), (CloudState.expired, true));
    k.dispose();
    again.dispose();
  });

  test('uygulama silinip kurulursa oturum açık kalsa bile bulut ezilmez, geri gelir', () async {
    final f = FakeSupabase(), v = MemVault(), a = link(make(5), f, v);
    await a.signIn('a@b.c', 'dogrusifre');
    final s = Store(clock: () => now, foods: small()); // tercihler silindi, anahtar zinciri duruyor
    final b = Cloud(s, client: f.client, vault: v, delay: const Duration(days: 1));
    await b.load();
    await b.sync();
    expect((s.entries.length, f.row!['data']['entries'].length, b.state), (5, 5, CloudState.ready));
    a.dispose();
    b.dispose();
  });

  test('yazma cevabı kaybolursa kendi kaydıyla çakışmaz', () async {
    final f = FakeSupabase(), s = make(1), k = link(s, f);
    await k.signIn('a@b.c', 'dogrusifre');
    f.loseReply = true;
    s.add([Portion(small().first, 1, 'adet')], meal: Meal.ara, day: now);
    await k.sync();
    expect((k.state, k.dirty, k.rev, f.row!['rev']), (CloudState.offline, true, 1, 2));
    f.loseReply = false;
    s.add([Portion(small().first, 1, 'adet')], meal: Meal.ara, day: now);
    await k.sync();
    expect((k.state, k.dirty, k.rev, f.row!['data']['entries'].length), (CloudState.ready, false, 3, 3));
    k.dispose();
  });

  test('çıkıp aynı hesaba dönünce sormaz', () async {
    final f = FakeSupabase(), k = link(make(2), f);
    await k.signIn('a@b.c', 'dogrusifre');
    await k.signOut();
    await k.signIn('a@b.c', 'dogrusifre');
    expect(k.state, CloudState.ready);
    k.dispose();
  });

  test('gönderirken yapılan düzenleme bir sonraki turda gider', () async {
    final f = FakeSupabase(), s = make(1), k = link(s, f);
    await k.signIn('a@b.c', 'dogrusifre');
    s.change(() {});
    f.beforePatch = () {
      f.beforePatch = null;
      s.add([Portion(small().first, 1, 'adet')], meal: Meal.ara, day: now);
    };
    await k.sync();
    expect((k.dirty, f.row!['data']['entries'].length), (true, 1));
    await k.sync();
    expect((k.dirty, f.row!['data']['entries'].length), (false, 2));
    k.dispose();
  });

  test('tek tartı bile kayıttır; sessizce atılmaz', () async {
    final f = FakeSupabase(), a = link(make(3), f);
    await a.signIn('a@b.c', 'dogrusifre');
    final s = make()..setWeight(81), b = link(s, f);
    await b.signIn('a@b.c', 'dogrusifre');
    expect((b.state, s.weights.length), (CloudState.conflict, 1));
    a.dispose();
    b.dispose();
  });

  test('reddedilen anahtar bir kez yenilenir', () async {
    final f = FakeSupabase(), k = link(make(1), f);
    await k.signIn('a@b.c', 'dogrusifre');
    f.reject401 = 1;
    k.store.change(() {});
    await k.sync();
    expect((k.state, k.rev), (CloudState.ready, 2));
    k.dispose();
  });

  final jpg = Uint8List.fromList([0xFF, 0xD8, 1, 2, 3]);

  test('fotoğraf buluta gider, yeni telefona geri iner; cihaz bilgisi gitmez', () async {
    final f = FakeSupabase(), s = make(1), k = link(s, f);
    await s.setPhoto(now, Meal.ogle, jpg);
    await k.signIn('a@b.c', 'dogrusifre');
    expect(f.files['ogun/u1/2026-12-31_ogle.jpg'], jpg);
    expect((f.types.single, k.photosWaiting), ('image/jpeg', 0));
    expect(f.row!['data'].containsKey('cloud'), false);
    final s2 = make(), b = link(s2, f);
    await b.signIn('a@b.c', 'dogrusifre');
    expect(s2.photos, {'2026-12-31_ogle'});
    expect(await s2.photoFiles.read('2026-12-31_ogle'), jpg);
    k.dispose();
    b.dispose();
  });

  test('fotoğraf gönderilemezse sırada bekler, kayıt yine gider', () async {
    final f = FakeSupabase()..noStorage = true, s = make(1), k = link(s, f);
    await s.setPhoto(now, Meal.ogle, jpg);
    await k.signIn('a@b.c', 'dogrusifre');
    expect((k.dirty, k.photosWaiting, f.row!['data']['entries'].length), (false, 1, 1));
    f.noStorage = false;
    await k.sync();
    expect((k.photosWaiting, f.files.length), (0, 1));
    k.dispose();
  });

  test('silinen fotoğraf buluttan da silinir, değiştirilenin yenisi kalır', () async {
    final f = FakeSupabase(), s = make(1), k = link(s, f);
    await s.setPhoto(now, Meal.ogle, jpg);
    await s.setPhoto(now, Meal.aksam, jpg);
    await k.signIn('a@b.c', 'dogrusifre');
    await s.setPhoto(now, Meal.aksam, Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 9]));
    await s.removePhoto(now, Meal.ogle);
    await k.sync();
    expect(f.files.keys, ['ogun/u1/2026-12-31_aksam.jpg']);
    expect((f.files.values.single.last, f.types.last), (9, 'image/png'));
    k.dispose();
  });

  test('fotoğraf listesi olmayan eski kayıt alınınca telefondaki fotoğraflar kalır', () async {
    final s = make(1);
    await s.setPhoto(now, Meal.ogle, jpg);
    expect(s.import(jsonEncode(s.snapshot()..remove('photos')), exact: true), true);
    expect(s.photos.length, 1);
  });

  test('eski güne dönülür; şimdiki hal ve fotoğraflar kaybolmaz', () async {
    SharedPreferences.setMockInitialValues({});
    final f = FakeSupabase(), s = make();
    await s.load();
    s.add([Portion(small().first, 1, 'adet')], meal: Meal.ogle, day: now);
    await s.setPhoto(now, Meal.ogle, jpg);
    final k = link(s, f);
    await k.signIn('a@b.c', 'dogrusifre');
    f.oldDay = make(4).snapshot();
    final l = await k.copies();
    expect((l.single.meals, l.single.safe), (4, false));
    await k.restore(l.single);
    expect((s.entries.length, f.row!['data']['entries'].length, s.photos.length, k.state), (4, 4, 1, CloudState.ready));
    expect(jsonDecode(s.previous!)['entries'].length, 1);
    k.dispose();
  });

  test('bulut kapalıyken kayıt varsa ana ekranda hatırlatılır, girişten sonra susar', () async {
    final k = link(make(1), FakeSupabase());
    expect(k.attention!.title, contains('sadece bu telefonda'));
    await k.signIn('a@b.c', 'dogrusifre');
    expect(k.attention, null);
    k.dispose();
  });

  test('adres denetimi', () {
    expect(Cloud.cleanUrl(' https://abc.supabase.co/ '), 'https://abc.supabase.co');
    expect(Cloud.cleanUrl('http://abc.supabase.co'), null);
    expect(Cloud.cleanUrl('https://abc.supabase.co.kotu.com'), null);
  });
}
