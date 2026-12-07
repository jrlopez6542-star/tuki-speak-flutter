// F0-T14: `mergeStates` idéntico a la PWA (casos del preflight §5.6,
// verificados contra la cadena efectiva `main.js:2302-2328` + envoltorios
// `_merge25`/`_merge251`/`_merge27`/`_merge28` y `sanitizeState` en
// `src/account.js:43-102`).
//
// `a` = local, `b` = remoto/importado. Los tests de nivel mapa usan
// [mergeStateMaps] (port exacto, incluidas las claves secretas); los de
// nivel tipado usan [mergeStates] sobre [UserProgress].

import 'package:flutter_test/flutter_test.dart';
import 'package:tukispeak/features/progress/domain/merge_states.dart';
import 'package:tukispeak/features/progress/domain/user_progress.dart';

void main() {
  group('máximos simples (main.js:2304)', () {
    test('xp, bestStreak, spoken, sessions, reviewed, chats, lives = máx', () {
      final merged = mergeStateMaps(
        <String, dynamic>{
          'xp': 100,
          'bestStreak': 5,
          'spoken': 3,
          'sessions': 2,
          'reviewed': 1,
          'chats': 0,
          'lives': 0,
        },
        <String, dynamic>{
          'xp': 150,
          'bestStreak': 2,
          'spoken': 9,
          'sessions': 1,
          'reviewed': 4,
          'chats': 7,
          'lives': 2,
        },
      );
      expect(merged['xp'], 150);
      expect(merged['bestStreak'], 5);
      expect(merged['spoken'], 9);
      expect(merged['sessions'], 2);
      expect(merged['reviewed'], 4);
      expect(merged['chats'], 7);
      expect(merged['lives'], 2);
    });

    test('capa base: coins NO se fusiona, queda el local (PWA)', () {
      final merged = mergeStateMaps(
        <String, dynamic>{'coins': 50},
        <String, dynamic>{'coins': 999},
      );
      expect(merged['coins'], 50);
    });

    test('capa base: unitsDone, stories y radio tampoco se fusionan: queda el local', () {
      final merged = mergeStateMaps(
        <String, dynamic>{
          'unitsDone': <String, dynamic>{'u0': 111},
          'stories': <String, dynamic>{
            's1': <String, dynamic>{'done': 1},
          },
          'radio': <String, dynamic>{},
        },
        <String, dynamic>{
          'unitsDone': <String, dynamic>{'u0': 222, 'u1': 333},
          'stories': <String, dynamic>{
            's2': <String, dynamic>{'done': 1},
          },
          'radio': <String, dynamic>{
            'r1': <String, dynamic>{'done': 1},
          },
        },
      );
      expect(merged['unitsDone'], <String, dynamic>{'u0': 111});
      expect(merged['stories'], <String, dynamic>{
        's1': <String, dynamic>{'done': 1},
      });
      expect(merged['radio'], <String, dynamic>{});
    });
  });

  group('racha y vidas (main.js:2305-2307)', () {
    test('lastDay más reciente en b: racha y freezes de b', () {
      final merged = mergeStateMaps(
        <String, dynamic>{'lastDay': '2026-11-15', 'streak': 3, 'freezes': 1},
        <String, dynamic>{'lastDay': '2026-11-16', 'streak': 9, 'freezes': 0},
      );
      expect(merged['lastDay'], '2026-11-16');
      expect(merged['streak'], 9);
      expect(merged['freezes'], 0);
    });

    test('lastDay igual: racha y freezes son el máx', () {
      final merged = mergeStateMaps(
        <String, dynamic>{'lastDay': '2026-11-16', 'streak': 3, 'freezes': 2},
        <String, dynamic>{'lastDay': '2026-11-16', 'streak': 7, 'freezes': 0},
      );
      expect(merged['streak'], 7);
      expect(merged['freezes'], 2);
    });

    test('lastDay más reciente en a: se conserva a', () {
      final merged = mergeStateMaps(
        <String, dynamic>{'lastDay': '2026-11-16', 'streak': 4},
        <String, dynamic>{'lastDay': '2026-11-14', 'streak': 9},
      );
      expect(merged['lastDay'], '2026-11-16');
      expect(merged['streak'], 4);
    });

    test('vidas: gana el heartTs mayor, no el hearts mayor', () {
      final merged = mergeStateMaps(
        <String, dynamic>{'hearts': 5, 'heartTs': 1000},
        <String, dynamic>{'hearts': 2, 'heartTs': 2000},
      );
      expect(merged['hearts'], 2);
      expect(merged['heartTs'], 2000);
    });
  });

  group('done, days y deck (main.js:2313-2316)', () {
    test('done: máx por campo; placed se borra si solo un lado lo tiene', () {
      final merged = mergeStateMaps(
        <String, dynamic>{
          'done': <String, dynamic>{
            'novice-greetings': <String, dynamic>{
              'times': 1,
              'best': 90,
              'placed': true,
            },
          },
        },
        <String, dynamic>{
          'done': <String, dynamic>{
            'novice-greetings': <String, dynamic>{'times': 0, 'best': 0},
            'ih-ee': <String, dynamic>{'times': 2, 'best': 70},
          },
        },
      );
      final done = merged['done'] as Map<String, dynamic>;
      expect(done['novice-greetings']['times'], 1);
      expect(done['novice-greetings']['best'], 90);
      expect(done['novice-greetings'].containsKey('placed'), isFalse);
      expect(done['ih-ee']['times'], 2);
    });

    test('done: placed sobrevive solo si ambos lados lo tienen y times=0', () {
      final merged = mergeStateMaps(
        <String, dynamic>{
          'done': <String, dynamic>{
            'x': <String, dynamic>{'times': 0, 'best': 0, 'placed': true},
          },
        },
        <String, dynamic>{
          'done': <String, dynamic>{
            'x': <String, dynamic>{'times': 0, 'best': 0, 'placed': true},
          },
        },
      );
      final done = merged['done'] as Map<String, dynamic>;
      expect(done['x']['placed'], isTrue);
    });

    test('days: máx por campo y por día', () {
      final merged = mergeStateMaps(
        <String, dynamic>{
          'days': <String, dynamic>{
            '2026-11-16': <String, dynamic>{'xp': 10, 'n': 1},
          },
        },
        <String, dynamic>{
          'days': <String, dynamic>{
            '2026-11-16': <String, dynamic>{'xp': 25, 'n': 0},
            '2026-11-15': <String, dynamic>{'xp': 5, 'n': 1},
          },
        },
      );
      final days = merged['days'] as Map<String, dynamic>;
      expect(days['2026-11-16']['xp'], 25);
      expect(days['2026-11-16']['n'], 1);
      expect(days['2026-11-15']['xp'], 5);
    });

    test('deck: gana más reps; en empate, due mayor', () {
      final merged = mergeStateMaps(
        <String, dynamic>{
          'deck': <String, dynamic>{
            'w:hello': <String, dynamic>{'reps': 2, 'due': 100, 'ef': 2.5},
            'w:bye': <String, dynamic>{'reps': 1, 'due': 500, 'ef': 2.5},
          },
        },
        <String, dynamic>{
          'deck': <String, dynamic>{
            'w:hello': <String, dynamic>{'reps': 3, 'due': 50, 'ef': 2.5},
            'w:bye': <String, dynamic>{'reps': 1, 'due': 900, 'ef': 2.5},
          },
        },
      );
      final deck = merged['deck'] as Map<String, dynamic>;
      expect(deck['w:hello']['reps'], 3);
      expect(deck['w:bye']['due'], 900);
    });
  });

  group('snd, wd, ear, badges, hard, plans (main.js:2316-2322)', () {
    test('snd: unión dedup por t:s, ordenada por t, últimos 40', () {
      final merged = mergeStateMaps(
        <String, dynamic>{
          'snd': <String, dynamic>{
            'sh': <dynamic>[
              <String, dynamic>{'t': 100, 's': 80},
            ],
          },
        },
        <String, dynamic>{
          'snd': <String, dynamic>{
            'sh': <dynamic>[
              <String, dynamic>{'t': 100, 's': 80},
              <String, dynamic>{'t': 200, 's': 90},
            ],
          },
        },
      );
      final snd = merged['snd'] as Map<String, dynamic>;
      expect((snd['sh'] as List).length, 2);
      expect((snd['sh'] as List)[0]['t'], 100);
      expect((snd['sh'] as List)[1]['t'], 200);
    });

    test('wd/ph: gana mayor n; ear: mayor total r+w', () {
      final merged = mergeStateMaps(
        <String, dynamic>{
          'wd': <String, dynamic>{
            'hello': <String, dynamic>{'n': 5, 'sum': 400},
          },
          'ear': <String, dynamic>{
            'sh': <String, dynamic>{'r': 2, 'w': 1},
          },
        },
        <String, dynamic>{
          'wd': <String, dynamic>{
            'hello': <String, dynamic>{'n': 3, 'sum': 290},
          },
          'ear': <String, dynamic>{
            'sh': <String, dynamic>{'r': 1, 'w': 5},
          },
        },
      );
      expect((merged['wd'] as Map)['hello']['n'], 5);
      expect((merged['ear'] as Map)['sh']['w'], 5);
    });

    test('badges: fecha mínima', () {
      final merged = mergeStateMaps(
        <String, dynamic>{
          'badges': <String, dynamic>{'first': 2000},
        },
        <String, dynamic>{
          'badges': <String, dynamic>{'first': 1000, 'other': 500},
        },
      );
      expect((merged['badges'] as Map)['first'], 1000);
      expect((merged['badges'] as Map)['other'], 500);
    });

    test('hard: gana t mayor, n es el máx', () {
      final merged = mergeStateMaps(
        <String, dynamic>{
          'hard': <String, dynamic>{
            'though': <String, dynamic>{'n': 2, 't': 100},
          },
        },
        <String, dynamic>{
          'hard': <String, dynamic>{
            'though': <String, dynamic>{'n': 5, 't': 50},
          },
        },
      );
      final hard = (merged['hard'] as Map)['though'] as Map;
      expect(hard['t'], 100);
      expect(hard['n'], 5);
    });

    test('plans: valores de b se pierden por sanitize (son 1, no objetos)', () {
      // En la PWA real `S.plans[dayKey()] = 1` (main.js:1708) y
      // `sanitizeState` borra las entradas no-objeto de `plans`
      // (account.js:69). Es un quirk real del código: al fusionar, los
      // planes del lado remoto se pierden y solo sobreviven los locales.
      final merged = mergeStateMaps(
        <String, dynamic>{
          'plans': <String, dynamic>{'2026-11-16': 1},
        },
        <String, dynamic>{
          'plans': <String, dynamic>{'2026-11-16': 1, '2026-11-15': 1},
        },
      );
      expect((merged['plans'] as Map)['2026-11-16'], 1);
      expect((merged['plans'] as Map).containsKey('2026-11-15'), isFalse);
    });
  });

  group('summaries, convoItems, placement, settings (main.js:2323-2328)', () {
    test('summaries: unión por id, primero gana, tope 60', () {
      final merged = mergeStateMaps(
        <String, dynamic>{
          'summaries': <dynamic>[
            <String, dynamic>{'id': 's1', 'ts': 100, 'title': 'A'},
          ],
        },
        <String, dynamic>{
          'summaries': <dynamic>[
            <String, dynamic>{'id': 's1', 'ts': 200, 'title': 'B'},
            <String, dynamic>{'id': 's2', 'ts': 50, 'title': 'C'},
          ],
        },
      );
      final summaries = merged['summaries'] as List;
      expect(summaries.length, 2);
      expect(summaries[0]['title'], 'A');
      expect(summaries[1]['id'], 's2');
    });

    test('convoItems: unión por en, gana ts mayor', () {
      final merged = mergeStateMaps(
        <String, dynamic>{
          'convoItems': <dynamic>[
            <String, dynamic>{'en': 'Hello', 'ts': 100},
          ],
        },
        <String, dynamic>{
          'convoItems': <dynamic>[
            <String, dynamic>{'en': 'hello', 'ts': 300},
            <String, dynamic>{'en': 'Bye', 'ts': 50},
          ],
        },
      );
      final items = merged['convoItems'] as List;
      expect(items.length, 2);
      expect(items[0]['ts'], 300);
    });

    test('placement: el objeto de b se anula por sanitize (quirk real)', () {
      // `sanitizeState` (account.js:57) convierte `placement` a `null`
      // salvo que sea cadena: un `placement` objeto `{date, start, score}`
      // (ui.js:1423) del lado remoto se pierde al fusionar. El del lado
      // local (`a`, que no se sanitiza) sí sobrevive.
      expect(
        mergeStateMaps(
          <String, dynamic>{'placement': null},
          <String, dynamic>{
            'placement': <String, dynamic>{'start': 2, 'score': 'ok3/5'},
          },
        )['placement'],
        isNull,
      );
      expect(
        mergeStateMaps(
          <String, dynamic>{
            'placement': <String, dynamic>{'start': 1, 'score': 'ok5/5'},
          },
          <String, dynamic>{'placement': 'skipped'},
        )['placement'],
        <String, dynamic>{'start': 1, 'score': 'ok5/5'},
      );
      expect(
        mergeStateMaps(
          <String, dynamic>{'placement': 'skipped'},
          <String, dynamic>{
            'placement': <String, dynamic>{'start': 2, 'score': 'ok3/5'},
          },
        )['placement'],
        'skipped',
      );
      expect(
        mergeStateMaps(
          <String, dynamic>{'placement': null},
          <String, dynamic>{'placement': 'skipped'},
        )['placement'],
        'skipped',
      );
    });

    test('settings: con mt mayor en b, gana b; claves secretas, siempre a', () {
      final merged = mergeStateMaps(
        <String, dynamic>{
          'mt': 1000,
          'settings': <String, dynamic>{
            'theme': 'dark',
            'geminiKey': 'AAA',
            'openaiKey': 'OOO-A',
            'azureKey': 'AZ-A',
          },
        },
        <String, dynamic>{
          'mt': 2000,
          'settings': <String, dynamic>{
            'theme': 'light',
            'goal': 30,
            'geminiKey': 'BBB',
            'openaiKey': 'OOO-B',
            'azureKey': 'AZ-B',
          },
        },
      );
      final settings = merged['settings'] as Map<String, dynamic>;
      expect(settings['theme'], 'light');
      expect(settings['goal'], 30);
      expect(settings['geminiKey'], 'AAA');
      expect(settings['openaiKey'], 'OOO-A');
      expect(settings['azureKey'], 'AZ-A');
      expect(merged['mt'], 2000);
    });

    test('settings: con mt mayor en a, se conservan los de a', () {
      final merged = mergeStateMaps(
        <String, dynamic>{
          'mt': 3000,
          'settings': <String, dynamic>{'theme': 'dark'},
        },
        <String, dynamic>{
          'mt': 1000,
          'settings': <String, dynamic>{'theme': 'light'},
        },
      );
      expect((merged['settings'] as Map)['theme'], 'dark');
      expect(merged['mt'], 3000);
    });

    test('azureRegion NO está en SECRET_KEYS: con mt mayor, gana b', () {
      final merged = mergeStateMaps(
        <String, dynamic>{
          'mt': 1000,
          'settings': <String, dynamic>{'azureRegion': 'eastus'},
        },
        <String, dynamic>{
          'mt': 2000,
          'settings': <String, dynamic>{'azureRegion': 'westeurope'},
        },
      );
      expect((merged['settings'] as Map)['azureRegion'], 'westeurope');
    });
  });

  group('envoltorios: tc, sumPending, pd (_merge25/251/27)', () {
    test('tc.items: gana n mayor; en empate gana a', () {
      final merged = mergeStateMaps(
        <String, dynamic>{
          'tc': <String, dynamic>{
            'items': <String, dynamic>{
              'i1': <String, dynamic>{'n': 3},
              'i2': <String, dynamic>{'n': 2},
            },
            'sessions': 1,
            'xp': 5,
            'ok': 1,
            'first': 0,
          },
        },
        <String, dynamic>{
          'tc': <String, dynamic>{
            'items': <String, dynamic>{
              'i1': <String, dynamic>{'n': 3},
              'i2': <String, dynamic>{'n': 9},
            },
            'sessions': 4,
            'xp': 2,
            'ok': 0,
            'first': 1,
          },
        },
      );
      final tc = merged['tc'] as Map<String, dynamic>;
      expect((tc['items'] as Map)['i1']['n'], 3);
      expect((tc['items'] as Map)['i2']['n'], 9);
      expect(tc['sessions'], 4);
      expect(tc['xp'], 5);
      expect(tc['first'], 1);
    });

    test('sumPending: unión por id, primero gana, tope 10, fix251=1', () {
      List<dynamic> pending(int from, int count) => List<dynamic>.generate(
        count,
        (i) => <String, dynamic>{'id': 'p${from + i}'},
      );
      final merged = mergeStateMaps(
        <String, dynamic>{'sumPending': pending(0, 8)},
        <String, dynamic>{'sumPending': pending(5, 8)},
      );
      final sumPending = merged['sumPending'] as List;
      expect(sumPending.length, 10);
      expect(sumPending[0]['id'], 'p0');
      expect(sumPending[9]['id'], 'p9');
      expect(merged['fix251'], 1);
    });

    test('pd.days: gana n mayor; en empate gana a; best es el máx', () {
      final merged = mergeStateMaps(
        <String, dynamic>{
          'pd': <String, dynamic>{
            'days': <String, dynamic>{
              '2026-11-16': <String, dynamic>{'n': 2},
            },
            'recent': <dynamic>[],
            'best': 3,
          },
        },
        <String, dynamic>{
          'pd': <String, dynamic>{
            'days': <String, dynamic>{
              '2026-11-16': <String, dynamic>{'n': 2},
              '2026-11-15': <String, dynamic>{'n': 1},
            },
            'recent': <dynamic>[],
            'best': 7,
          },
        },
      );
      final pd = merged['pd'] as Map<String, dynamic>;
      expect((pd['days'] as Map)['2026-11-16']['n'], 2);
      expect((pd['days'] as Map)['2026-11-15']['n'], 1);
      expect(pd['best'], 7);
    });
  });

  group('sanitizeState sobre b (_merge28, account.js:43-102)', () {
    test('las claves secretas de b se eliminan antes de fusionar', () {
      final merged = mergeStateMaps(
        <String, dynamic>{
          'mt': 1000,
          'settings': <String, dynamic>{'geminiKey': 'AAA'},
        },
        <String, dynamic>{
          'mt': 2000,
          'settings': <String, dynamic>{'geminiKey': 'BBB', 'theme': 'light'},
        },
      );
      final settings = merged['settings'] as Map<String, dynamic>;
      expect(settings['geminiKey'], 'AAA');
      expect(settings['theme'], 'light');
    });

    test('claves __proto__ se eliminan de b', () {
      final merged = mergeStateMaps(<String, dynamic>{}, <String, dynamic>{
        '__proto__': <String, dynamic>{'x': 1},
        'xp': 42,
      });
      expect(merged.containsKey('__proto__'), isFalse);
      expect(merged['xp'], 42);
    });

    test('valores de settings con tipo distinto al defecto se descartan', () {
      final merged = mergeStateMaps(
        <String, dynamic>{'mt': 1000, 'settings': <String, dynamic>{}},
        <String, dynamic>{
          'mt': 2000,
          'settings': <String, dynamic>{'goal': 'veinte', 'theme': 'light'},
        },
      );
      final settings = merged['settings'] as Map<String, dynamic>;
      expect(settings.containsKey('goal'), isFalse);
      expect(settings['theme'], 'light');
    });

    test('merge no muta a ni b', () {
      final a = <String, dynamic>{'xp': 10};
      final b = <String, dynamic>{'xp': 20};
      mergeStateMaps(a, b);
      expect(a['xp'], 10);
      expect(b['xp'], 20);
    });
  });

  group('envoltorio tipado mergeStates(UserProgress, UserProgress)', () {
    test(
      'capa base: xp es el máx y el resultado no contiene claves secretas',
      () {
        final a = UserProgress.fromJson(<String, dynamic>{
          'xp': 100,
          'coins': 50,
          'settings': <String, dynamic>{
            'theme': 'dark',
            'geminiKey': 'SECRETO-A',
          },
        });
        final b = UserProgress.fromJson(<String, dynamic>{
          'xp': 250,
          'coins': 999,
          'mt': 999999,
          'settings': <String, dynamic>{
            'theme': 'light',
            'geminiKey': 'SECRETO-B',
          },
        });
        final merged = mergeStates(a, b);
        expect(merged.xp, 250);
        // Capa base PWA: coins queda el local (50). La regla por campo
        // F2-D-08 (F2-T12, `field_merge_test.dart`) lo corrige después a
        // máx. (999) cuando el sync la aplica.
        expect(merged.coins, 50);
        expect(merged.settings['theme'], 'light');
        expect(merged.settings.containsKey('geminiKey'), isFalse);
        expect(merged.toJson()['settings'].containsKey('geminiKey'), isFalse);
      },
    );

    test('campos desconocidos de a se preservan; los de b, no', () {
      final a = UserProgress.fromJson(<String, dynamic>{
        'campoFuturo': <String, dynamic>{'x': 1},
      });
      final b = UserProgress.fromJson(<String, dynamic>{'otroFuturo': 2});
      final merged = mergeStates(a, b);
      expect(merged.unknownFields['campoFuturo'], <String, dynamic>{'x': 1});
      expect(merged.unknownFields.containsKey('otroFuturo'), isFalse);
    });
  });
}
