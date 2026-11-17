// Implementación `flutter_tts` de [TtsService] (F1-3, PLAN-001 §B.1).
//
// Voz modelo del dispositivo, sin Azure ni nube (D-06: Azure/TTS en la
// nube es F3). Sin claves ni secretos. La voz modelo es en-US y el rate
// es 0.9 normal / 0.6 lenta (PLAN-001 §B.5, F1-D-10); ambos llegan como
// parámetros de [TtsService.speak], con esos valores por defecto en la
// interfaz — esta clase solo los traslada al plugin, en ese orden
// (idioma, rate, texto), antes de cada lectura.
//
// El [FlutterTts] se inyecta por constructor para poder testear sin
// plataforma real; en producción se usa la instancia por defecto.

import 'package:flutter_tts/flutter_tts.dart';
import 'package:tukispeak/core/audio/tts_service.dart';

/// TTS del dispositivo vía `flutter_tts`.
class TtsFlutter implements TtsService {
  TtsFlutter({FlutterTts? tts}) : _tts = tts ?? FlutterTts();

  final FlutterTts _tts;

  @override
  Future<void> speak(
    String text, {
    String language = 'en-US',
    double rate = 0.9,
  }) async {
    await _tts.setLanguage(language);
    await _tts.setSpeechRate(rate);
    await _tts.speak(text);
  }

  @override
  Future<void> stop() async {
    await _tts.stop();
  }
}
