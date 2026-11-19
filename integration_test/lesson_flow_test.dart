// Flujo completo de lección (I-F1-09, ACCEPTANCE-001 F1-T26): abrir →
// Aprender → u0 → `novice-greetings` → completar los 10 pasos →
// victoria → cerrar/reabrir con `done` persistido.
//
// TTS y micrófono son los fakes de `test/test_helpers.dart`
// (`FakeTtsService`/`FakeSpeechService`): el reconocimiento devuelve
// la transcripción exacta del objetivo (puntaje 100, aprueba). El
// contenido es el JSON real desde assets (binding en vivo: aquí
// `rootBundle` SÍ carga, como en el smoke test). La persistencia es
// la real (`LocalStorePrefs` sobre `SharedPreferences`) con el store
// en memoria de `setMockInitialValues` (sin plataforma real en
// flutter-tester): la segunda apertura lee el mismo blob que escribió
// la primera.
//
// Se ejecuta con
// `flutter test -d flutter-tester integration_test/lesson_flow_test.dart`.

import 'dart:math';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart' hide Feedback;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tukispeak/core/storage/local_store.dart';
import 'package:tukispeak/core/storage/local_store_prefs.dart';
import 'package:tukispeak/features/content/presentation/content_bloc.dart';
import 'package:tukispeak/features/learn/data/content_repository.dart';
import 'package:tukispeak/features/lesson/domain/exercise.dart';
import 'package:tukispeak/features/lesson/domain/lesson_engine.dart';
import 'package:tukispeak/features/lesson/presentation/lesson_bloc.dart';
import 'package:tukispeak/features/lesson/presentation/lesson_page.dart';
import 'package:tukispeak/features/lesson/presentation/widgets/quiz_card.dart';
import 'package:tukispeak/features/progress/presentation/progress_cubit.dart';
import 'package:tukispeak/l10n/es_419.dart';

import '../test/test_helpers.dart';

/// Una apertura de la app: fakes de voz/TTS + Cubit de progreso con
/// el store real + Bloc de lección con semilla fija (barajado
/// reproducible). `pump` monta la [App] completa (navegación real
/// Aprender → lección); `close` libera Bloc y Cubit.
class _Round {
  _Round({required this._store});

  final LocalStore _store;
  late final FakeTtsService tts;
  late final FakeSpeechService fake;
  late final ProgressCubit progress;
  late final LessonBloc bloc;

  Future<void> pump(WidgetTester tester) async {
    tts = FakeTtsService();
    fake = FakeSpeechService();
    progress = ProgressCubit(store: _store);
    await progress.load();
    bloc = LessonBloc(
      contentRepository: ContentRepository(),
      speechService: fake,
      ttsService: tts,
      progressCubit: progress,
      random: Random(42),
    );
    setTallSurface(tester);
    await pumpApp(
      tester,
      speechService: fake,
      ttsService: tts,
      lessonBloc: bloc,
      progressCubit: progress,
    );
    await tester.pumpAndSettle();
  }

  Future<void> close() async {
    await bloc.close();
    await progress.close();
  }
}

/// Palabras crudas de la frase objetivo de un `order`.
List<String> _orderWords(Exercise exercise) {
  final text = exercise.data['text']?.toString() ?? '';
  return text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('F1-T26: abrir → Aprender → u0 → greetings → 10 pasos → '
      'victoria → cerrar/reabrir con done persistido', (tester) async {
    // Store en memoria (sin plataforma real en flutter-tester):
    // lo que escribe la primera apertura lo lee la segunda.
    SharedPreferences.setMockInitialValues({});
    final store = LocalStorePrefs();

    // --- Primera apertura: completar la lección. ---
    final round1 = _Round(store: store);
    addTearDown(round1.close);
    await round1.pump(tester);

    // Contenido real cargado (17 unidades desde JSON).
    final context = tester.element(find.text(Es419.appTitle).first);
    final content =
        (context.read<ContentBloc>().state as ContentLoaded).content;
    expect(content.units.length, 17);
    final unit0 = content.units.firstWhere((u) => u.id == 'u0');
    final greetings = unit0.lessons.firstWhere(
      (l) => l.id == 'novice-greetings',
    );

    // Abrir → Aprender → u0 → greetings.
    expect(find.textContaining(Es419.homeTitle), findsOneWidget);
    await tester.tap(find.byIcon(Icons.school_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.text(unit0.title));
    await tester.pumpAndSettle();
    expect(find.text(Es419.learnLessonPlay), findsOneWidget);
    expect(find.byIcon(Icons.lock_outline), findsNWidgets(2));
    await tester.tap(find.text(greetings.title));
    await tester.pumpAndSettle();
    expect(find.byType(LessonPage), findsOneWidget);
    expect(find.text(Es419.lessonProgress(0, 10)), findsOneWidget);
    expect(find.text(Es419.lessonHearts(5)), findsOneWidget);

    // Los 10 pasos, en orden, como lo haría la UI (toques, no
    // eventos directos al Bloc). La voz entrega la transcripción
    // exacta del objetivo (puntaje 100, aprueba).
    final presentedKinds = <ExerciseKind>[];
    var guard = 0;
    while (round1.bloc.state is! LessonComplete && guard++ < 60) {
      final state = round1.bloc.state;
      if (state is Feedback) {
        await tester.tap(find.text(Es419.feedbackContinue));
        await tester.pumpAndSettle();
        continue;
      }
      if (state is! ExercisePresented) {
        fail('estado inesperado a mitad de lección: $state');
      }
      final exercise = state.exercise;
      presentedKinds.add(exercise.kind);
      if (exercise.kind == ExerciseKind.learn) {
        await tester.tap(find.text(Es419.lessonUnderstood));
        await tester.pumpAndSettle();
      } else if (isVoiceExercise(exercise)) {
        // FIX-VOZ-001 (mic manual): tocar el mic antes de hablar
        // (antes la escucha arrancaba sola al presentar).
        await tester.tap(find.text(Es419.speakMicTap));
        await tester.pumpAndSettle();
        round1.fake.deliver(exercise.data['text'] as String);
        await tester.pumpAndSettle();
        expect(find.text(Es419.speakScorePct(100)), findsOneWidget);
        await tester.tap(find.text(Es419.speakContinue));
        await tester.pumpAndSettle();
      } else if (exercise.kind == ExerciseKind.order) {
        for (final word in _orderWords(exercise)) {
          await tester.tap(find.text(word));
          await tester.pump();
        }
        await tester.tap(find.text(Es419.lessonCheck));
        await tester.pumpAndSettle();
        await tester.tap(find.text(Es419.feedbackContinue));
        await tester.pumpAndSettle();
      } else if (isEarExercise(exercise)) {
        final data = quizDataOf(exercise);
        await tester.tap(find.text(data.options[data.answer]));
        await tester.pump();
        await tester.tap(find.text(Es419.lessonCheck));
        await tester.pumpAndSettle();
        await tester.tap(find.text(Es419.feedbackContinue));
        await tester.pumpAndSettle();
      } else {
        fail('kind fuera de F1 en novice-greetings: ${exercise.kind}');
      }
    }
    expect(guard, lessThan(60));
    expect(presentedKinds, const [
      ExerciseKind.learn,
      ExerciseKind.quiz,
      ExerciseKind.quiz,
      ExerciseKind.speak,
      ExerciseKind.quiz,
      ExerciseKind.speak,
      ExerciseKind.speak,
      ExerciseKind.order,
      ExerciseKind.shadow,
      ExerciseKind.quiz,
    ]);

    // Victoria: perfecta, 20 XP / 25 🪙, pron 100 (oro).
    expect(round1.bloc.state, isA<LessonComplete>());
    final result = (round1.bloc.state as LessonComplete).result;
    expect(result.xp, 20);
    expect(result.coins, 25);
    expect(result.perfect, isTrue);
    expect(result.pronScore, 100);
    expect(result.errors, 0);
    expect(find.text(Es419.victoryTitle), findsOneWidget);
    expect(find.text('+20'), findsOneWidget);
    expect(find.text('+25 🪙'), findsOneWidget);
    expect(find.text(Es419.victoryPerfectBadge), findsOneWidget);
    expect(find.text(Es419.victoryPronValue(100)), findsOneWidget);
    expect(find.text(Es419.victoryGoldBadge(100)), findsOneWidget);
    // El micrófono (fake) se usó en los 4 ejercicios de voz: 3
    // `speak` + 1 `shadow` (el plan dice «3» contando solo `speak`).
    expect(round1.fake.initializeCalled, isTrue);
    expect(round1.fake.listenCalls, 4);

    // Progreso en memoria tras la victoria.
    final progress1 = round1.progress.state;
    final done = progress1.done['novice-greetings'] as Map;
    expect(done['times'], 1);
    expect(done['best'], 100);
    expect(progress1.xp, 20);
    expect(progress1.coins, 75); // 50 iniciales + 25 de la lección.
    expect(progress1.sessions, 1);
    expect(progress1.deck.length, 9); // 6 `w:` + 3 `s:`, primera vez.
    expect(progress1.unitsDone, isEmpty); // u0 tiene 3 lecciones.

    // El blob quedó escrito en el store (no solo en memoria).
    final raw = await store.read(progressStorageKey);
    expect(raw, contains('novice-greetings'));

    // Cerrar la victoria: vuelve a Aprender.
    await tester.tap(find.text(Es419.victoryFinish));
    await tester.pumpAndSettle();
    expect(find.byType(LessonPage), findsNothing);
    // De vuelta en Aprender, con u0 todavía seleccionada (el título
    // de la unidad es único; «Aprender» está dos veces: título de
    // página + etiqueta de la barra inferior).
    expect(find.text(unit0.title), findsOneWidget);

    // --- Segunda apertura: el progreso sigue ahí. ---
    // Cerrar la app de verdad: descartar el árbol para que la segunda
    // apertura arranque con UI nueva (si no, `pumpWidget` reutiliza
    // los elementos y el `AppShell` conservaría el destino Aprender
    // de la primera ronda).
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    final round2 = _Round(store: store);
    addTearDown(round2.close);
    await round2.pump(tester);

    final progress2 = round2.progress.state;
    final done2 = progress2.done['novice-greetings'] as Map;
    expect(done2['times'], 1);
    expect(done2['best'], 100);
    expect(progress2.xp, 20);
    expect(progress2.coins, 75); // 50 iniciales + 25 de la lección.
    expect(progress2.sessions, 1);
    expect(progress2.deck.length, 9);

    // UI: Aprender → u0 → greetings sigue jugable y `courtesy` ya
    // está desbloqueada (sin candado; solo `survival` lo tiene).
    await tester.tap(find.byIcon(Icons.school_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.text(unit0.title));
    await tester.pumpAndSettle();
    expect(find.text(Es419.learnLessonPlay), findsOneWidget);
    expect(find.byIcon(Icons.lock_outline), findsOneWidget);
  });
}
