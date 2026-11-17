// Tests de `SpeechStt` (F1-T15) con el plugin falseado (mocktail).
//
// Sin micrófono ni plataforma real: se falsea `SpeechToText` y se
// capturan los callbacks que la implementación registra en
// `initialize()` / `listen()` para simular resultados y errores del
// reconocedor. La prueba con micrófono real es F1-P02/P03/P05 (HONOR).

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:speech_to_text/speech_recognition_error.dart' as stt;
import 'package:speech_to_text/speech_recognition_result.dart' as stt;
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:tukispeak/core/audio/speech_service.dart';
import 'package:tukispeak/core/audio/speech_stt.dart';

class MockSpeechToText extends Mock implements stt.SpeechToText {}

stt.SpeechRecognitionResult finalResult(
  List<stt.SpeechRecognitionWords> alternates,
) => stt.SpeechRecognitionResult(alternates, stt.ResultType.finalResult.value);

void _noopResultListener(stt.SpeechRecognitionResult _) {}
void _noopErrorListener(stt.SpeechRecognitionError _) {}
void _noopStatusListener(String _) {}

void main() {
  setUpAll(() {
    registerFallbackValue(_noopResultListener);
    registerFallbackValue(_noopErrorListener);
    registerFallbackValue(_noopStatusListener);
    registerFallbackValue(stt.SpeechListenOptions());
  });

  late MockSpeechToText plugin;
  late SpeechStt service;
  late List<SpeechListenResult> results;
  late List<SpeechError> errors;
  stt.SpeechErrorListener? capturedOnError;
  stt.SpeechStatusListener? capturedOnStatus;
  stt.SpeechResultListener? capturedOnResult;
  stt.SpeechListenOptions? capturedOptions;

  void stubInitialize({bool value = true}) {
    when(
      () => plugin.initialize(
        onError: any(named: 'onError'),
        onStatus: any(named: 'onStatus'),
      ),
    ).thenAnswer((invocation) async {
      capturedOnError =
          invocation.namedArguments[#onError] as stt.SpeechErrorListener?;
      capturedOnStatus =
          invocation.namedArguments[#onStatus] as stt.SpeechStatusListener?;
      return value;
    });
  }

  void stubListen() {
    when(
      () => plugin.listen(
        onResult: any(named: 'onResult'),
        listenOptions: any(named: 'listenOptions'),
      ),
    ).thenAnswer((invocation) async {
      capturedOnResult =
          invocation.namedArguments[#onResult] as stt.SpeechResultListener?;
      capturedOptions =
          invocation.namedArguments[#listenOptions] as stt.SpeechListenOptions?;
    });
  }

  Future<void> startListening() async {
    await service.initialize();
    await service.listen(onResult: results.add, onError: errors.add);
  }

  setUp(() {
    plugin = MockSpeechToText();
    service = SpeechStt(speech: plugin);
    results = [];
    errors = [];
    capturedOnError = null;
    capturedOnStatus = null;
    capturedOnResult = null;
    capturedOptions = null;
    when(() => plugin.isAvailable).thenReturn(true);
    when(() => plugin.stop()).thenAnswer((_) async {});
    when(() => plugin.cancel()).thenAnswer((_) async {});
    when(() => plugin.locales()).thenAnswer(
      (_) async => [stt.LocaleName('en-US', 'English (United States)')],
    );
    stubInitialize();
    stubListen();
  });

  group('initialize (F1-T15)', () {
    test('true → disponible', () async {
      expect(await service.initialize(), isTrue);
      expect(service.isAvailable, isTrue);
    });

    test('false → no disponible (el Bloc entra en modo escucha)', () async {
      when(() => plugin.isAvailable).thenReturn(false);
      stubInitialize(value: false);

      expect(await service.initialize(), isFalse);
      expect(service.isAvailable, isFalse);
    });

    test('excepción del plugin → false, no lanza', () async {
      when(
        () => plugin.initialize(
          onError: any(named: 'onError'),
          onStatus: any(named: 'onStatus'),
        ),
      ).thenThrow(Exception('init boom'));

      expect(await service.initialize(), isFalse);
    });
  });

  group('listen (F1-T15)', () {
    test('entrega transcript + alternativas + confianza', () async {
      await startListening();

      capturedOnResult!(
        finalResult([
          stt.SpeechRecognitionWords('hello', null, 0.9),
          stt.SpeechRecognitionWords('hallo', null, 0.8),
        ]),
      );

      expect(results, hasLength(1));
      expect(results[0].transcript, 'hello');
      expect(results[0].confidence, 0.9);
      expect(results[0].isFinal, isTrue);
      expect(results[0].isEmpty, isFalse);
      expect(results[0].alternatives.map((a) => a.transcript).toList(), [
        'hello',
        'hallo',
      ]);
      expect(results[0].alternatives[1].confidence, 0.8);
      expect(errors, isEmpty);
      expect(service.isListening, isFalse);
    });

    test('pide escucha online con los parámetros del plan', () async {
      await startListening();

      expect(capturedOptions, isNotNull);
      expect(capturedOptions!.localeId, 'en-US');
      // Online: no se pide `onDevice` (default del plugin = false).
      expect(capturedOptions!.onDevice, isFalse);
      expect(capturedOptions!.listenMode, stt.ListenMode.confirmation);
      expect(capturedOptions!.partialResults, isFalse);
      expect(capturedOptions!.listenFor, const Duration(seconds: 12));
      // FIX-VOZ-001: pauseFor 4 s (era 2 s).
      expect(capturedOptions!.pauseFor, const Duration(seconds: 4));
    });

    test('sin inicializar: error unavailable, no llama al plugin', () async {
      when(() => plugin.isAvailable).thenReturn(false);

      await service.listen(onResult: results.add, onError: errors.add);

      expect(errors, hasLength(1));
      expect(errors[0].kind, SpeechErrorKind.unavailable);
      expect(results, isEmpty);
      verifyNever(
        () => plugin.listen(
          onResult: any(named: 'onResult'),
          listenOptions: any(named: 'listenOptions'),
        ),
      );
    });

    test('excepción al escuchar → error unknown, no lanza', () async {
      when(
        () => plugin.listen(
          onResult: any(named: 'onResult'),
          listenOptions: any(named: 'listenOptions'),
        ),
      ).thenThrow(Exception('listen boom'));
      await service.initialize();

      await service.listen(onResult: results.add, onError: errors.add);

      expect(errors, hasLength(1));
      expect(errors[0].kind, SpeechErrorKind.unknown);
      expect(service.isListening, isFalse);
    });

    test('status done cierra la escucha', () async {
      await startListening();
      expect(service.isListening, isTrue);

      capturedOnStatus!('done');

      expect(service.isListening, isFalse);
    });
  });

  group('parada manual / stop / cancel (F1-T15)', () {
    test('segundo listen() = parada manual sin error', () async {
      await startListening();
      expect(service.isListening, isTrue);

      await service.listen(onResult: results.add, onError: errors.add);

      verify(() => plugin.stop()).called(1);
      expect(errors, isEmpty);
      expect(results, isEmpty);
      expect(service.isListening, isFalse);
    });

    test('stop() delega al plugin', () async {
      await startListening();

      await service.stop();

      verify(() => plugin.stop()).called(1);
      expect(service.isListening, isFalse);
    });

    test('cancel() delega al plugin', () async {
      await startListening();

      await service.cancel();

      verify(() => plugin.cancel()).called(1);
      expect(service.isListening, isFalse);
    });

    test('stop() sin escucha no hace nada', () async {
      await service.stop();

      verifyNever(() => plugin.stop());
    });

    test('parada manual traga el error tardío del plugin', () async {
      await startListening();
      await service.stop();

      capturedOnError!(stt.SpeechRecognitionError('error_no_match', false));

      expect(errors, isEmpty);
    });

    test('stop() con voz entrega el resultado final', () async {
      await startListening();
      await service.stop();

      capturedOnResult!(
        finalResult([stt.SpeechRecognitionWords('hello', null, 0.9)]),
      );

      expect(results, hasLength(1));
      expect(results[0].transcript, 'hello');
      expect(errors, isEmpty);
    });
  });

  group('errores distinguibles (F1-T15)', () {
    test('error_no_match → noSpeech', () async {
      await startListening();

      capturedOnError!(stt.SpeechRecognitionError('error_no_match', false));

      expect(errors, hasLength(1));
      expect(errors[0].kind, SpeechErrorKind.noSpeech);
      expect(errors[0].message, 'error_no_match');
      expect(service.isListening, isFalse);
    });

    test('error_speech_timeout → noSpeech', () async {
      await startListening();

      capturedOnError!(
        stt.SpeechRecognitionError('error_speech_timeout', false),
      );

      expect(errors.single.kind, SpeechErrorKind.noSpeech);
    });

    test('resultado final vacío → noSpeech', () async {
      await startListening();

      capturedOnResult!(finalResult([]));

      expect(results, isEmpty);
      expect(errors.single.kind, SpeechErrorKind.noSpeech);
    });

    test('error_permission → permissionDenied', () async {
      await startListening();

      capturedOnError!(stt.SpeechRecognitionError('error_permission', true));

      expect(errors.single.kind, SpeechErrorKind.permissionDenied);
    });

    test('error_network → network', () async {
      await startListening();

      capturedOnError!(stt.SpeechRecognitionError('error_network', false));

      expect(errors.single.kind, SpeechErrorKind.network);
    });

    test('error_busy → busy', () async {
      await startListening();

      capturedOnError!(stt.SpeechRecognitionError('error_busy', false));

      expect(errors.single.kind, SpeechErrorKind.busy);
    });

    test('error_language_unavailable → unavailable', () async {
      await startListening();

      capturedOnError!(
        stt.SpeechRecognitionError('error_language_unavailable', true),
      );

      expect(errors.single.kind, SpeechErrorKind.unavailable);
    });

    test('error desconocido → unknown', () async {
      await startListening();

      capturedOnError!(stt.SpeechRecognitionError('error_unknown (99)', false));

      expect(errors.single.kind, SpeechErrorKind.unknown);
    });
  });

  group('locales', () {
    test('mapea LocaleName a SpeechLocale', () async {
      final locales = await service.locales();

      expect(locales, hasLength(1));
      expect(locales[0].localeId, 'en-US');
      expect(locales[0].name, 'English (United States)');
    });

    test('excepción del plugin → lista vacía', () async {
      when(() => plugin.locales()).thenThrow(Exception('locales boom'));

      expect(await service.locales(), isEmpty);
    });
  });
}
