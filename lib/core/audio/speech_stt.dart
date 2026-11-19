// Implementación `speech_to_text` 7.5.0 de [SpeechService] (F1-4,
// PLAN-001 §B.1/B.5).
//
// Reconocimiento ONLINE (cambio de alcance 2026-11-16, sin modo voz
// offline): el reconocimiento va por red; no se pide `onDevice` (el
// default del plugin). El [SpeechToText] se inyecta por constructor
// para poder testear sin plataforma real; en producción se usa la
// instancia por defecto. Mismo patrón que [TtsFlutter] (F1-3).
//
// Parámetros del plan (fijos en esta clase, no configurables por el
// Bloc): `localeId: en-US`, `listenMode: confirmation`,
// `partialResults: false`, `listenFor: 12 s` (parada forzosa de la
// PWA, `recognize()`, `src/audio.js:43-54`), `pauseFor: 4 s`
// (FIX-VOZ-001: era 2 s y el mic se cerraba antes de que el usuario
// hablara en el HONOR).
// `listenMode` solo está documentado para iOS; su efecto en Android
// es NO VERIFICADO (DEPENDENCIES-001 §1).
//
// ---- Nota online (I-F1-04b, cambio de alcance 2026-11-16) ----
// Sin reconocimiento offline: en modo avión el plugin falla con error
// de red (`error_network*` / `error_server*` → [SpeechErrorKind.network])
// y el Bloc lo mapea al panel «No te escuché» con «Intentar de nuevo»
// / «Saltar» (F1-P05 verifica esa degradación elegante, no
// reconocimiento offline). No hay detección de red ni reintentos
// automáticos en esta clase.
// ---- Fin de la nota ----
//
// Errores (códigos Android de `SpeechRecognizer`, documentados en la
// API del plugin): `error_no_match` / `error_speech_timeout` →
// `noSpeech` (panel «No te escuché», PWA `renderSpeechError`,
// `src/lessons.js:522`); `error_permission` → `permissionDenied`
// (modo escucha); resto mapeado en [_mapErrorKind].
//
// Parada manual (PWA `micManualStop`, `src/lessons.js:534`): el segundo
// toque al micrófono detiene la escucha sin error. Aquí [_manualStop]
// traga el error tardío que el plugin puede emitir al parar sin voz;
// si hubo voz, `stop()` entrega el resultado final por [onResult].

import 'package:speech_to_text/speech_recognition_error.dart' as stt;
import 'package:speech_to_text/speech_recognition_result.dart' as stt;
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:tukispeak/core/audio/score_speech.dart';
import 'package:tukispeak/core/audio/speech_service.dart';

/// Reconocimiento de voz online vía `speech_to_text` 7.5.0.
class SpeechStt implements SpeechService {
  SpeechStt({stt.SpeechToText? speech}) : _stt = speech ?? stt.SpeechToText();

  /// Idioma de escucha (PLAN-001 §B.5).
  static const String listenLocaleId = 'en-US';

  /// Parada forzosa (PWA `recognize()`: 12 s).
  static const Duration listenFor = Duration(seconds: 12);

  /// Pausa sin voz que cierra la escucha (PWA `finalTimeout`: 2 s).
  /// FIX-VOZ-001: 4 s (era 2 s) para dar tiempo a hablar tras tocar
  /// el micrófono; el arranque ya no es automático (mic manual).
  static const Duration pauseFor = Duration(seconds: 4);

  final stt.SpeechToText _stt;

  bool _listening = false;

  /// Parada manual en curso: el error tardío del plugin no es error.
  bool _manualStop = false;

  void Function(SpeechListenResult result)? _onResult;
  void Function(SpeechError error)? _onError;

  @override
  bool get isAvailable => _stt.isAvailable;

  @override
  bool get isListening => _listening;

  @override
  Future<bool> initialize() async {
    try {
      return await _stt.initialize(
        onError: _handlePluginError,
        onStatus: _handleStatus,
      );
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> listen({
    required void Function(SpeechListenResult result) onResult,
    void Function(SpeechError error)? onError,
  }) async {
    // Segundo toque al micrófono = parada manual, sin error.
    if (_listening) {
      await stop();
      return;
    }
    if (!isAvailable) {
      onError?.call(const SpeechError(SpeechErrorKind.unavailable));
      return;
    }
    _onResult = onResult;
    _onError = onError;
    _manualStop = false;
    try {
      await _stt.listen(
        onResult: _handlePluginResult,
        listenOptions: stt.SpeechListenOptions(
          localeId: listenLocaleId,
          listenMode: stt.ListenMode.confirmation,
          partialResults: false,
          listenFor: listenFor,
          pauseFor: pauseFor,
        ),
      );
      _listening = true;
    } catch (e) {
      _listening = false;
      onError?.call(SpeechError(SpeechErrorKind.unknown, '$e'));
    }
  }

  @override
  Future<void> stop() async {
    if (!_listening) return;
    _manualStop = true;
    _listening = false;
    await _stt.stop();
  }

  @override
  Future<void> cancel() async {
    if (!_listening) return;
    _manualStop = true;
    _listening = false;
    await _stt.cancel();
  }

  @override
  Future<List<SpeechLocale>> locales() async {
    try {
      final found = await _stt.locales();
      return found
          .map(
            (locale) =>
                SpeechLocale(localeId: locale.localeId, name: locale.name),
          )
          .toList();
    } catch (_) {
      return const [];
    }
  }

  void _handlePluginResult(stt.SpeechRecognitionResult result) {
    if (result.finalResult) _listening = false;
    final alternatives = result.alternates
        .map(
          (words) => SpeechAlternative(
            transcript: words.recognizedWords,
            confidence: words.confidence,
          ),
        )
        .toList();
    // Resultado final sin texto aprovechable: no se oyó nada.
    if (alternatives.isEmpty || alternatives.first.transcript.trim().isEmpty) {
      if (result.finalResult && !_manualStop) {
        _onError?.call(const SpeechError(SpeechErrorKind.noSpeech));
      }
      return;
    }
    _onResult?.call(
      SpeechListenResult(
        alternatives: alternatives,
        isFinal: result.finalResult,
      ),
    );
  }

  void _handlePluginError(stt.SpeechRecognitionError error) {
    // Parada manual: el error tardío (p. ej. `error_no_match` al parar
    // sin voz) no es un error y no muestra el panel.
    if (_manualStop) return;
    _listening = false;
    _onError?.call(SpeechError(_mapErrorKind(error.errorMsg), error.errorMsg));
  }

  void _handleStatus(String status) {
    if (status == 'done' || status == 'notListening') {
      _listening = false;
    }
  }

  static SpeechErrorKind _mapErrorKind(String errorMsg) {
    switch (errorMsg) {
      case 'error_no_match':
      case 'error_speech_timeout':
        return SpeechErrorKind.noSpeech;
      case 'error_permission':
        return SpeechErrorKind.permissionDenied;
      case 'error_network':
      case 'error_network_timeout':
      case 'error_server':
      case 'error_server_disconnected':
        return SpeechErrorKind.network;
      case 'error_busy':
        return SpeechErrorKind.busy;
      case 'error_audio_error':
      case 'error_client':
      case 'error_language_not_supported':
      case 'error_language_unavailable':
        return SpeechErrorKind.unavailable;
      default:
        return SpeechErrorKind.unknown;
    }
  }
}
