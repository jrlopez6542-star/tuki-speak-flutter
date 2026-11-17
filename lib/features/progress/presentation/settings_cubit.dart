import 'package:bloc/bloc.dart';

/// Ajustes de la app (núcleo de `S.settings` en la PWA, sin claves).
///
/// Valores por defecto F0: velocidad de voz 0.9, nivel `novice`,
/// placement omitido y modo libre desactivado.
class AppSettings {
  const AppSettings({
    this.rate = 0.9,
    this.learnerLevel = 'novice',
    this.placement = 'skipped',
    this.freeMode = false,
  });

  /// Velocidad de la voz modelo (0.9 normal; lenta = 0.9 × 0.6
  /// = 0.54, como la PWA).
  final double rate;

  /// Nivel del aprendiz (`novice` en F0/F1).
  final String learnerLevel;

  /// Estado del placement: `skipped` | `done` | `pending`.
  final String placement;

  /// Modo libre (sin placement) activado o no.
  final bool freeMode;

  AppSettings copyWith({
    double? rate,
    String? learnerLevel,
    String? placement,
    bool? freeMode,
  }) {
    return AppSettings(
      rate: rate ?? this.rate,
      learnerLevel: learnerLevel ?? this.learnerLevel,
      placement: placement ?? this.placement,
      freeMode: freeMode ?? this.freeMode,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppSettings &&
          rate == other.rate &&
          learnerLevel == other.learnerLevel &&
          placement == other.placement &&
          freeMode == other.freeMode;

  @override
  int get hashCode => Object.hash(rate, learnerLevel, placement, freeMode);
}

/// Cubit simple de ajustes (D-01: Cubit para estados simples).
///
/// En F0 solo vive en memoria; la persistencia local llega en F1
/// (`shared_preferences`, clave `tuki_flutter.v1`). No toca
/// `progress_cubit.dart` (otro agente).
class SettingsCubit extends Cubit<AppSettings> {
  SettingsCubit() : super(const AppSettings());

  void update(AppSettings settings) => emit(settings);

  void updateRate(double rate) => emit(state.copyWith(rate: rate));

  void updateLearnerLevel(String level) =>
      emit(state.copyWith(learnerLevel: level));

  void updatePlacement(String placement) =>
      emit(state.copyWith(placement: placement));

  void updateFreeMode(bool freeMode) =>
      emit(state.copyWith(freeMode: freeMode));
}
