// Tests del codec TK0/TK1 (F2-T26) y vectores cruzados Dart↔node
// (T-COMP-09). Nunca Firebase real.
//
// Fixtures en `testdata/` (generados 2026-12-01):
// - `tk1_state.json`: estado de ejemplo (1703 bytes).
// - `tk1_node_vector.txt`: TK1 generado con node (`zlib.deflateRawSync`
//   + base64url, 1079 caracteres). Verificado: Dart lo decodifica.
// - `tk1_dart_vector.txt`: TK1 generado con este codec (653 caracteres,
//   `settings: {}` por `packProgress`). Verificado: node lo infla con
//   `zlib.inflateRawSync` y es igual al estado con `settings: {}`.
// La comparación numérica es tolerante a int/double: `sanitizeState`
// (como `clampNum` en JS) convierte los enteros en `double`; en JSON
// son el mismo número.

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tukispeak/core/sync/cloud_codec.dart';
import 'package:tukispeak/features/progress/domain/user_progress.dart';

/// Igualdad numérica tolerante a int/double (JSON: 2 == 2.0).
bool _numEqual(dynamic a, dynamic b) {
  if (a is num && b is num) return a == b;
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final key in a.keys) {
      if (!b.containsKey(key) || !_numEqual(a[key], b[key])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_numEqual(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}

void main() {
  group('numHash (FNV-1a, src/chat.js:1274)', () {
    test('vectores verificados contra node', () {
      expect(numHash(''), 2166136261);
      expect(numHash('tuki'), 1882871142);
      expect(numHash('a'), 3826002220);
      expect(numHash('hello'), 1335831723);
    });
  });

  group('F2-T26 TK0/TK1 round-trip', () {
    test('TK1: encode → decode conserva el estado (salvo settings)', () {
      final original = UserProgress(
        xp: 123,
        coins: 77,
        streak: 4,
        lastDay: '2026-11-30',
        done: <String, dynamic>{
          'novice-greetings': <String, dynamic>{
            'times': 2,
            'best': 88,
            'last': 1796000000000,
          },
        },
        deck: <String, dynamic>{
          'w:hello': <String, dynamic>{
            'en': 'hello',
            'es': 'hola',
            'ef': 2.5,
            'int': 1,
            'reps': 1,
            'due': 1796000000000,
            'lapses': 0,
          },
        },
        settings: <String, dynamic>{'theme': 'dark', 'goal': 30},
      );
      final packed = encodeState(original.toJson());
      expect(packed.enc, 'TK1');
      expect(packed.n, greaterThan(0));
      expect(packed.z.length, lessThan(cloudMaxChars));
      final restored = UserProgress.fromJson(
        decodeState(packed.enc + packed.z),
      );
      expect(restored.xp, 123);
      expect(restored.coins, 77);
      expect(restored.streak, 4);
      expect(restored.lastDay, '2026-11-30');
      expect(restored.done['novice-greetings']['times'], 2);
      expect(restored.deck['w:hello']['en'], 'hello');
      // `packProgress`: el blob lleva `settings: {}`; los ajustes
      // viajan en `data/settings`, no en el blob: al parsear quedan
      // los valores por defecto (no los del estado original).
      expect(restored.settings['theme'], 'auto');
      expect(restored.settings['goal'], 20);
    });

    test('TK0: un JSON plano con base64url decodifica', () {
      final state = <String, dynamic>{
        'v': 2,
        'xp': 5,
        'settings': <String, dynamic>{},
      };
      final body = base64Url
          .encode(utf8.encode(jsonEncode(state)))
          .replaceAll('=', '');
      final decoded = decodeState('TK0$body');
      expect(decoded['xp'], 5);
      expect(decoded['v'], 2);
    });

    test('código con tag inválido o caracteres malos: error explícito', () {
      expect(
        () => decodeState('TK2abcd'),
        throwsA(
          isA<CloudCodecException>().having(
            (e) => e.message,
            'message',
            contains('TK1 o TK0'),
          ),
        ),
      );
      expect(
        () => decodeState('TK1ab+cd/ef'),
        throwsA(isA<CloudCodecException>()),
      );
      expect(() => decodeState(''), throwsA(isA<CloudCodecException>()));
    });

    test('blob dañado o sin progreso válido: error explícito', () {
      final body = base64Url
          .encode(utf8.encode('esto no es json'))
          .replaceAll('=', '');
      expect(
        () => decodeState('TK0$body'),
        throwsA(isA<CloudCodecException>()),
      );
      final noSettings = base64Url
          .encode(utf8.encode(jsonEncode(<String, dynamic>{'v': 2})))
          .replaceAll('=', '');
      expect(
        () => decodeState('TK0$noSettings'),
        throwsA(
          isA<CloudCodecException>().having(
            (e) => e.message,
            'message',
            contains('no contiene un progreso válido'),
          ),
        ),
      );
    });

    test('blob > CLOUD_MAX: error explícito, sin subida parcial', () {
      // Datos pseudoaleatorios (incompresibles salvo Huffman ~0.81):
      // 1 200 000 caracteres → ~970 KB deflate → ~1.3 M base64url,
      // por encima de los 950 000 caracteres de CLOUD_MAX.
      final random = Random(42);
      final big = String.fromCharCodes(
        List<int>.generate(1200000, (_) => 33 + random.nextInt(90)),
      );
      expect(
        () => encodeState(<String, dynamic>{
          'v': 2,
          'xp': 1,
          'settings': <String, dynamic>{},
          'campoGrande': big,
        }),
        throwsA(isA<CloudBlobTooLargeException>()),
      );
    });
  });

  group('T-COMP-09 vectores TK1 cruzados Dart↔node', () {
    late Map<String, dynamic> state;
    late String nodeVector;
    late String dartVector;

    setUpAll(() {
      state = jsonDecode(
        File('test/core/sync/testdata/tk1_state.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      nodeVector = File('test/core/sync/testdata/tk1_node_vector.txt')
          .readAsStringSync()
          .trim();
      dartVector = File('test/core/sync/testdata/tk1_dart_vector.txt')
          .readAsStringSync()
          .trim();
    });

    test('Dart decodifica el TK1 generado por node', () {
      expect(nodeVector.startsWith('TK1'), isTrue);
      final decoded = decodeState(nodeVector);
      expect(_numEqual(decoded['xp'], state['xp']), isTrue);
      expect(_numEqual(decoded['coins'], state['coins']), isTrue);
      expect(_numEqual(decoded['deck'], state['deck']), isTrue);
      expect(_numEqual(decoded['done'], state['done']), isTrue);
      expect(_numEqual(decoded['badges'], state['badges']), isTrue);
      // El vector node lleva los ajustes completos (no pasó por
      // `packProgress`); el codec los conserva sanitizados.
      expect(decoded['settings']['theme'], 'auto');
    });

    test('Dart decodifica el TK1 generado por Dart (fixture)', () {
      expect(dartVector.startsWith('TK1'), isTrue);
      final decoded = decodeState(dartVector);
      expect(_numEqual(decoded['xp'], state['xp']), isTrue);
      expect(_numEqual(decoded['deck'], state['deck']), isTrue);
      // El vector Dart pasó por `packProgress`: `settings: {}`.
      expect(decoded['settings'], isEmpty);
    });

    test('Dart codifica el estado de ejemplo igual que el fixture', () {
      // Determinista para este SDK: si el zlib de Dart cambia, el
      // fixture se regenera y se re-verifica con node (ver cabecera).
      final packed = encodeState(state);
      expect(packed.enc, 'TK1');
      expect(packed.enc + packed.z, dartVector);
      expect(packed.n, 993);
    });
  });
}
