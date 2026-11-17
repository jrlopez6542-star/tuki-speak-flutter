// Cubit de Aprender (D-01: Cubit para estados simples).
//
// En F0 solo guarda la unidad seleccionada en la lista de Aprender
// (para mostrar su guía). Ninguna lección es jugable en F0: no hay
// estado de lección, cola ni puntuación aquí (eso es F1).

import 'package:bloc/bloc.dart';

/// Estado de Aprender: la unidad seleccionada, si hay alguna.
class LearnState {
  const LearnState({this.selectedUnitId});

  /// ID de la unidad seleccionada (`u0`–`u16`), o `null`.
  final String? selectedUnitId;

  bool isSelected(String unitId) => selectedUnitId == unitId;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LearnState && selectedUnitId == other.selectedUnitId;

  @override
  int get hashCode => selectedUnitId.hashCode;
}

/// Cubit simple de Aprender.
class LearnCubit extends Cubit<LearnState> {
  LearnCubit() : super(const LearnState());

  /// Selecciona una unidad; tocar la misma la deselecciona.
  void selectUnit(String unitId) {
    emit(
      LearnState(
        selectedUnitId: state.selectedUnitId == unitId ? null : unitId,
      ),
    );
  }

  /// Quita la selección.
  void clearSelection() => emit(const LearnState());
}
