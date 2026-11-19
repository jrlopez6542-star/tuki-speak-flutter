// Implementación de [VoiceAudioCache] (F1-4b).
//
// Síntesis con `flutter_tts` 4.2.5 + reproducción con `just_audio`
// 0.10.6 + directorio con `path_provider` 2.1.6.
//
// ---- Evaluación de `synthesizeToFile` (código fuente del plugin) ----
// `FlutterTts.synthesizeToFile(text, fileName, [isFullPath])`
// (`lib/flutter_tts.dart:376`, plugin 4.2.5):
// - Con `isFullPath: true`, Android escribe en la ruta absoluta dada
//   (`FlutterTtsPlugin.kt:708-721`: `File(fileName)` +
//   `tts.synthesizeToFile(...)`). Con `isFullPath: false` (default),
//   en API 30+ escribe en la biblioteca de Música del usuario vía
//   MediaStore (`DIRECTORY_MUSIC`) — NO sirve para una caché interna.
//   Por eso aquí siempre se usa `isFullPath: true` con la ruta del
//   directorio temporal de la app.
// - Formato: WAV (el plugin declara MIME `audio/wav`; es lo que
//   produce `TextToSpeech.synthesizeToFile` en Android).
// - Sin red: el plugin delega en el motor TTS del sistema, el mismo
//   que `speak()` en vivo — síntesis local, sin llamadas de red en el
//   camino del plugin. (Si una voz concreta del sistema necesitara
//   red, le pasaría igual al `speak()` en vivo; F1 usa la voz
//   en-US del dispositivo, como `TtsFlutter`.)
// - Finalización: el `Future` de `synthesizeToFile` NO espera a que
//   termine la síntesis salvo que se active `awaitSynthCompletion`
//   (`lib/flutter_tts.dart:348-351`). Esta clase NO usa ese flag:
//   en caso de error el resultado nativo nunca se resuelve y el
//   `Future` quedaría colgado (`FlutterTtsPlugin.kt:172-176` solo
//   pone `synth = false`, sin completar `synthResult`). En su lugar
//   usa los handlers `setCompletionHandler` / `setErrorHandler`
//   (disparados siempre por `synth.onComplete` / `synth.onError`,
//   `FlutterTtsPlugin.kt:111-116,170-189`) con un `Completer` y un
//   timeout ([_synthTimeout], default 30 s): si expira o hay error,
//   se borra el archivo parcial y se habla en vivo.
// - La instancia de `FlutterTts` es propia de esta clase (no se
//   comparte con `TtsFlutter`): los handlers de finalización son por
//   instancia y esta clase los pone y los quita en cada síntesis.
//   Uso secuencial: dos `speak()` concurrentes pisarían los handlers
//   (el Bloc habla de uno en uno, como en F1).
//
// `just_audio` solo reproduce archivos (`setFilePath` + `play()`):
// `flutter_tts` no reproduce archivos. No hacen falta permisos nuevos
// en `AndroidManifest.xml`: el directorio temporal es interno de la
// app y la reproducción de archivos locales no pide permisos.

import 'dart:async';
import 'dart:io';

import 'package:flutter_tts/flutter_tts.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:tukispeak/core/audio/voice_audio_cache.dart';

/// Reproductor de archivos vía `just_audio` (costura real de
/// [AudioFilePlayer]).
class JustAudioFilePlayer implements AudioFilePlayer {
  JustAudioFilePlayer({AudioPlayer? player})
    : _player = player ?? AudioPlayer();

  final AudioPlayer _player;

  @override
  Future<void> playFile(String path) async {
    await _player.setFilePath(path);
    await _player.play();
  }

  @override
  Future<void> stop() async => _player.stop();
}

/// Caché de audio de voz: hit reproduce el archivo, miss sintetiza
/// con el TTS del dispositivo, guarda y reproduce.
class VoiceAudioCacheImpl implements VoiceAudioCache {
  VoiceAudioCacheImpl({
    FlutterTts? tts,
    AudioFilePlayer? player,
    Future<Directory> Function()? cacheDirectory,
    this.synthTimeout = const Duration(seconds: 30),
  }) : _tts = tts ?? FlutterTts(),
       _player = player ?? JustAudioFilePlayer(),
       _cacheDirectory = cacheDirectory ?? _defaultCacheDirectory;

  static Future<Directory> _defaultCacheDirectory() async {
    final temp = await getTemporaryDirectory();
    return Directory('${temp.path}/$voiceCacheSubdir');
  }

  final FlutterTts _tts;
  final AudioFilePlayer _player;
  final Future<Directory> Function() _cacheDirectory;

  /// Tiempo máximo de espera a que termine una síntesis antes de
  /// caer al habla en vivo (campo público con formal inicializador,
  /// mismo precedente que `ProgressCubit.store`).
  final Duration synthTimeout;

  @override
  Future<void> speak(
    String text, {
    String language = 'en-US',
    double rate = 0.9,
  }) async {
    final dir = await _cacheDirectory();
    await dir.create(recursive: true);
    final file = File(
      '${dir.path}/${voiceCacheFileName(text, language: language, rate: rate)}',
    );
    if (await file.exists()) {
      await _player.playFile(file.path);
      return;
    }
    final synthesized = await _synthesizeToFile(
      text,
      file,
      language: language,
      rate: rate,
    );
    if (synthesized) {
      await _player.playFile(file.path);
    } else {
      // Sin audio guardado: hablar en vivo, como TtsFlutter.
      // FIX-VOZ-001: aplicar idioma y rate también aquí (antes se
      // hablaba sin rate, a la velocidad por defecto del plugin).
      await _tts.setLanguage(language);
      await _tts.setSpeechRate(rate / 2);
      await _tts.speak(text);
    }
  }

  @override
  Future<void> stop() async {
    await _player.stop();
    await _tts.stop();
  }

  /// Sintetiza [text] en [file] (WAV). Devuelve `true` solo si el
  /// archivo quedó guardado y no vacío; en cualquier fallo borra el
  /// parcial y devuelve `false`.
  Future<bool> _synthesizeToFile(
    String text,
    File file, {
    required String language,
    required double rate,
  }) async {
    await _tts.setLanguage(language);
    // FIX-VOZ-001: conversión de escala PWA → flutter_tts (el plugin
    // en Android multiplica el rate ×2; ver `TtsFlutter`): sin el /2
    // el WAV quedaba sintetizado a 1.8x (0.9) / 1.08x (0.54).
    await _tts.setSpeechRate(rate / 2);
    final done = Completer<bool>();
    _tts.setCompletionHandler(() {
      if (!done.isCompleted) done.complete(true);
    });
    _tts.setErrorHandler((_) {
      if (!done.isCompleted) done.complete(false);
    });
    try {
      await _tts.synthesizeToFile(text, file.path, true);
      final ok = await done.future.timeout(
        synthTimeout,
        onTimeout: () => false,
      );
      if (!ok) {
        if (await file.exists()) await file.delete();
        return false;
      }
      if (!await file.exists() || await file.length() == 0) {
        if (await file.exists()) await file.delete();
        return false;
      }
      return true;
    } catch (_) {
      if (await file.exists()) await file.delete();
      return false;
    } finally {
      _tts.setCompletionHandler(() {});
      _tts.setErrorHandler((_) {});
    }
  }
}
