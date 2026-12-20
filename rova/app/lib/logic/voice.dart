import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Rova's voice: reads text aloud, and turns the user's speech into text.
class Voice extends ChangeNotifier {
  Voice._();
  static final instance = Voice._();

  final _tts = FlutterTts();
  final _stt = SpeechToText();
  bool speaking = false;
  bool listening = false;
  bool _ttsReady = false;
  bool? _sttReady;
  String? _sttLocale;
  String? speakingKey;

  Future<void> _initTts() async {
    if (_ttsReady) return;
    _ttsReady = true;
    // Azerbaijani where the device has it, Turkish (close and widely installed) otherwise.
    for (final lang in ['az-AZ', 'tr-TR']) {
      try {
        final ok = await _tts.isLanguageAvailable(lang);
        if (ok == true || ok == 1) {
          await _tts.setLanguage(lang);
          break;
        }
      } catch (_) {}
    }
    await _tts.setSpeechRate(defaultTargetPlatform == TargetPlatform.iOS ? .5 : .48);
    _tts.setCompletionHandler(() {
      speaking = false;
      speakingKey = null;
      notifyListeners();
    });
    _tts.setCancelHandler(() {
      speaking = false;
      speakingKey = null;
      notifyListeners();
    });
  }

  /// Speaks [text]; calling again with the same [key] stops it.
  Future<void> toggleSpeak(String key, String text) async {
    await _initTts();
    if (speaking) {
      await _tts.stop();
      final same = speakingKey == key;
      speaking = false;
      speakingKey = null;
      notifyListeners();
      if (same) return;
    }
    speaking = true;
    speakingKey = key;
    notifyListeners();
    await _tts.speak(text);
  }

  Future<void> stop() async {
    await _tts.stop();
    speaking = false;
    speakingKey = null;
    notifyListeners();
  }

  Future<bool> _initStt() async {
    if (_sttReady != null) return _sttReady!;
    try {
      _sttReady = await _stt.initialize(onStatus: (s) {
        if (s == 'done' || s == 'notListening') {
          listening = false;
          notifyListeners();
        }
      }, onError: (_) {
        listening = false;
        notifyListeners();
      });
      if (_sttReady!) {
        final locales = await _stt.locales();
        String? pick(String prefix) {
          for (final l in locales) {
            if (l.localeId.toLowerCase().replaceAll('-', '_').startsWith(prefix)) return l.localeId;
          }
          return null;
        }

        _sttLocale = pick('az') ?? pick('tr');
      }
    } catch (_) {
      _sttReady = false;
    }
    return _sttReady!;
  }

  /// Starts dictation. [onText] gets the running transcript; [onDone] the final one.
  Future<bool> listen({required void Function(String) onText, required void Function(String) onDone}) async {
    if (!await _initStt()) return false;
    await stop();
    listening = true;
    notifyListeners();
    await _stt.listen(
      onResult: (SpeechRecognitionResult r) {
        onText(r.recognizedWords);
        if (r.finalResult) {
          listening = false;
          notifyListeners();
          onDone(r.recognizedWords);
        }
      },
      listenOptions: SpeechListenOptions(
        localeId: _sttLocale,
        listenFor: const Duration(minutes: 2),
        pauseFor: const Duration(seconds: 4),
        partialResults: true,
        listenMode: ListenMode.dictation,
      ),
    );
    return true;
  }

  Future<void> stopListening() async {
    await _stt.stop();
    listening = false;
    notifyListeners();
  }
}
