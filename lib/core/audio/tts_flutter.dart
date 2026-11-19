// Implementación `flutter_tts` de [TtsService] (F1-3, PLAN-001 §B.1).
//
// Voz modelo del dispositivo, sin Azure ni nube (D-06: Azure/TTS en la
// nube es F3). Sin claves ni secretos. La voz modelo es en-US y el rate
// es 0.9 normal / 0.54 lenta (PLAN-001 §B.5, F1-D-10; lenta = 0.9 ×
// 0.6, como la PWA); ambos llegan como
// parámetros de [TtsService.speak], con esos valores por defecto en la
// interfaz — esta clase solo los traslada al plugin, en ese orden
// (idioma, rate, texto), antes de cada lectura.
//
// FIX-VOZ-001: el rate que recibe esta clase está en escala PWA
// (1.0 = velocidad normal), pero el plugin en Android lo multiplica
// ×2 (`FlutterTtsPlugin.kt`: «Android 1.0 is mapped to flutter 0.5»,
// `setSpeechRate(rate * 2.0f)`). Sin la conversión, 0.9 llegaba a
// 1.8x y la voz sonaba muy rápida en el HONOR. Por eso aquí se pasa
// `rate / 2` al plugin (0.9 → 0.45 normal, 0.54 → 0.27 lenta).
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
    // FIX-VOZ-001: conversión de escala PWA → flutter_tts (ver
    // cabecera): sin el /2 el plugin duplicaba la velocidad.
    await _tts.setSpeechRate(rate / 2);
    await _tts.speak(text);
  }

  @override
  Future<void> stop() async {
    await _tts.stop();
  }
}
