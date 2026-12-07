// Tests de la regla por campo F2-D-08 (F2-T12 reescrito) y casos
// dorados de fusión (T-COMP-08).
//
// F2-T12 (reescrito, cambio de contrato D-05 APROBADO 2026-11-24): la
// PWA deja `coins`/`unitsDone`/`stories`/`radio`/`chests`/`quests`/
// `tukiSkin`/`chatProfile`/`placementFree`/`v` como estén en el lado
// local (`main.js:2302-2328` no los toca); Flutter aplica DESPUÉS de
// `mergeStates` la regla por campo de F2-D-08. La capa base
// (`mergeStateMaps`) SIGUE dejándolos en local — eso se afirma en
// `merge_states_test.dart` («capa base») y aquí se afirma la regla
// por campo que corre encima (`mergeStatesWithFieldRules`).
//
// T-COMP-08: `mergeStates` de F2 produce el mismo resultado que la PWA
// para un par local/remoto dado (vidas por `heartTs`, `plans` locales
// que sobreviven, `placement` objeto remoto → `null`, `coins` locales
// que mandan — AHORA con la regla por campo: `coins` = máx., cambio
// documentado, no silencio).

import 'package:flutter_test/flutter_test.dart';
import 'package:tukispeak/core/sync/field_merge.dart';
import 'package:tukispeak/features/progress/domain/merge_states.dart'
    show mergeStateMaps;

void main() {
  group('F2-T12 reescrito: regla por campo (F2-D-08)', () {
    test('coins = máx. de ambos lados, en ambos órdenes', () {
      final local = <String, dynamic>{'coins': 50};
      final remote = <String, dynamic>{'coins': 999};
      expect(mergeStatesWithFieldRules(local, remote)['coins'], 999);
      expect(mergeStatesWithFieldRules(remote, local)['coins'], 999);
      expect(
        mergeStatesWithFieldRules(local, <String, dynamic>{
          'coins': 10,
        })['coins'],
        50,
      );
    });

    test('unitsDone = unión por unidad, fecha más antigua', () {
      final merged = mergeStatesWithFieldRules(
        <String, dynamic>{
          'unitsDone': <String, dynamic>{'u0': 222, 'u1': 100},
        },
        <String, dynamic>{
          'unitsDone': <String, dynamic>{'u0': 111, 'u2': 300},
        },
      );
      expect(merged['unitsDone'], <String, dynamic>{
        'u0': 111,
        'u1': 100,
        'u2': 300,
      });
    });

    test('stories/radio = unión por id, gana la de t mayor', () {
      final merged = mergeStatesWithFieldRules(
        <String, dynamic>{
          'stories': <String, dynamic>{
            's1': <String, dynamic>{'done': 1, 't': 100},
            's2': <String, dynamic>{'done': 1, 't': 500},
          },
          'radio': <String, dynamic>{},
        },
        <String, dynamic>{
          'stories': <String, dynamic>{
            's1': <String, dynamic>{'done': 1, 't': 200},
            's3': <String, dynamic>{'done': 1, 't': 50},
          },
          'radio': <String, dynamic>{
            'r1': <String, dynamic>{'done': 1, 't': 70},
          },
        },
      );
      expect(merged['stories']['s1']['t'], 200);
      expect(merged['stories']['s2']['t'], 500);
      expect(merged['stories']['s3']['t'], 50);
      expect(merged['radio']['r1']['t'], 70);
    });

    test('stories con t igual: gana el local', () {
      final merged = mergeStatesWithFieldRules(
        <String, dynamic>{
          'stories': <String, dynamic>{
            's1': <String, dynamic>{'done': 1, 'correct': 3, 't': 100},
          },
        },
        <String, dynamic>{
          'stories': <String, dynamic>{
            's1': <String, dynamic>{'done': 1, 'correct': 9, 't': 100},
          },
        },
      );
      expect(merged['stories']['s1']['correct'], 3);
    });

    test('chests/quests = unión por clave, valor máx.', () {
      final merged = mergeStatesWithFieldRules(
        <String, dynamic>{
          'chests': <String, dynamic>{'dailyClaimed': '2026-11-29'},
          'quests': <String, dynamic>{'2026-11-30_q1': 1},
        },
        <String, dynamic>{
          'chests': <String, dynamic>{'dailyClaimed': '2026-11-30'},
          'quests': <String, dynamic>{'2026-11-30_q1': 1, '2026-11-30_q2': 1},
        },
      );
      // `dailyClaimed` es fecha (cadena): máx. lexicográfico = la más
      // reciente.
      expect(merged['chests']['dailyClaimed'], '2026-11-30');
      expect(merged['quests'], <String, dynamic>{
        '2026-11-30_q1': 1,
        '2026-11-30_q2': 1,
      });
    });

    test('tukiSkin/chatProfile/placementFree/v = local documentado', () {
      final merged = mergeStatesWithFieldRules(
        <String, dynamic>{
          'v': 2,
          'tukiSkin': <String, dynamic>{'hat': 'cap'},
          'chatProfile': 'perfil local',
          'placementFree': <String, dynamic>{'level': 'A2'},
        },
        <String, dynamic>{
          'v': 2,
          'tukiSkin': <String, dynamic>{'hat': 'crown'},
          'chatProfile': 'perfil remoto',
          'placementFree': <String, dynamic>{'level': 'B1'},
        },
      );
      expect(merged['tukiSkin'], <String, dynamic>{'hat': 'cap'});
      expect(merged['chatProfile'], 'perfil local');
      expect(merged['placementFree'], <String, dynamic>{'level': 'A2'});
      expect(merged['v'], 2);
    });

    test('claves desconocidas de b se pierden (heredado)', () {
      final merged = mergeStatesWithFieldRules(
        <String, dynamic>{
          'xp': 10,
          'campoFuturo': <String, dynamic>{'x': 1},
        },
        <String, dynamic>{'xp': 20, 'otroFuturo': 2},
      );
      expect(merged['xp'], 20);
      expect(merged['campoFuturo'], <String, dynamic>{'x': 1});
      expect(merged.containsKey('otroFuturo'), isFalse);
    });

    test('la fusión por campo no muta a ni b ni el mergeado', () {
      final local = <String, dynamic>{'coins': 50};
      final remote = <String, dynamic>{'coins': 999};
      final base = mergeStateMaps(local, remote);
      applyFieldRules(local, remote, base);
      expect(local['coins'], 50);
      expect(remote['coins'], 999);
      expect(base['coins'], 50);
    });
  });

  group('T-COMP-08 casos dorados mergeStates', () {
    test('vidas por heartTs: remoto 1♥ con heartTs nuevo gana a 5♥ viejo', () {
      final merged = mergeStatesWithFieldRules(
        <String, dynamic>{'hearts': 5, 'heartTs': 1000},
        <String, dynamic>{'hearts': 1, 'heartTs': 2000},
      );
      expect(merged['hearts'], 1);
      expect(merged['heartTs'], 2000);
    });

    test('vidas por heartTs: local 5♥ con heartTs nuevo sobrevive', () {
      final merged = mergeStatesWithFieldRules(
        <String, dynamic>{'hearts': 5, 'heartTs': 2000},
        <String, dynamic>{'hearts': 1, 'heartTs': 1000},
      );
      expect(merged['hearts'], 5);
      expect(merged['heartTs'], 2000);
    });

    test('plans locales sobreviven (victoria de a por clave)', () {
      // En la PWA real los planes son `1` (`main.js:1708`), no
      // objetos: `sanitizeState` borra las entradas remotas por no ser
      // objetos (`account.js:69`); las locales sobreviven (el local no
      // se sanitiza) y ganan por clave (`{...b, ...a}`).
      final merged = mergeStatesWithFieldRules(
        <String, dynamic>{
          'plans': <String, dynamic>{'2026-11-30': 1},
        },
        <String, dynamic>{
          'plans': <String, dynamic>{'2026-11-30': 1, '2026-11-29': 1},
        },
      );
      expect(merged['plans'], <String, dynamic>{'2026-11-30': 1});
    });

    test('placement objeto remoto → null; skipped/legacy sobreviven', () {
      final withObject = mergeStatesWithFieldRules(
        <String, dynamic>{'placement': null},
        <String, dynamic>{
          'placement': <String, dynamic>{
            'date': '2026-11-30',
            'start': 2,
            'score': 80,
          },
        },
      );
      expect(withObject['placement'], isNull);
      final skipped = mergeStatesWithFieldRules(
        <String, dynamic>{'placement': null},
        <String, dynamic>{'placement': 'skipped'},
      );
      expect(skipped['placement'], 'skipped');
      final legacy = mergeStatesWithFieldRules(
        <String, dynamic>{'placement': null},
        <String, dynamic>{'placement': 'legacy'},
      );
      expect(legacy['placement'], 'legacy');
    });

    test(
      'coins: CAMBIO DE CONTRATO (F2-D-08) — ya no manda el local: es el máx.',
      () {
        // Antes de F2-D-08 (PWA pura), `coins` quedaba como en el
        // local (50) aunque el remoto tuviera 999. Con la regla por
        // campo aprobada, es el máx. (999). Este test documenta el
        // cambio: si vuelve a dar 50, la regla por campo se perdió.
        final merged = mergeStatesWithFieldRules(
          <String, dynamic>{'coins': 50},
          <String, dynamic>{'coins': 999},
        );
        expect(merged['coins'], 999);
        // Y la capa base, sin la regla, sigue dando el local (PWA).
        expect(
          mergeStateMaps(
            <String, dynamic>{'coins': 50},
            <String, dynamic>{'coins': 999},
          )['coins'],
          50,
        );
      },
    );
  });
}
