// F2-T42: pantalla de repaso SRS (widget).
//
// Verifica: botones de calidad (q = 1/3/4/5, nunca q=2) con la
// etiqueta de intervalo visible antes de pulsar; responder actualiza
// `sm2` y reencola si q<3; mazo vacío → estado «sin tarjetas
// vencidas» (no pantalla en blanco); mazo sin vencidas → fallback de
// 10 tarjetas de menor `ef` (F2-T14); fin de sesión con resumen.
//
// El [ReviewCubit] lo crea la propia [ReviewPage] desde el
// [ProgressCubit] inyectado (como hace `test_helpers.dart` con los
// fakes de `ProgressCubit`).

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tukispeak/features/progress/domain/user_progress.dart';
import 'package:tukispeak/features/progress/presentation/progress_cubit.dart';
import 'package:tukispeak/features/progress/presentation/review_page.dart';
import 'package:tukispeak/l10n/es_419.dart';

Map<String, dynamic> card({
  int due = 0,
  int reps = 0,
  double ef = 2.5,
  int interval = 0,
  String en = 'hello',
  String es = 'hola',
  String kind = 'palabra',
  String lesson = 'novice-greetings',
}) {
  return <String, dynamic>{
    'en': en,
    'es': es,
    'kind': kind,
    'lesson': lesson,
    'ef': ef,
    'int': interval,
    'reps': reps,
    'due': due,
    'lapses': 0,
    'added': 0,
  };
}

/// Host con un botón que abre el repaso (para que «Volver» /
/// «Continuar» tengan a dónde regresar con `pop`).
class _Host extends StatelessWidget {
  const _Host();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ElevatedButton(
          onPressed: () => Navigator.of(context).push(ReviewPage.route()),
          child: const Text('Abrir repaso'),
        ),
      ),
    );
  }
}

Future<void> pumpReview(WidgetTester tester, ProgressCubit progress) async {
  // El provider va POR ENCIMA de MaterialApp: la ruta empujada por
  // el Navigator no es descendiente de `home`.
  await tester.pumpWidget(
    BlocProvider<ProgressCubit>.value(
      value: progress,
      child: const MaterialApp(home: _Host()),
    ),
  );
  await tester.tap(find.text('Abrir repaso'));
  await tester.pumpAndSettle();
}

void main() {
  group('F2-T42 — pantalla de repaso', () {
    testWidgets('F2-T22 — botones q = 1/3/4/5 con etiqueta de intervalo, '
        'sin q=2', (tester) async {
      final progress = ProgressCubit(
        initial: UserProgress(
          deck: <String, dynamic>{'w:hello': card(en: 'hello')},
        ),
      );
      await pumpReview(tester, progress);
      expect(find.text('hello'), findsOneWidget);
      expect(find.text('hola'), findsOneWidget);
      expect(find.text(Es419.reviewWordLabel), findsOneWidget);
      expect(find.text(Es419.reviewAgain), findsOneWidget);
      expect(find.text(Es419.reviewHard), findsOneWidget);
      expect(find.text(Es419.reviewGood), findsOneWidget);
      expect(find.text(Es419.reviewEasy), findsOneWidget);
      // Tarjeta nueva: q=1 → '1 min', q=3 → '1 día', q=5 → '3 días'.
      expect(find.text('1 min'), findsOneWidget);
      expect(find.text('1 día'), findsWidgets);
      expect(find.text('3 días'), findsOneWidget);
      expect(find.byKey(const Key('review-rate-1')), findsOneWidget);
      expect(find.byKey(const Key('review-rate-3')), findsOneWidget);
      expect(find.byKey(const Key('review-rate-4')), findsOneWidget);
      expect(find.byKey(const Key('review-rate-5')), findsOneWidget);
      expect(find.byKey(const Key('review-rate-2')), findsNothing);
    });

    testWidgets('responder q=4 termina la sesión con resumen y +5 XP', (
      tester,
    ) async {
      final progress = ProgressCubit(
        initial: UserProgress(
          deck: <String, dynamic>{'w:hello': card(en: 'hello')},
          xp: 10,
        ),
      );
      await pumpReview(tester, progress);
      await tester.tap(find.byKey(const Key('review-rate-4')));
      await tester.pumpAndSettle();
      expect(find.text(Es419.reviewDoneTitle), findsOneWidget);
      expect(find.text('Repasaste 1 tarjetas. +5 XP'), findsOneWidget);
      expect(progress.state.xp, 15);
      expect(progress.state.reviewed, 1);
      final updated = progress.state.deck['w:hello'] as Map<String, dynamic>;
      expect(updated['reps'], 1);
      expect(updated['int'], 1);
    });

    testWidgets('q<3 reencola: la tarjeta vuelve a aparecer al final', (
      tester,
    ) async {
      final progress = ProgressCubit(
        initial: UserProgress(
          deck: <String, dynamic>{
            'w:a': card(en: 'aaa'),
            'w:b': card(en: 'bbb'),
          },
        ),
      );
      await pumpReview(tester, progress);
      final first = find.text('aaa').evaluate().isNotEmpty ? 'aaa' : 'bbb';
      final other = first == 'aaa' ? 'bbb' : 'aaa';
      await tester.tap(find.byKey(const Key('review-rate-1')));
      await tester.pumpAndSettle();
      // Ahora se muestra la otra tarjeta.
      expect(find.text(other), findsOneWidget);
      expect(find.text(first), findsNothing);
      await tester.tap(find.byKey(const Key('review-rate-4')));
      await tester.pumpAndSettle();
      // La reencolada vuelve a aparecer.
      expect(find.text(first), findsOneWidget);
      await tester.tap(find.byKey(const Key('review-rate-4')));
      await tester.pumpAndSettle();
      expect(find.text(Es419.reviewDoneTitle), findsOneWidget);
      expect(progress.state.reviewed, 3);
      expect(progress.state.xp, 5);
    });

    testWidgets('mazo vacío → estado «sin tarjetas vencidas», no en '
        'blanco', (tester) async {
      final progress = ProgressCubit(
        initial: const UserProgress(deck: <String, dynamic>{}),
      );
      await pumpReview(tester, progress);
      expect(find.text(Es419.reviewEmptyTitle), findsOneWidget);
      expect(find.text(Es419.reviewEmptyBody), findsOneWidget);
      expect(find.text(Es419.reviewEmptyClose), findsOneWidget);
      // «Volver» regresa al host.
      await tester.tap(find.text(Es419.reviewEmptyClose));
      await tester.pumpAndSettle();
      expect(find.text('Abrir repaso'), findsOneWidget);
    });

    testWidgets('sin vencidas pero con mazo → fallback de menor ef', (
      tester,
    ) async {
      final progress = ProgressCubit(
        initial: UserProgress(
          deck: <String, dynamic>{
            // due muy futuro: ninguna vencida, pero hay mazo.
            'w:hello': card(en: 'hello', due: 9999999999999),
          },
        ),
      );
      await pumpReview(tester, progress);
      expect(find.text('hello'), findsOneWidget);
      expect(find.text(Es419.reviewEmptyTitle), findsNothing);
    });

    testWidgets('«Continuar» al terminar regresa al host', (tester) async {
      final progress = ProgressCubit(
        initial: UserProgress(
          deck: <String, dynamic>{'w:hello': card(en: 'hello')},
        ),
      );
      await pumpReview(tester, progress);
      await tester.tap(find.byKey(const Key('review-rate-5')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(Es419.reviewDoneContinue));
      await tester.pumpAndSettle();
      expect(find.text('Abrir repaso'), findsOneWidget);
    });
  });
}
