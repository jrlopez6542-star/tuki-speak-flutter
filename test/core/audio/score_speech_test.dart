// Tests del port puro de `scoreSpeech` (F1-T04, F1-T05, F1-T06).
//
// Sin Flutter ni micrófono: solo `score_speech.dart` contra los casos
// de la PWA (`src/utils.js:75-88`). Los valores esperados se calculan
// a mano desde el algoritmo (ver comentarios); si un valor cambia, el
// port diverge del JS y hay que corregirlo, no el test.

import 'package:flutter_test/flutter_test.dart';
import 'package:tukispeak/core/audio/score_speech.dart';

const _high = SpeechAlternative(transcript: 'hello', confidence: 0.9);

void main() {
  group('scoreSpeech (F1-T04)', () {
    test('idéntico = 100, verde, aprueba', () {
      final result = scoreSpeech('hello', [
        const SpeechAlternative(transcript: 'hello', confidence: 0.9),
      ]);

      expect(result.pct, 100);
      expect(result.pass, isTrue);
      expect(result.heard, 'hello');
      expect(result.confidence, 0.9);
      expect(result.words, hasLength(1));
      expect(result.words[0].token, 'hello');
      expect(result.words[0].score, 1);
      expect(result.words[0].color, WordColor.green);
      expect(result.words[0].heard, 'hello');
    });

    test('una palabra fallada: 60, roja, no aprueba', () {
      // morning vs evening: lev 3, charSim 1-3/7 ≈ 0.57 → simScore 0.2.
      // media [1, 0.2] = 0.6, sin extras, confianza 0.9 → factor 1.0.
      final result = scoreSpeech('good morning', [
        const SpeechAlternative(transcript: 'good evening', confidence: 0.9),
      ]);

      expect(result.pct, 60);
      expect(result.pass, isFalse);
      expect(result.words[0].score, 1);
      expect(result.words[0].color, WordColor.green);
      expect(result.words[1].token, 'morning');
      expect(result.words[1].score, 0.2);
      expect(result.words[1].color, WordColor.red);
      expect(result.words[1].heard, 'evening');
    });

    test('alternativa secundaria rescata a 0.75 (F1-T04)', () {
      // Top 'hallo': charSim 0.8 → 0.6; segunda 'hello' = 1 → sube a 0.75.
      // Media 0.75, confianza 0.9 → factor 1.0 → 75, aprueba.
      final result = scoreSpeech('hello', [
        const SpeechAlternative(transcript: 'hallo', confidence: 0.9),
        const SpeechAlternative(transcript: 'hello', confidence: 0.8),
      ]);

      expect(result.pct, 75);
      expect(result.pass, isTrue);
      expect(result.words[0].score, 0.75);
      expect(result.words[0].color, WordColor.yellow);
      expect(result.words[0].heard, 'hallo');
    });

    test('palabras extra penalizan con tope 0.15 (F1-T04)', () {
      final threeExtra = scoreSpeech('hi', [
        const SpeechAlternative(
          transcript: 'hi there you friend',
          confidence: 0.9,
        ),
      ]);
      // 3 extras × 0.05 = 0.15 → 1 - 0.15 = 0.85.
      expect(threeExtra.pct, 85);

      final tenExtra = scoreSpeech('hi', [
        const SpeechAlternative(
          transcript: 'hi a b c d e f g h i j',
          confidence: 0.9,
        ),
      ]);
      // 10 extras × 0.05 = 0.5, con tope 0.15 → también 85.
      expect(tenExtra.pct, 85);
    });

    test('confianza baja escala el total (F1-T04)', () {
      // Factor 0.75 + 0.25 × (0.45 / 0.9) = 0.875 → 88.
      final result = scoreSpeech('hello', [
        const SpeechAlternative(transcript: 'hello', confidence: 0.45),
      ]);

      expect(result.pct, 88);
      expect(result.pass, isTrue);
    });

    test('confianza 0 no descuenta (como en el JS: conf > 0)', () {
      final result = scoreSpeech('hello', [
        const SpeechAlternative(transcript: 'hello', confidence: 0),
      ]);

      expect(result.pct, 100);
    });

    test('palabra parecida: amarilla, lo oído queda registrado', () {
      // 'hallo': charSim 0.8 → 0.6 → 60.
      final result = scoreSpeech('hello', [
        const SpeechAlternative(transcript: 'hallo', confidence: 0.9),
      ]);

      expect(result.pct, 60);
      expect(result.words[0].score, 0.6);
      expect(result.words[0].color, WordColor.yellow);
      expect(result.words[0].heard, 'hallo');
    });

    test('puntuación y contracciones no penalizan', () {
      final punctuation = scoreSpeech('Hello, good morning!', [
        const SpeechAlternative(
          transcript: 'hello good morning',
          confidence: 0.9,
        ),
      ]);
      expect(punctuation.pct, 100);
      expect(punctuation.words[0].token, 'Hello,');
      expect(punctuation.words[2].token, 'morning!');

      // "I'm" → [i, am]: el reconocedor que oye "i am" acierta.
      final contraction = scoreSpeech("I'm happy", [
        const SpeechAlternative(transcript: 'i am happy', confidence: 0.9),
      ]);
      expect(contraction.pct, 100);
      expect(contraction.words[0].token, "I'm");
    });

    test('números a palabras: "3" = "three"', () {
      final result = scoreSpeech('see you at 3', [
        const SpeechAlternative(
          transcript: 'see you at three',
          confidence: 0.9,
        ),
      ]);

      expect(result.pct, 100);
    });

    test('guion parte la palabra pero conserva el token', () {
      final result = scoreSpeech('good-morning', [
        const SpeechAlternative(transcript: 'good morning', confidence: 0.9),
      ]);

      expect(result.pct, 100);
      expect(result.words, hasLength(1));
      expect(result.words[0].token, 'good-morning');
    });

    test('sin alternativas: 0, sin intento puntuable', () {
      final result = scoreSpeech('hello', []);

      expect(result.pct, 0);
      expect(result.pass, isFalse);
      expect(result.heard, '');
      expect(result.confidence, -1);
      expect(result.words[0].score, 0);
      expect(result.words[0].color, WordColor.red);
    });

    test('objetivo vacío: 0', () {
      expect(scoreSpeech('', [_high]).pct, 0);
    });
  });

  group('confianza -1 (F1-T05)', () {
    test('sin rating de confianza el factor es 1.0', () {
      final result = scoreSpeech('hello', [
        const SpeechAlternative(transcript: 'hello', confidence: -1),
      ]);

      expect(result.pct, 100);
      expect(result.confidence, -1);
    });

    test('confianza -1 tampoco descuenta un fallo parcial', () {
      // Media [1, 0.2] = 0.6 sin descuento → 60 (igual que con 0.9).
      final result = scoreSpeech('good morning', [
        const SpeechAlternative(transcript: 'good evening', confidence: -1),
      ]);

      expect(result.pct, 60);
    });
  });

  group('umbral 75 (F1-T06)', () {
    test('74 no aprueba, 75 aprueba', () {
      const words = [
        WordScore(
          token: 'hello',
          score: 1,
          color: WordColor.green,
          heard: 'hello',
        ),
      ];
      expect(
        const SpeechScore(
          pct: 74,
          words: words,
          heard: 'hello',
          confidence: 0.9,
          alternatives: [_high],
        ).pass,
        isFalse,
      );
      expect(
        const SpeechScore(
          pct: 75,
          words: words,
          heard: 'hello',
          confidence: 0.9,
          alternatives: [_high],
        ).pass,
        isTrue,
      );
    });

    test('74 real no aprueba: fallo parcial con confianza 0.63', () {
      // morning vs mourning: charSim 0.875 → 0.6; media [1, 0.6] = 0.8.
      // Factor 0.75 + 0.25 × (0.63 / 0.9) = 0.925 → 0.8 × 0.925 = 0.74.
      final result = scoreSpeech('good morning', [
        const SpeechAlternative(transcript: 'good mourning', confidence: 0.63),
      ]);

      expect(result.pct, 74);
      expect(result.pass, isFalse);
    });
  });

  group('simScore y colorOf: bordes', () {
    test('simScore: 1 → 1, 0.8 → 0.6, 0.79 → 0.2, 0 → 0', () {
      expect(simScore(1), 1);
      expect(simScore(0.8), 0.6);
      expect(simScore(0.79), 0.2);
      expect(simScore(0), 0);
    });

    test('colorOf: 0.85 verde, 0.84 amarillo, 0.4 amarillo, 0.39 rojo', () {
      expect(colorOf(1), WordColor.green);
      expect(colorOf(0.85), WordColor.green);
      expect(colorOf(0.84), WordColor.yellow);
      expect(colorOf(0.4), WordColor.yellow);
      expect(colorOf(0.39), WordColor.red);
      expect(colorOf(0), WordColor.red);
    });
  });
}
