// Cubit de progreso (D-01: Cubit para estados simples).
//
// Núcleo de `S` de la PWA (contrato D-05): el estado ES [UserProgress].
// En F0 solo vive en memoria y es SOLO LECTURA: no hay persistencia
// local (`shared_preferences` es F1, D-04) ni escritura en nube
// (Firestore es F2). Por eso no expone métodos de mutación todavía;
// F1 añadirá la escritura local y F2 la sincronización, sin cambiar
// el modelo.

import 'package:bloc/bloc.dart';
import 'package:tukispeak/features/progress/domain/user_progress.dart';

/// Progreso del usuario en memoria, solo lectura en F0.
class ProgressCubit extends Cubit<UserProgress> {
  /// [initial] permite inyectar un progreso en tests; por defecto, el
  /// estado inicial por defecto (`UserProgress()` con valores a cero).
  ProgressCubit({UserProgress? initial})
    : super(initial ?? const UserProgress());
}
