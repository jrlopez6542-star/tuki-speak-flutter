// Interfaz de texto a voz (PLAN-001 §B.1).
//
// SOLO INTERFAZ EN F0: la implementación con `flutter_tts` (voz del
// dispositivo, sin Azure) llega en F1. Azure/TTS en la nube es F3
// (D-06). Ningún widget llama a TTS directamente: todo pasa por esta
// interfaz.

/// Texto a voz del dispositivo (implementación en F1).
abstract class TtsService {
  /// Lee [text] en voz alta.
  ///
  /// [language] es el locale BCP-47 (`en-US` para la voz modelo,
  /// `es-ES` para español); [rate] es la velocidad (0.54 lenta,
  /// 0.9 normal en la PWA; lenta = 0.9 × 0.6, como la PWA).
  Future<void> speak(
    String text, {
    String language = 'en-US',
    double rate = 0.9,
  });

  /// Detiene la lectura en curso, si hay alguna.
  Future<void> stop();
}
