// Tests de `LearnCubit` (I-07).

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tukispeak/features/learn/presentation/learn_cubit.dart';

void main() {
  blocTest<LearnCubit, LearnState>(
    'estado inicial: sin selección',
    build: () => LearnCubit(),
    verify: (cubit) => expect(cubit.state.selectedUnitId, isNull),
  );

  blocTest<LearnCubit, LearnState>(
    'selectUnit: selecciona la unidad',
    build: () => LearnCubit(),
    act: (cubit) => cubit.selectUnit('u0'),
    expect: () => [const LearnState(selectedUnitId: 'u0')],
  );

  blocTest<LearnCubit, LearnState>(
    'selectUnit dos veces: la segunda deselecciona',
    build: () => LearnCubit(),
    act: (cubit) {
      cubit.selectUnit('u3');
      cubit.selectUnit('u3');
    },
    expect: () => [const LearnState(selectedUnitId: 'u3'), const LearnState()],
  );

  blocTest<LearnCubit, LearnState>(
    'clearSelection: quita la selección',
    build: () => LearnCubit(),
    act: (cubit) {
      cubit.selectUnit('u1');
      cubit.clearSelection();
    },
    expect: () => [const LearnState(selectedUnitId: 'u1'), const LearnState()],
  );
}
