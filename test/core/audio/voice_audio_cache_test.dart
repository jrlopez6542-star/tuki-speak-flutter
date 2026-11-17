// Tests de `VoiceAudioCacheImpl` (F1-4b) con el TTS falseado (mocktail)
// y un reproductor falso.
//
// Sin plataforma ni audio real: el `synthesizeToFile` falseado escribe
// bytes ficticios en la ruta pedida y dispara el handler de
// finalización que la implementación registra en `setCompletionHandler`
// (o el de error, según el test). El directorio de caché es un
// temporal real del sistema, inyectado por constructor.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:mocktail/mocktail.dart';
import 'package:tukispeak/core/audio/voice_audio_cache.dart';
import 'package:tukispeak/core/audio/voice_audio_cache_impl.dart';

class MockFlutterTts extends Mock implements FlutterTts {}

/// Reproductor falso: registra qué archivos se le piden.
class FakeAudioFilePlayer implements AudioFilePlayer {
  final played = <String>[];
  int stopCalls = 0;

  @override
  Future<void> playFile(String path) async {
    played.add(path);
  }

  @override
  Future<void> stop() async {
    stopCalls++;
  }
}

void _noopCompletion() {}

void _noopError(dynamic _) {}

void main() {
  setUpAll(() {
    registerFallbackValue(_noopCompletion);
    registerFallbackValue(_noopError);
  });

  late MockFlutterTts tts;
  late FakeAudioFilePlayer player;
  late Directory tempDir;
  late VoiceAudioCacheImpl cache;
  void Function()? capturedCompletion;
  ErrorHandler? capturedError;

  /// Falsea `synthesizeToFile`: escribe bytes en la ruta pedida y
  /// dispara finalización (o error si [succeed] es false).
  void stubSynthesize({bool succeed = true}) {
    when(() => tts.synthesizeToFile(any(), any(), any()))
        .thenAnswer((invocation) async {
          final path = invocation.positionalArguments[1] as String;
          await File(path).writeAsBytes(const [0, 1, 2, 3]);
          if (succeed) {
            capturedCompletion?.call();
          } else {
            capturedError?.call('synth boom');
          }
          return 1;
        });
  }

  setUp(() {
    tts = MockFlutterTts();
    player = FakeAudioFilePlayer();
    tempDir = Directory.systemTemp.createTempSync('tts-cache-test');
    capturedCompletion = null;
    capturedError = null;
    when(() => tts.setLanguage(any())).thenAnswer((_) async => 1);
    when(() => tts.setSpeechRate(any())).thenAnswer((_) async => 1);
    when(() => tts.setCompletionHandler(any())).thenAnswer((invocation) {
      capturedCompletion = invocation.positionalArguments[0] as void Function();
    });
    when(() => tts.setErrorHandler(any())).thenAnswer((invocation) {
      capturedError = invocation.positionalArguments[0] as ErrorHandler;
    });
    when(() => tts.speak(any())).thenAnswer((_) async => 1);
    when(() => tts.stop()).thenAnswer((_) async => 1);
    stubSynthesize();
    cache = VoiceAudioCacheImpl(
      tts: tts,
      player: player,
      cacheDirectory: () async => tempDir,
    );
  });

  tearDown(() {
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  File cachedFile(
    String text, {
    String language = 'en-US',
    double rate = 0.9,
  }) => File(
    '${tempDir.path}/${voiceCacheFileName(text, language: language, rate: rate)}',
  );

  group('voiceCacheFileName (clave texto+voz+rate)', () {
    test('mismo texto+voz+rate → mismo nombre; termina en .wav', () {
      final a = voiceCacheFileName('good morning');
      final b = voiceCacheFileName('good morning');
      expect(a, b);
      expect(a, endsWith('.wav'));
      // SHA-256 hex (64) + '.wav'.
      expect(a, hasLength(68));
    });

    test('textos distintos → nombres distintos', () {
      expect(
        voiceCacheFileName('good morning'),
        isNot(voiceCacheFileName('good evening')),
      );
    });

    test('misma frase, voz distinta → nombre distinto', () {
      expect(
        voiceCacheFileName('good morning'),
        isNot(voiceCacheFileName('good morning', language: 'es-ES')),
      );
    });

    test('misma frase, rate distinto → nombre distinto', () {
      expect(
        voiceCacheFileName('good morning'),
        // FIX-VOZ-001 (cierre): la lenta real de la app es 0.54.
        isNot(voiceCacheFileName('good morning', rate: 0.54)),
      );
    });
  });

  group('speak (hit / miss)', () {
    test(
      'primer uso: sintetiza con ruta absoluta, guarda y reproduce',
      () async {
        await cache.speak('good morning');

        final file = cachedFile('good morning');
        expect(file.existsSync(), isTrue);
        expect(player.played, [file.path]);
        verify(() => tts.synthesizeToFile('good morning', file.path, true))
            .called(1);
        verify(() => tts.setLanguage('en-US')).called(1);
        // FIX-VOZ-001: escala PWA 0.9 → 0.45 al plugin (×2 en Android).
        verify(() => tts.setSpeechRate(0.45)).called(1);
      },
    );

    test('segundo uso del mismo texto: reutiliza sin sintetizar', () async {
      await cache.speak('good morning');
      await cache.speak('good morning');

      verify(() => tts.synthesizeToFile(any(), any(), any())).called(1);
      expect(player.played, hasLength(2));
      expect(player.played[0], player.played[1]);
    });

    test('textos distintos: archivos distintos, dos síntesis', () async {
      await cache.speak('good morning');
      await cache.speak('good evening');

      verify(() => tts.synthesizeToFile(any(), any(), any())).called(2);
      expect(player.played, hasLength(2));
      expect(player.played[0], isNot(player.played[1]));
    });

    test('misma frase, voz o rate distintos: archivos distintos', () async {
      await cache.speak('good morning');
      await cache.speak('good morning', language: 'es-ES');
      // FIX-VOZ-001 (cierre): la lenta real de la app es 0.54.
      await cache.speak('good morning', rate: 0.54);

      verify(() => tts.synthesizeToFile(any(), any(), any())).called(3);
      expect(player.played.toSet(), hasLength(3));
    });

    test('crea el directorio de caché si no existe', () async {
      final missing = Directory('${tempDir.path}/nuevo');

      await VoiceAudioCacheImpl(
        tts: tts,
        player: player,
        cacheDirectory: () async => missing,
      ).speak('hello');

      expect(missing.existsSync(), isTrue);
      expect(player.played, hasLength(1));
    });
  });

  group('fallo de síntesis → habla en vivo', () {
    test('error del plugin: sin archivo, sin reproducción', () async {
      stubSynthesize(succeed: false);

      await cache.speak('good morning');

      verify(() => tts.speak('good morning')).called(1);
      // FIX-VOZ-001: el habla en vivo del fallback también aplica
      // idioma y rate convertido (0.45); se llama 2 veces en total
      // (intento de síntesis + fallback).
      verify(() => tts.setSpeechRate(0.45)).called(2);
      expect(player.played, isEmpty);
      expect(cachedFile('good morning').existsSync(), isFalse);
    });

    test('síntesis sin finalización: timeout y habla en vivo', () async {
      when(() => tts.synthesizeToFile(any(), any(), any()))
          .thenAnswer((_) async => 1);
      final fastCache = VoiceAudioCacheImpl(
        tts: tts,
        player: player,
        cacheDirectory: () async => tempDir,
        synthTimeout: const Duration(milliseconds: 50),
      );

      await fastCache.speak('good morning');

      verify(() => tts.speak('good morning')).called(1);
      expect(player.played, isEmpty);
      expect(cachedFile('good morning').existsSync(), isFalse);
    });

    test(
      'archivo vacío tras sintetizar: se descarta y habla en vivo',
      () async {
        when(() => tts.synthesizeToFile(any(), any(), any()))
            .thenAnswer((invocation) async {
              final path = invocation.positionalArguments[1] as String;
              await File(path).writeAsBytes(const []);
              capturedCompletion?.call();
              return 1;
            });

        await cache.speak('good morning');

        verify(() => tts.speak('good morning')).called(1);
        expect(player.played, isEmpty);
        expect(cachedFile('good morning').existsSync(), isFalse);
      },
    );

    test('excepción al sintetizar: habla en vivo, sin archivo', () async {
      when(() => tts.synthesizeToFile(any(), any(), any()))
          .thenThrow(Exception('synth boom'));

      await cache.speak('good morning');

      verify(() => tts.speak('good morning')).called(1);
      expect(player.played, isEmpty);
      expect(cachedFile('good morning').existsSync(), isFalse);
    });
  });

  test('stop() detiene reproductor y TTS', () async {
    await cache.stop();

    expect(player.stopCalls, 1);
    verify(() => tts.stop()).called(1);
  });
}
