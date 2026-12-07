// F2-T44 (widget): gamificación visible en Inicio.
//
// Verifica: racha, protectores, meta diaria, cofre y retos visibles
// con valores coherentes con el estado (nada inventado); la entrada
// al repaso muestra las vencidas y navega a `ReviewPage`; la entrada
// a insignias navega a `BadgesPage`; el canje de protector está
// deshabilitado sin 100 XP.

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tukispeak/features/home/presentation/home_page.dart';
import 'package:tukispeak/features/progress/domain/date_utils.dart';
import 'package:tukispeak/features/progress/domain/user_progress.dart';
import 'package:tukispeak/features/progress/presentation/progress_cubit.dart';
import 'package:tukispeak/l10n/es_419.dart';

String todayKey() => dayKeyFromMs(DateTime.now().millisecondsSinceEpoch);

Map<String, dynamic> card({int due = 0, String en = 'hello'}) {
  return <String, dynamic>{
    'en': en,
    'es': 'hola',
    'kind': 'palabra',
    'lesson': 'novice-greetings',
    'ef': 2.5,
    'int': 0,
    'reps': 0,
    'due': due,
    'lapses': 0,
    'added': 0,
  };
}

Future<void> pumpHome(WidgetTester tester, ProgressCubit progress) async {
  // Viewport alto: toda la tarjeta de gamificación queda visible sin
  // desplazar (la lista mide ~1100 px con el contenido de F2).
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  await tester.pumpWidget(
    BlocProvider<ProgressCubit>.value(
      value: progress,
      child: const MaterialApp(home: HomePage()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('racha, meta, cofre y retos reflejan el estado', (tester) async {
    final today = todayKey();
    final progress = ProgressCubit(
      initial: UserProgress(
        streak: 3,
        bestStreak: 5,
        freezes: 1,
        lastDay: today,
        xp: 20,
        days: {
          today: {'xp': 20, 'n': 3, 'sum': 0, 'sec': 60},
        },
        deck: <String, dynamic>{'w:a': card(due: 0, en: 'a')},
      ),
    );
    await pumpHome(tester, progress);

    expect(find.text(Es419.streakDays(3)), findsOneWidget);
    expect(find.text(Es419.bestStreak(5)), findsOneWidget);
    expect(find.text(Es419.freezesCount(1)), findsOneWidget);
    expect(find.text(Es419.todayXp(20, 20)), findsOneWidget);
    expect(find.text(Es419.chestTitle), findsOneWidget);
    expect(find.text(Es419.chestClaim), findsOneWidget);
    expect(find.text(Es419.questsTitle), findsOneWidget);
    expect(find.text(Es419.questQ1), findsOneWidget);
    expect(find.text(Es419.questQ2), findsOneWidget);
    expect(find.text(Es419.questQ3), findsOneWidget);
    expect(find.textContaining(Es419.reviewDue(1)), findsOneWidget);
    expect(find.textContaining(Es419.badgesTitle), findsWidgets);
  });

  testWidgets('cofre bloqueado sin meta; canje deshabilitado sin 100 XP', (
    tester,
  ) async {
    final today = todayKey();
    final progress = ProgressCubit(
      initial: UserProgress(
        xp: 10,
        days: {
          today: {'xp': 10, 'n': 0, 'sum': 0},
        },
      ),
    );
    await pumpHome(tester, progress);

    expect(find.text(Es419.chestLocked), findsOneWidget);
    final chestButton = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, Es419.chestClaim),
    );
    expect(chestButton.onPressed, isNull);
    final redeemButton = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, Es419.redeemFreeze),
    );
    expect(redeemButton.onPressed, isNull);
  });

  testWidgets('tocar Abrir cofre reclama (+15 XP / +45 🪙)', (tester) async {
    final today = todayKey();
    final progress = ProgressCubit(
      initial: UserProgress(
        xp: 20,
        coins: 50,
        days: {
          today: {'xp': 20, 'n': 0, 'sum': 0},
        },
      ),
    );
    await pumpHome(tester, progress);
    await tester.tap(find.text(Es419.chestClaim));
    await tester.pumpAndSettle();

    expect(progress.state.coins, 95);
    expect(progress.state.xp, 35);
    expect(find.text(Es419.chestClaimed), findsWidgets);
  });

  testWidgets('entrada al repaso: navega a ReviewPage con vencidas', (
    tester,
  ) async {
    final progress = ProgressCubit(
      initial: UserProgress(
        deck: <String, dynamic>{
          'w:a': card(due: 0, en: 'a'),
          'w:b': card(due: 0, en: 'b'),
        },
      ),
    );
    await pumpHome(tester, progress);
    expect(find.textContaining(Es419.reviewDue(2)), findsOneWidget);

    await tester.tap(find.textContaining(Es419.reviewDue(2)));
    await tester.pumpAndSettle();
    expect(find.text(Es419.reviewTitle), findsWidgets);
    expect(find.text(Es419.reviewWhatDoesItMean), findsOneWidget);
  });

  testWidgets('sin vencidas: la entrada muestra el estado vacío y '
      'el repaso abre igual (fallback)', (tester) async {
    final progress = ProgressCubit(initial: const UserProgress());
    await pumpHome(tester, progress);
    expect(find.textContaining(Es419.reviewNoDue), findsOneWidget);

    await tester.tap(find.textContaining(Es419.reviewNoDue));
    await tester.pumpAndSettle();
    expect(find.text(Es419.reviewEmptyTitle), findsOneWidget);
  });

  testWidgets('entrada a insignias: navega a BadgesPage', (tester) async {
    final progress = ProgressCubit(
      initial: UserProgress(badges: <String, dynamic>{'first': 1}),
    );
    await pumpHome(tester, progress);
    await tester.tap(find.textContaining('Insignias (1/24)'));
    await tester.pumpAndSettle();
    expect(find.text('Primer paso'), findsOneWidget);
  });
}
