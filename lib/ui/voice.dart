import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Telefonun kendi konuşma tanıması. Ses kaydedilmez, yalnızca yazıya çevrilir.
class Voice extends ChangeNotifier {
  final _s = SpeechToText();
  bool listening = false;
  String? error;

  Future<void> toggle(ValueChanged<String> onText) async {
    if (listening) return stop();
    error = null;
    try {
      // Paket tek nesnedir ve dinleyicileri yalnızca ilk açılışta alır. Her ekran kendi dinleyicisini
      // yeniden bağlamazsa ikinci kullanımda "Dinliyorum" yazısı takılı kalır.
      final ok = await _s.initialize(onStatus: _status, onError: _failed);
      if (_gone) return;
      _s.statusListener = _status;
      _s.errorListener = _failed;
      if (!ok) {
        error = 'Mikrofon izni kapalı ya da bu cihazda ses tanıma yok.';
        return _set(false);
      }
      _set(true);
      await _s.listen(
        onResult: (r) => onText(r.recognizedWords),
        listenOptions: SpeechListenOptions(partialResults: true, cancelOnError: true, listenMode: ListenMode.dictation,
            localeId: 'tr_TR', listenFor: const Duration(seconds: 45), pauseFor: const Duration(seconds: 3)),
      );
    } catch (e) {
      debugPrint('Ses tanıma: $e');
      error = 'Ses tanıma şu an çalışmadı. Yazarak ekleyebilirsin.';
      _set(false);
    }
  }

  void _status(String s) {
    if (s == 'done' || s == 'notListening') _set(false);
  }

  void _failed(SpeechRecognitionError e) {
    error = switch (e.errorMsg) {
      'error_no_match' || 'error_speech_timeout' => 'Duyamadım. Mikrofona dokunup yeniden söyle.',
      'error_permission' => 'Mikrofon izni kapalı. Telefonun ayarlarından açabilirsin.',
      'error_network' || 'error_network_timeout' => 'Ses tanıma için internet gerekiyor.',
      _ => 'Ses tanıma şu an çalışmadı. Yazarak ekleyebilirsin.',
    };
    _set(false);
  }

  void _set(bool v) {
    listening = v;
    notifyListeners();
  }

  Future<void> stop() async {
    await _s.stop();
    _set(false);
  }

  bool _gone = false;
  @override
  void notifyListeners() {
    if (!_gone) super.notifyListeners();
  }

  @override
  void dispose() {
    _gone = true;
    _s.cancel();
    super.dispose();
  }
}
