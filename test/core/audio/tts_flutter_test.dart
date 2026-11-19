// Tests de `TtsFlutter` (F1-3, F1-T16).
//
// Sin audio real: se mockea el MethodChannel `flutter_tts` y se verifica
// que `speak`/`stop` lleguen al plugin con el idioma y el rate correctos
// (en-US, 0.9 normal / 0.54 lenta en escala PWA; lenta = 0.9 × 0.6,
// como la PWA). FIX-VOZ-001: la implementación pasa `rate / 2` al
// plugin (0.45 / 0.27), porque en Android el plugin multiplica el
// rate ×2. La prueba con voz real en el dispositivo es F1-P02/P07
// (HONOR).

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tukispeak/core/audio/tts_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('flutter_tts');
  final calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async {
          calls.add(call);
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('speak normal: en-US y rate 0.9 → 0.45 al plugin (F1-T16)', () async {
    final tts = TtsFlutter();
    await tts.speak('hello');

    expect(calls.map((call) => call.method).toList(), [
      'setLanguage',
      'setSpeechRate',
      'speak',
    ]);
    expect(calls[0].arguments, 'en-US');
    // FIX-VOZ-001: escala PWA 0.9 → 0.45 al plugin (×2 en Android).
    expect(calls[1].arguments, 0.45);
    // En el host de test el plugin envía el texto plano; en Android lo
    // envuelve en un mapa {text, focus} (comportamiento del plugin).
    expect(calls[2].arguments, 'hello');
  });

  test('speak lenta: rate 0.54 → 0.27 al plugin (F1-T16)', () async {
    final tts = TtsFlutter();
    await tts.speak('good morning', rate: 0.54);

    expect(calls.map((call) => call.method).toList(), [
      'setLanguage',
      'setSpeechRate',
      'speak',
    ]);
    expect(calls[0].arguments, 'en-US');
    // FIX-VOZ-001: escala PWA 0.54 → 0.27 al plugin (×2 en Android).
    expect(calls[1].arguments, 0.27);
    expect(calls[2].arguments, 'good morning');
  });

  test('speak traslada el idioma pedido', () async {
    final tts = TtsFlutter();
    await tts.speak('hola', language: 'es-ES');

    expect(calls[0].method, 'setLanguage');
    expect(calls[0].arguments, 'es-ES');
  });

  test('stop llama a stop del plugin (F1-T16)', () async {
    final tts = TtsFlutter();
    await tts.stop();

    expect(calls.map((call) => call.method).toList(), ['stop']);
  });

  test('cada speak reaplica idioma y rate', () async {
    final tts = TtsFlutter();
    await tts.speak('hello');
    await tts.speak('hi', rate: 0.54);

    expect(calls.map((call) => call.method).toList(), [
      'setLanguage',
      'setSpeechRate',
      'speak',
      'setLanguage',
      'setSpeechRate',
      'speak',
    ]);
    // FIX-VOZ-001: 0.54 → 0.27 al plugin.
    expect(calls[4].arguments, 0.27);
  });
}
