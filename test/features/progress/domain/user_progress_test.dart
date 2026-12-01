// Tests de UserProgress: espejo de S, round-trip JSON, preservación de
// campos desconocidos (R-F0-18) y settings sin claves secretas.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tukispeak/features/progress/domain/user_progress.dart';

void main() {
  test('fresh(): valores por defecto de freshState()', () {
    final p = UserProgress.fresh();
    expect(p.v, 2);
    expect(p.xp, 0);
    expect(p.coins, 50);
    expect(p.hearts, 5);
    expect(p.streak, 0);
    expect(p.bestStreak, 0);
    expect(p.freezes, 0);
    expect(p.lastDay, isNull);
    expect(p.placement, isNull);
    expect(p.done, isEmpty);
    expect(p.deck, isEmpty);
    expect(p.settings['threshold'], 75);
    expect(p.settings['goal'], 20);
    expect(p.settings['rate'], 0.9);
    expect(p.chests['dailyClaimed'], isNull);
    expect(p.tukiSkin['plumage'], 'classic');
    expect(p.tc['sessions'], 0);
    expect(p.pd['best'], 0);
    expect(p.heartTs, greaterThan(0));
    expect(p.mt, greaterThan(0));
  });

  test('settings por defecto no contiene claves secretas', () {
    final p = UserProgress.fresh();
    for (final key in secretSettingKeys) {
      expect(p.settings.containsKey(key), isFalse, reason: key);
    }
  });

  test('round-trip fromJson → toJson conserva los valores', () {
    final original = UserProgress(
      xp: 123,
      coins: 77,
      streak: 4,
      bestStreak: 9,
      lastDay: '2026-11-16',
      placement: <String, dynamic>{'date': '2026-11-16', 'start': 2},
      done: <String, dynamic>{
        'novice-greetings': <String, dynamic>{
          'times': 2,
          'best': 88,
          'last': 123456,
        },
      },
      deck: <String, dynamic>{
        'w:hello': <String, dynamic>{
          'en': 'hello',
          'es': 'hola',
          'ef': 2.5,
          'int': 1,
          'reps': 1,
          'due': 999,
          'lapses': 0,
        },
      },
      badges: <String, dynamic>{'first': 123456},
      settings: <String, dynamic>{'theme': 'dark', 'goal': 30},
    );
    final json =
        jsonDecode(jsonEncode(original.toJson())) as Map<String, dynamic>;
    final restored = UserProgress.fromJson(json);
    expect(restored.xp, 123);
    expect(restored.coins, 77);
    expect(restored.streak, 4);
    expect(restored.bestStreak, 9);
    expect(restored.lastDay, '2026-11-16');
    expect(restored.placement, <String, dynamic>{
      'date': '2026-11-16',
      'start': 2,
    });
    expect(restored.done['novice-greetings']['times'], 2);
    expect(restored.deck['w:hello']['ef'], 2.5);
    expect(restored.badges['first'], 123456);
    expect(restored.settings['theme'], 'dark');
    expect(restored.settings['goal'], 30);
  });

  test('campos desconocidos se preservan opacos y se re-emiten', () {
    final p = UserProgress.fromJson(<String, dynamic>{
      'xp': 10,
      'campoFuturo': <String, dynamic>{'x': 1},
      'otroCampo': 'valor',
    });
    expect(p.xp, 10);
    expect(p.unknownFields['campoFuturo'], <String, dynamic>{'x': 1});
    expect(p.unknownFields['otroCampo'], 'valor');
    final json = p.toJson();
    expect(json['campoFuturo'], <String, dynamic>{'x': 1});
    expect(json['otroCampo'], 'valor');
    final again = UserProgress.fromJson(
      jsonDecode(jsonEncode(json)) as Map<String, dynamic>,
    );
    expect(again.unknownFields['campoFuturo'], <String, dynamic>{'x': 1});
  });

  test('settings: las claves secretas se eliminan al parsear y al emitir', () {
    final p = UserProgress.fromJson(<String, dynamic>{
      'settings': <String, dynamic>{
        'theme': 'dark',
        'geminiKey': 'SECRETO-1',
        'openaiKey': 'SECRETO-2',
        'azureKey': 'SECRETO-3',
      },
    });
    for (final key in secretSettingKeys) {
      expect(p.settings.containsKey(key), isFalse, reason: key);
    }
    expect(p.settings['theme'], 'dark');
    final json = p.toJson();
    final settings = json['settings'] as Map<String, dynamic>;
    for (final key in secretSettingKeys) {
      expect(settings.containsKey(key), isFalse, reason: key);
    }
  });

  test(
    'F2-T30 (H01-09 resuelto): azureRegion SE PRESERVA en fromJson/toJson',
    () {
      // `azureRegion` NO es clave secreta (`SECRET_KEYS`, main.js:2283,
      // son solo geminiKey/openaiKey/azureKey): solo se excluye del
      // documento `data/settings` en la nube (ver `settingsForCloud`).
      // En local se conserva al parsear y al serializar.
      final p = UserProgress.fromJson(<String, dynamic>{
        'settings': <String, dynamic>{'theme': 'dark', 'azureRegion': 'eastus'},
      });
      expect(p.settings['azureRegion'], 'eastus');
      final json = p.toJson();
      final settings = json['settings'] as Map<String, dynamic>;
      expect(settings['azureRegion'], 'eastus');
      expect(secretSettingKeys, <String>['geminiKey', 'openaiKey', 'azureKey']);
    },
  );

  test('settings parciales se funden sobre los valores por defecto', () {
    final p = UserProgress.fromJson(<String, dynamic>{
      'settings': <String, dynamic>{'theme': 'dark'},
    });
    expect(p.settings['theme'], 'dark');
    expect(p.settings['goal'], 20);
    expect(p.settings['threshold'], 75);
  });

  test('fromJson con JSON vacío usa todos los valores por defecto', () {
    final p = UserProgress.fromJson(<String, dynamic>{});
    expect(p.v, 2);
    expect(p.coins, 50);
    expect(p.hearts, 5);
    expect(p.done, isEmpty);
    expect(p.settings['goal'], 20);
  });

  test('placement "skipped" hace round-trip', () {
    final p = UserProgress.fromJson(<String, dynamic>{'placement': 'skipped'});
    expect(p.placement, 'skipped');
    expect(p.toJson()['placement'], 'skipped');
  });
}
