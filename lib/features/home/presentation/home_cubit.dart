import 'package:bloc/bloc.dart';
import 'package:tukispeak/l10n/es_419.dart';

/// Estado de Inicio: saludo según la hora del día.
class HomeState {
  const HomeState({required this.greeting});

  final String greeting;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HomeState && greeting == other.greeting;

  @override
  int get hashCode => greeting.hashCode;
}

/// Cubit simple de Inicio (D-01: Cubit para estados simples).
class HomeCubit extends Cubit<HomeState> {
  HomeCubit({DateTime? now})
    : super(HomeState(greeting: greetingFor(now ?? DateTime.now())));

  /// Saludo según la hora: mañana / tarde / noche.
  static String greetingFor(DateTime now) {
    final int hour = now.hour;
    if (hour < 12) return Es419.greetingMorning;
    if (hour < 19) return Es419.greetingAfternoon;
    return Es419.greetingEvening;
  }
}
