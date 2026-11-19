// Interfaz de reconocimiento de voz (F1-4, PLAN-001 §B.1/B.2).
//
// El Bloc de lección (I-F1-05) consume solo esta interfaz: ningún widget
// llama a `speech_to_text` directamente. La puntuación vive en
// `score_speech.dart` (pura); aquí solo llegan transcripción +
// alternativas + confianza.
//
// Flujo (PLAN-001 §B.5): `initialize()` al entrar al primer ejercicio
// de voz (no al arrancar la app, para no pedir el permiso antes de
// tiempo). Si devuelve `false` (permiso denegado o sin reconocimiento)
// el Bloc entra en **modo escucha** — aquí solo se expone la
// disponibilidad, el modo lo implementa I-F1-05.

import 'package:tukispeak/core/audio/score_speech.dart';

/// Resultado de una escucha: las alternativas del reconocedor.
/// La primera es la mejor transcripción; las demás son las hipótesis
/// secundarias que `scoreSpeech` usa para rescatar palabras (0.75).
class SpeechListenResult {
  const SpeechListenResult({required this.alternatives, required this.isFinal});

  /// Alternativas en orden de confianza (primera = mejor).
  final List<SpeechAlternative> alternatives;

  /// `true` si el reconocedor cerró la escucha (con
  /// `partialResults: false` todos los resultados son finales).
  final bool isFinal;

  /// Mejor transcripción ('' si no hay alternativas).
  String get transcript =>
      alternatives.isEmpty ? '' : alternatives.first.transcript;

  /// Confianza de la mejor transcripción (`-1` si no disponible).
  double get confidence =>
      alternatives.isEmpty ? -1 : alternatives.first.confidence;

  /// `true` si no se reconoció nada aprovechable.
  bool get isEmpty => transcript.trim().isEmpty;
}

/// Un idioma disponible para reconocer (`LocaleName` del plugin).
class SpeechLocale {
  const SpeechLocale({required this.localeId, required this.name});

  /// Identificador BCP-47 (`en-US`).
  final String localeId;

  /// Nombre para mostrar, localizado según el sistema.
  final String name;
}

/// Error de reconocimiento distinguible por el Bloc.
enum SpeechErrorKind {
  /// El reconocedor no oyó nada (`error_no_match` / `error_speech_timeout`
  /// en Android): panel «No te escuché» (PWA `renderSpeechError`).
  noSpeech,

  /// Permiso de micrófono denegado (`error_permission`): modo escucha.
  permissionDenied,

  /// Sin reconocimiento disponible (sin micrófono, idioma no
  /// disponible, error de cliente): modo escucha.
  unavailable,

  /// Micrófono ocupado por otra app (`error_busy`).
  busy,

  /// Fallo de red del reconocedor (`error_network*` / `error_server*`).
  network,

  /// Cualquier otro error del reconocedor.
  unknown,
}

/// Error de reconocimiento con su causa original del plugin.
class SpeechError {
  const SpeechError(this.kind, [this.message = '']);

  /// Causa distinguible (lo que el Bloc usa para decidir).
  final SpeechErrorKind kind;

  /// Mensaje original del plugin (`errorMsg`), para diagnóstico.
  final String message;
}

/// Reconocimiento de voz online (implementación en F1).
abstract class SpeechService {
  /// `true` si `initialize()` tuvo éxito (permiso + reconocimiento).
  /// Sin `hasSpeechRecognition` en `speech_to_text` 7.5.0: se usa
  /// `isAvailable` tras `initialize()`.
  bool get isAvailable;

  /// `true` mientras una escucha está activa.
  bool get isListening;

  /// Inicializa el reconocimiento (el plugin pide `RECORD_AUDIO` en su
  /// propio `initialize()`; sin `permission_handler`). Devuelve `false`
  /// si no hay permiso o no hay reconocimiento: el Bloc entra en modo
  /// escucha. No lanza.
  Future<bool> initialize();

  /// Escucha una intervención con los parámetros del plan (PLAN-001
  /// §B.5): `localeId: en-US`, `listenMode: confirmation`,
  /// `partialResults: false`, `listenFor: 12 s`, `pauseFor: 4 s`
  /// (FIX-VOZ-001: era 2 s).
  /// El reconocimiento es online (sin `onDevice`): sin red el plugin
  /// falla con error de red y el Bloc lo mapea al panel
  /// «No te escuché».
  ///
  /// [onResult] recibe el resultado final con sus alternativas;
  /// [onError] recibe los errores distinguibles ([SpeechErrorKind]).
  /// Si ya se está escuchando, un segundo `listen()` es la parada
  /// manual (como el segundo toque al micrófono en la PWA): detiene la
  /// escucha sin error. Si no se inicializó, llama a [onError] con
  /// [SpeechErrorKind.unavailable] y no lanza.
  Future<void> listen({
    required void Function(SpeechListenResult result) onResult,
    void Function(SpeechError error)? onError,
  });

  /// Parada manual: detiene la escucha y entrega el resultado final si
  /// hubo voz (sin error, como el segundo toque en la PWA). Si no se
  /// estaba escuchando, no hace nada.
  Future<void> stop();

  /// Cancela la escucha sin entregar resultado final.
  Future<void> cancel();

  /// Idiomas de reconocimiento disponibles.
  Future<List<SpeechLocale>> locales();
}
