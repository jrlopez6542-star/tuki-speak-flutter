// Interfaz de la caché de audio de voz (F1-4b, PLAN-001 §B.1/B.5,
// cambio de alcance 2026-11-16: solo voz online + caché).
//
// Cuando un texto ya tiene su audio guardado, se reproduce desde la
// caché sin volver a generarlo; si el texto es nuevo, se genera con
// el TTS del dispositivo y se guarda. La clave es texto + voz + rate
// (ver [voiceCacheFileName]).
//
// La caché vive en el directorio temporal de la app
// (`getTemporaryDirectory()` + [voiceCacheSubdir]): el sistema puede
// limpiarlo cuando necesite espacio, y eso es aceptable — un miss
// solo regenera el audio. Sin evicción en F1: la lección tiene pocos
// textos (6 `ex` + 3 `sents` + `say` de quiz), el crecimiento es
// acotado (seguimiento, no purga).
//
// Ningún widget llama a esto directamente: el Bloc de lección lo
// consumirá a través de esta interfaz (cableado pendiente,
// I-F1-04b). La síntesis es la del dispositivo (`flutter_tts`,
// sin red ni nube); la reproducción del archivo es `just_audio`.

import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Voz modelo con caché de audio: habla [text], reutilizando el
/// archivo guardado cuando existe.
abstract class VoiceAudioCache {
  /// Reproduce [text] en voz alta.
  ///
  /// [language] es el locale BCP-47 (`en-US` para la voz modelo);
  /// [rate] es la velocidad (0.54 lenta, 0.9 normal en la PWA;
  /// lenta = 0.9 × 0.6, como la PWA).
  /// Hit de caché: reproduce el archivo guardado. Miss: sintetiza
  /// con el TTS del dispositivo, guarda el archivo y lo reproduce.
  /// Si la síntesis falla, habla en vivo (sin guardar) para que la
  /// lección no se quede sin voz modelo.
  Future<void> speak(
    String text, {
    String language = 'en-US',
    double rate = 0.9,
  });

  /// Detiene la reproducción/síntesis en curso, si hay alguna.
  Future<void> stop();
}

/// Costura testeable para reproducir un archivo de audio.
///
/// `just_audio` no se mockea directamente: esta interfaz es el punto
/// de inyección para los tests (sin plataforma ni audio real).
abstract class AudioFilePlayer {
  /// Reproduce el archivo en [path] hasta el final.
  Future<void> playFile(String path);

  /// Detiene la reproducción en curso, si hay alguna.
  Future<void> stop();
}

/// Subdirectorio de la caché dentro del directorio temporal de la app.
///
/// FIX-VOZ-001: `tts-cache-v2` invalida los WAV sintetizados antes del
/// fix (voz rápida): compartían la misma clave (la clave usa el rate
/// en escala PWA, que no cambió), así que sin este cambio el hit de
/// caché seguiría reproduciendo el audio viejo a 1.8x. El directorio
/// viejo queda huérfano en el temporal y el sistema puede limpiarlo.
const String voiceCacheSubdir = 'tts-cache-v2';

/// Nombre de archivo de caché para un texto + voz + rate.
///
/// SHA-256 (hex) de `language|rate|text` + `.wav` (Android
/// `TextToSpeech.synthesizeToFile` produce WAV). SHA-256 es del
/// paquete oficial `crypto` (Dart team, sin código de plataforma):
/// determinista, sin colisiones prácticas entre textos distintos, y
/// distingue voz y rate (mismo texto con voz o rate distintos da un
/// nombre distinto). Alternativa descartada: hash propio (p. ej.
/// FNV-1a) — más débil y sin ventaja, porque `crypto` ya llega como
/// transitiva de `just_audio`.
String voiceCacheFileName(
  String text, {
  String language = 'en-US',
  double rate = 0.9,
}) {
  final digest = sha256.convert(utf8.encode('$language|$rate|$text'));
  return '$digest.wav';
}
