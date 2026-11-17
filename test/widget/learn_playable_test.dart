// F1-T24 (ACCEPTANCE-001): Aprender — solo `novice-greetings` abre
// la lección; `courtesy`/`survival` y u1–u16 no abren.
//
// El contenido real se precarga en `setUpAll` y se inyecta con
// [FakeContentRepository]: `rootBundle` no completa dentro de
// `testWidgets` (ver `test_helpers.dart`).

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tukispeak/features/learn/data/content_repository.dart';
import 'package:tukispeak/features/lesson/presentation/lesson_page.dart';
import 'package:tukispeak/features/progress/domain/user_progress.dart';
import 'package:tukispeak/features/progress/presentation/progress_cubit.dart';
import 'package:tukispeak/l10n/es_419.dart';

import '../test_helpers.dart';

void main() {
  late CourseContent realContent;

  setUpAll(() async {
    realContent = await loadRealContent();
  });

  /// Abre Aprender y selecciona la unidad [unitIndex] (0 = u0).
  Future<void> selectUnit(WidgetTester tester, int unitIndex) async {
    await tester.tap(find.byIcon(Icons.school_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.text(realContent.units[unitIndex].title));
    await tester.pumpAndSettle();
  }

  testWidgets('F1-T24: tap en greetings abre la lección', (tester) async {
    setTallSurface(tester);
    await pumpApp(tester, repository: FakeContentRepository(realContent));
    await tester.pumpAndSettle();

    await selectUnit(tester, 0);

    // La fila jugable se marca con «Empezar» y sin candado.
    expect(find.text(Es419.learnLessonPlay), findsOneWidget);
    expect(find.byIcon(Icons.lock_outline), findsNWidgets(2));

    await tester.tap(find.text(realContent.units[0].lessons[0].title));
    await tester.pumpAndSettle();

    expect(find.byType(LessonPage), findsOneWidget);
  });

  testWidgets('F1-T24: tap en courtesy bloqueada no abre lección', (
    tester,
  ) async {
    setTallSurface(tester);
    await pumpApp(tester, repository: FakeContentRepository(realContent));
    await tester.pumpAndSettle();

    await selectUnit(tester, 0);

    // `courtesy` está bloqueada (greetings sin hacer): candado.
    await tester.tap(find.text(realContent.units[0].lessons[1].title));
    await tester.pumpAndSettle();

    expect(find.byType(LessonPage), findsNothing);
    expect(find.text(Es419.learnComingSoon), findsWidgets);
  });

  testWidgets('F1-T24: tap en survival bloqueada no abre lección', (
    tester,
  ) async {
    setTallSurface(tester);
    await pumpApp(tester, repository: FakeContentRepository(realContent));
    await tester.pumpAndSettle();

    await selectUnit(tester, 0);

    await tester.tap(find.text(realContent.units[0].lessons[2].title));
    await tester.pumpAndSettle();

    expect(find.byType(LessonPage), findsNothing);
    expect(find.text(Es419.learnComingSoon), findsWidgets);
  });

  testWidgets(
    'F1-T24: courtesy desbloqueada (greetings hecha) sigue sin abrir',
    (tester) async {
      setTallSurface(tester);
      final progress = ProgressCubit(
        initial: const UserProgress(
          done: {
            'novice-greetings': {'times': 1, 'best': 90, 'last': 0},
          },
        ),
      );
      await pumpApp(
        tester,
        repository: FakeContentRepository(realContent),
        progressCubit: progress,
      );
      await tester.pumpAndSettle();

      await selectUnit(tester, 0);

      // Desbloqueada: ya sin candado, pero sigue «Próximamente»
      // (F1-D-07: visible, no jugable).
      expect(find.byIcon(Icons.lock_outline), findsOneWidget);
      expect(find.text(Es419.learnLessonPlay), findsOneWidget);

      await tester.tap(find.text(realContent.units[0].lessons[1].title));
      await tester.pumpAndSettle();

      expect(find.byType(LessonPage), findsNothing);
    },
  );

  testWidgets('F1-T24: tap en una lección de u1 no abre lección', (
    tester,
  ) async {
    setTallSurface(tester);
    await pumpApp(tester, repository: FakeContentRepository(realContent));
    await tester.pumpAndSettle();

    await selectUnit(tester, 1);

    // u1: sus 3 lecciones «Próximamente», ninguna con «Empezar».
    expect(find.text(Es419.learnLessonPlay), findsNothing);

    await tester.tap(find.text(realContent.units[1].lessons[0].title));
    await tester.pumpAndSettle();

    expect(find.byType(LessonPage), findsNothing);
  });
}
