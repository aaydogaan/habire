// ignore_for_file: depend_on_referenced_packages
import 'package:flutter_test/flutter_test.dart';
import 'package:habire/ui/voice.dart';
import 'package:speech_to_text_platform_interface/speech_to_text_platform_interface.dart';

class _Fake extends SpeechToTextPlatform {
  @override
  Future<bool> hasPermission() async => true;
  @override
  Future<bool> initialize({debugLogging = false, List<SpeechConfigOption>? options}) async => true;
  @override
  Future<bool> listen({String? localeId, partialResults = true, onDevice = false, int listenMode = 0, sampleRate = 0, SpeechListenOptions? options}) async => true;
  @override
  Future<void> stop() async {}
  @override
  Future<void> cancel() async {}
}

void main() {
  test('ikinci ekranda da dinleme biter ve hata görünür', () async {
    final f = SpeechToTextPlatform.instance = _Fake();
    final a = Voice();
    await a.toggle((_) {});
    expect(a.listening, true);
    a.dispose();
    final b = Voice();
    await b.toggle((_) {});
    expect(b.listening, true);
    f.onStatus!('notListening');
    f.onStatus!('done');
    expect(b.listening, false);
    await b.toggle((_) {});
    f.onError!('{"errorMsg":"error_no_match","permanent":true}');
    expect((b.listening, b.error), (false, 'Duyamadım. Mikrofona dokunup yeniden söyle.'));
  });
}
