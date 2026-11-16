// Tests de `ProgressCubit` (I-07): estado inicial por defecto,
// solo lectura en F0 (sin métodos de mutación ni persistencia).

import 'package:flutter_test/flutter_test.dart';
import 'package:tukispeak/features/progress/domain/user_progress.dart';
import 'package:tukispeak/features/progress/presentation/progress_cubit.dart';

void main() {
  test('estado inicial: UserProgress por defecto', () {
    final cubit = ProgressCubit();
    expect(cubit.state, const UserProgress());
    expect(cubit.state.v, 2);
    expect(cubit.state.xp, 0);
    expect(cubit.state.coins, 50);
    expect(cubit.state.hearts, 5);
    expect(cubit.state.done, isEmpty);
  });

  test('acepta un progreso inicial inyectado', () {
    final cubit = ProgressCubit(
      initial: const UserProgress(xp: 120, coins: 75),
    );
    expect(cubit.state.xp, 120);
    expect(cubit.state.coins, 75);
  });
}
