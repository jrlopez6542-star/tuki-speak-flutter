// Flujo sync de punta a punta con fakes (I-F2-08, F2-T46/F2-T47).
//
// Nunca Firebase real ni red: el «cloud» es un [FakeFirestoreGateway]
// en memoria (el mismo de los unit tests de I-F2-04) y el login es el
// [FakeAuthRepository] de `test/test_helpers.dart`. Lo que SÍ es real
// aquí es el cableado entre piezas: `ProgressCubit.completeLesson` →
// `SyncFirestore.cloudFirstSync`/`cloudSync`/`cloudPush` → fusión con
// reglas por campo (F2-D-08) → `ReviewCubit` (SM-2) → persistencia +
// push.
//
// F2-T46: login (fake) → dispositivo A completa lección → push →
// dispositivo B (misma cuenta, estado local distinto) → primer sync
// con merge → A hace pull + merge → ambos lados conservan su
// progreso (ningún caso F2-T01…T12 en rojo: XP máx., `done` unión,
// mazo gana por `reps`, monedas máx. por F2-D-08, insignias fecha
// mínima).
// F2-T47: completar lección → mazo alimentado (9 tarjetas) → repaso
// con vencidas → responder (q=4) → `sm2` actualiza `due`/`reps` →
// persistencia local + push (el remoto decodificado trae el repaso).
//
// Se ejecuta con
// `flutter test -d flutter-tester integration_test/sync_flow_test.dart`.

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tukispeak/core/storage/local_store_prefs.dart';
import 'package:tukispeak/core/sync/cloud_codec.dart';
import 'package:tukispeak/core/sync/sync_firestore.dart';
import 'package:tukispeak/core/sync/sync_repository.dart';
import 'package:tukispeak/features/lesson/domain/finish_lesson.dart';
import 'package:tukispeak/features/progress/domain/user_progress.dart';
import 'package:tukispeak/features/progress/presentation/progress_cubit.dart';
import 'package:tukispeak/features/progress/presentation/review_cubit.dart';

import '../test/core/sync/fakes.dart';
import '../test/test_helpers.dart';

/// Instante de finalización de la lección (fijo, determinista).
const int _lessonNowMs = 1795000000000;

/// Reloj del dispositivo A (instante de sus pushes).
final DateTime _clockA = DateTime.fromMillisecondsSinceEpoch(1796000000000);

/// Reloj del dispositivo B (posterior al de A: su push cambia
/// `meta.updatedAt` y eso es lo que hace que A vea el remoto nuevo).
final DateTime _clockB = DateTime.fromMillisecondsSinceEpoch(1796000100000);

/// Las 9 tarjetas de `novice-greetings` (6 `w:` + 3 `s:`, como en
/// F1-T26): son la ENTRADA de `finishLesson` (`addToDeck`), no el
/// formato del blob.
const List<DeckItem> _greetingsDeckItems = <DeckItem>[
  DeckItem(
    key: 'w:hello',
    en: 'hello',
    es: 'hola',
    kind: 'word',
    lesson: 'novice-greetings',
  ),
  DeckItem(
    key: 'w:goodbye',
    en: 'goodbye',
    es: 'adiós',
    kind: 'word',
    lesson: 'novice-greetings',
  ),
  DeckItem(
    key: 'w:please',
    en: 'please',
    es: 'por favor',
    kind: 'word',
    lesson: 'novice-greetings',
  ),
  DeckItem(
    key: 'w:thank you',
    en: 'thank you',
    es: 'gracias',
    kind: 'word',
    lesson: 'novice-greetings',
  ),
  DeckItem(
    key: 'w:yes',
    en: 'yes',
    es: 'sí',
    kind: 'word',
    lesson: 'novice-greetings',
  ),
  DeckItem(
    key: 'w:no',
    en: 'no',
    es: 'no',
    kind: 'word',
    lesson: 'novice-greetings',
  ),
  DeckItem(
    key: 's:good morning',
    en: 'good morning',
    es: 'buenos días',
    kind: 'sentence',
    lesson: 'novice-greetings',
  ),
  DeckItem(
    key: 's:how are you',
    en: 'how are you',
    es: '¿cómo estás?',
    kind: 'sentence',
    lesson: 'novice-greetings',
  ),
  DeckItem(
    key: 's:nice to meet you',
    en: 'nice to meet you',
    es: 'mucho gusto',
    kind: 'sentence',
    lesson: 'novice-greetings',
  ),
];

/// Una lección perfecta con pron 100 (4 ejercicios de voz a 100, como
/// en F1-T26): 20 XP / 25 🪙, mazo alimentado con 9 tarjetas.
LessonCompletion _perfectGreetingsCompletion() => LessonCompletion(
  lessonId: 'novice-greetings',
  unitId: 'u0',
  unitLessonIds: const [
    'novice-greetings',
    'novice-courtesy',
    'novice-survival',
  ],
  voiceAttempts: const <VoiceAttempt>[
    VoiceAttempt(pct: 100),
    VoiceAttempt(pct: 100),
    VoiceAttempt(pct: 100),
    VoiceAttempt(pct: 100),
  ],
  deckItems: _greetingsDeckItems,
  nowMs: _lessonNowMs,
);

/// Un dispositivo: `ProgressCubit` + `SyncFirestore` con fakes,
/// cableados como en `main.dart` (`bindLocal`; sin `SyncCubit`: este
/// test marca `dirty` a mano donde importa).
class _Device {
  _Device.withClock({
    required this.gateway,
    required DateTime clockNow,
    ProgressCubit? cubit,
  }) : _fakeClock = FakeClock(clockNow),
       progress = cubit ?? ProgressCubit() {
    repo = SyncFirestore(
      gateway: gateway,
      metaStore: FakeSyncMetaStore(),
      connectivity: FakeConnectivityChecker(),
      scheduler: FakeSyncScheduler(),
      now: _fakeClock.call,
    );
    repo.bindLocal(
      readLocal: () => progress.state,
      adoptMerged: (merged) => progress.update(merged),
      adoptCloud: (replacement) => progress.update(replacement),
    );
  }

  final FakeFirestoreGateway gateway;
  final FakeClock _fakeClock;
  final ProgressCubit progress;
  late final SyncFirestore repo;

  Future<void> attach({required String uid, required String? email}) =>
      repo.attachSession(uid: uid, email: email);

  /// Progreso remoto decodificado del gateway (TK0/TK1).
  UserProgress remoteProgress(String uid) {
    final doc = gateway.docs['users/$uid/data/progress']!;
    return UserProgress.fromJson(
      decodeState('${doc['enc'] as String}${doc['z'] as String}'),
    );
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  group('F2-T46: flujo sync de punta a punta (fakes)', () {
    test('login → lección A → push → segundo dispositivo B con estado '
        'distinto → pull + merge sin pérdida', () async {
      // Login fake (F2-T27): la misma cuenta en los dos dispositivos.
      final auth = FakeAuthRepository();
      final user = await auth.signInWithEmail(
        email: 'ana@example.com',
        password: 'secreta1',
      );
      final uid = user.uid;
      expect(auth.calls, contains('signInWithEmail'));

      final gateway = FakeFirestoreGateway();

      // --- Dispositivo A: completa la lección y sube. ---
      final deviceA = _Device.withClock(gateway: gateway, clockNow: _clockA);
      final outcomeA = await deviceA.progress.completeLesson(
        _perfectGreetingsCompletion(),
      );
      expect(outcomeA.xp, 20);
      expect(outcomeA.coins, 25);
      expect(deviceA.progress.state.deck.length, 9);
      expect(deviceA.progress.state.coins, 75); // 50 iniciales + 25.

      await deviceA.attach(uid: uid, email: user.email);
      final firstA = await deviceA.repo.cloudFirstSync(
        askOtherOwner: ({required ownerEmail, required hasRemote}) async =>
            FirstSyncChoice.merge,
      );
      expect(firstA.mode, FirstSyncMode.upload);
      expect(firstA.cancelled, isFalse);
      expect(deviceA.remoteProgress(uid).xp, 20);
      expect(deviceA.remoteProgress(uid).deck.length, 9);

      // --- Dispositivo B: progreso local DISTINTO (otra lección hecha,
      // más XP, más monedas, `w:hello` repasada 5 veces). ---
      final deviceB = _Device.withClock(
        gateway: gateway,
        clockNow: _clockB,
        cubit: ProgressCubit(
          initial: UserProgress(
            xp: 40,
            coins: 999,
            sessions: 2,
            done: <String, dynamic>{
              'novice-courtesy': <String, dynamic>{
                'times': 1,
                'best': 80,
                'last': 1794900000000,
              },
            },
            deck: <String, dynamic>{
              'w:hello': <String, dynamic>{
                'en': 'hello',
                'es': 'hola',
                'kind': 'word',
                'lesson': 'novice-greetings',
                'ef': 2.5,
                'int': 6,
                'reps': 5,
                'due': 1797000000000,
                'lapses': 0,
                'added': 1794900000000,
              },
              'w:excuse me': <String, dynamic>{
                'en': 'excuse me',
                'es': 'disculpe',
                'kind': 'word',
                'lesson': 'novice-courtesy',
                'ef': 2.5,
                'int': 0,
                'reps': 0,
                'due': 1794900000000,
                'lapses': 0,
                'added': 1794900000000,
              },
            },
          ),
        ),
      );
      await deviceB.attach(uid: uid, email: user.email);
      final firstB = await deviceB.repo.cloudFirstSync(
        askOtherOwner: ({required ownerEmail, required hasRemote}) async =>
            FirstSyncChoice.merge,
      );
      expect(firstB.mode, FirstSyncMode.merge);

      // Fusión B (F2-T01…T12, con reglas por campo F2-D-08): nada se
      // pierde en ningún lado.
      final mergedB = deviceB.progress.state;
      expect(mergedB.xp, 40); // T01: máx. (20 A, 40 B).
      expect(mergedB.coins, 999); // T12 reescrito (D-08): máx.
      expect(mergedB.sessions, 2); // T01: máx.
      expect(mergedB.done.keys, <String>{
        'novice-greetings',
        'novice-courtesy',
      }); // T04: unión.
      expect(mergedB.deck.length, 10); // 9 de A + `w:excuse me` de B.
      // T05: `w:hello` gana por `reps` (5 de B frente a 0 de A), con
      // su `due`/`int` enteros (la perdedora se descarta entera).
      expect((mergedB.deck['w:hello'] as Map)['reps'], 5);
      expect((mergedB.deck['w:hello'] as Map)['due'], 1797000000000);
      expect((mergedB.deck['w:hello'] as Map)['int'], 6);
      // T07: insignias, fecha mínima (la `first` de A sobrevive).
      expect(mergedB.badges['first'], _lessonNowMs);
      // El push de B ya dejó el fusionado en la nube.
      final remoteAfterB = deviceB.remoteProgress(uid);
      expect(remoteAfterB.xp, 40);
      expect(remoteAfterB.done.length, 2);
      expect(remoteAfterB.deck.length, 10);

      // --- Dispositivo A: pull + merge del estado de B. ---
      final syncA = await deviceA.repo.cloudSync(reason: 'manual');
      expect(syncA.pulled, isTrue);
      expect(syncA.error, isNull);
      final mergedA = deviceA.progress.state;
      expect(mergedA.xp, 40);
      expect(mergedA.coins, 999);
      expect(mergedA.sessions, 2);
      expect(mergedA.done.keys, <String>{
        'novice-greetings',
        'novice-courtesy',
      });
      expect(mergedA.deck.length, 10);
      expect((mergedA.deck['w:hello'] as Map)['reps'], 5);
      expect(mergedA.badges['first'], _lessonNowMs);

      // Ambos lados convergen al mismo progreso.
      expect(deviceA.remoteProgress(uid).toJson(), mergedA.toJson());

      // Cero escrituras fuera del usuario: la meta (`users/<uid>`) y
      // los datos (`users/<uid>/data/...`), nada más.
      for (final path in gateway.docs.keys) {
        expect(
          path == 'users/$uid' || path.startsWith('users/$uid/'),
          isTrue,
          reason: 'escritura fuera del usuario: $path',
        );
      }
      expect(gateway.docs.keys.any((p) => p.contains('tuki-speak')), isFalse);
    });
  });

  group('F2-T47: flujo SRS de punta a punta', () {
    test('lección → mazo alimentado → repaso con vencidas → sm2 → '
        'persistencia + push', () async {
      SharedPreferences.setMockInitialValues({});
      final store = LocalStorePrefs();

      final auth = FakeAuthRepository();
      final user = await auth.signInWithEmail(
        email: 'ana@example.com',
        password: 'secreta1',
      );
      final uid = user.uid;
      final gateway = FakeFirestoreGateway();

      // Lección perfecta: mazo alimentado con 9 tarjetas (`due` = ahora
      // de la lección) y persistencia local real (prefs mock).
      final progress = ProgressCubit(store: store);
      final outcome = await progress.completeLesson(
        _perfectGreetingsCompletion(),
      );
      expect(outcome.xp, 20);
      expect(progress.state.deck.length, 9);
      expect(progress.state.reviewed, 0);

      // Repaso al día siguiente: las 9 están vencidas.
      final reviewNow = _lessonNowMs + 86400000;
      final review = ReviewCubit(
        progressCubit: progress,
        nowMs: () => reviewNow,
        random: Random(7),
      );
      expect(review.state.status, ReviewStatus.active);
      expect(review.state.total, 9);

      var guard = 0;
      while (review.state.status == ReviewStatus.active && guard++ < 20) {
        await review.answer(4);
      }
      expect(guard, lessThan(20));
      expect(review.state.status, ReviewStatus.finished);
      expect(review.state.answered, 9);
      expect(review.state.xpEarned, reviewSessionXp);

      // `sm2` actualizó `due`/`reps` (+5 XP de fin de sesión, vía addXP).
      final afterReview = progress.state;
      expect(afterReview.reviewed, 9);
      expect(afterReview.xp, 25); // 20 de la lección + 5 del repaso.
      for (final entry in afterReview.deck.values) {
        final card = entry as Map;
        expect(card['reps'], 1);
        expect(card['int'], 1); // reps==0, q=4 → 1 día.
        expect(card['due'], reviewNow + 86400000);
      }

      // Persistencia: el blob local trae el repaso (no solo memoria).
      final raw = await store.read(progressStorageKey);
      expect(raw, contains('novice-greetings'));
      expect(raw, contains('"reviewed":9'));
      expect(raw, contains('"reps":1'));

      // Push: primer sync (sin remoto → upload) y el remoto trae el
      // repaso decodificado.
      final device = _Device.withClock(
        gateway: gateway,
        clockNow: _clockA,
        cubit: progress,
      );
      await device.attach(uid: uid, email: user.email);
      final first = await device.repo.cloudFirstSync(
        askOtherOwner: ({required ownerEmail, required hasRemote}) async =>
            FirstSyncChoice.merge,
      );
      expect(first.mode, FirstSyncMode.upload);
      final remote = device.remoteProgress(uid);
      expect(remote.reviewed, 9);
      expect(remote.xp, 25);
      expect(remote.deck.length, 9);
      expect((remote.deck['w:hello'] as Map)['reps'], 1);

      // Un cambio local más (repaso extra de XP) → `dirty` → push:
      // el remoto se actualiza, sin perder el repaso.
      await progress.addXp(5, nowMs: reviewNow);
      device.repo.markDirty();
      final writes = await device.repo.cloudPush();
      expect(writes, greaterThan(0));
      expect(device.remoteProgress(uid).xp, 30);
      expect(device.remoteProgress(uid).reviewed, 9);
    });
  });
}
