import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:habire/core/gemini.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response ok(String text) => http.Response.bytes(utf8.encode(jsonEncode({
      'steps': [
        {'type': 'thought'},
        {'type': 'model_output', 'content': [{'type': 'text', 'text': text}]},
      ],
      'usage': {'total_input_tokens': 100, 'total_output_tokens': 20, 'total_thought_tokens': 5},
    })), 200);

void main() {
  late http.Request sent;
  var used = (0, 0);
  Gemini make(http.Response r, {bool allow = true}) => Gemini(
      client: MockClient((q) async {
        sent = q;
        return r;
      }),
      onUsage: (i, o) => used = (i, o),
      takeCall: () => allow);

  test('tahmin okunur, kullanım sayılır, anahtar sadece başlıkta', () async {
    final it = (await make(ok('{"items":[{"name":"Mantar sote","grams":200,"kcal":70,"protein":3,"fat":4,"carb":5,"treat":false}]}'))
        .estimate('test-key', 'mantar sote')).single;
    expect(it.kcal, 140);
    expect(it.food.estimated, true);
    expect(used, (100, 25));
    expect(sent.headers['x-goog-api-key'], 'test-key');
    expect('${sent.url}${sent.body}'.contains('test-key'), false);
    final b = jsonDecode(sent.body);
    expect(sent.headers.containsKey('Api-Revision'), false); // tarayıcıda 403 sebebi
    expect(b['store'], false);
    expect(b['model'], 'gemini-3.5-flash-lite');
  });
  test('kayda soru: özet ve önceki konuşma gider, saklanmaz', () async {
    expect(await make(ok('Kaydında yok.')).ask('k', '2026-12-31 89.4', [('Eski?', 'Eski cevap')], 'Kaç kiloyum?'), 'Kaydında yok.');
    final b = sent.body;
    expect(jsonDecode(b)['store'], false);
    for (final x in ['2026-12-31 89.4', 'Eski cevap', 'Kaç kiloyum?', 'uydurma']) {
      expect(b, contains(x));
    }
  });
  test('fotoğraf base64 olarak gider', () async {
    await make(ok('{"items":[{"name":"Pilav","grams":180,"kcal":165,"protein":3,"fat":4,"carb":28,"treat":false}]}')).fromPhoto('k', [1, 2, 3]);
    expect(jsonDecode(sent.body)['input'][1], {'type': 'image', 'data': 'AQID', 'mime_type': 'image/jpeg'});
  });
  test('saçma değer, boş liste ve bozuk cevap reddedilir', () async {
    for (final s in ['{"items":[{"name":"x","grams":200,"kcal":7000,"protein":3,"fat":1,"carb":1,"treat":false}]}', '{"items":[]}', 'merhaba']) {
      expect(make(ok(s)).estimate('k', 'x'), throwsA(isA<GeminiError>()));
    }
  });
  test('sınır dolunca istek atılmaz, 429 anlaşılır döner', () {
    expect(make(ok('x'), allow: false).comment('k', 'x'),
        throwsA(isA<GeminiError>().having((e) => e.message, 'm', contains('hakkın doldu'))));
    expect(make(http.Response('{}', 429)).comment('k', 'x'),
        throwsA(isA<GeminiError>().having((e) => e.message, 'm', contains('kotası'))));
  });
  test('anahtar temizlenir, geçersiz anahtar anlaşılır söylenir', () {
    expect(Gemini.clean(' AQ.ab\u200Bc\n'), 'AQ.abc');
    expect(make(http.Response('{"reason":"API_KEY_INVALID"}', 400)).test('k'),
        throwsA(isA<GeminiError>().having((e) => e.message, 'm', contains('geçerli değil'))));
  });
  test('aylık maliyet: günde 20 istek 1 doların altında', () {
    expect(Gemini.cost(600 * 700, 600 * 150) < 1, true);
  });
}
