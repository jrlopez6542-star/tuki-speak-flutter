// Bloc de carga de contenido (D-01: Bloc para máquinas de estados).
//
// Estados: `loading` → `loaded` | `error`. Lo alimenta
// [ContentRepository]; el repositorio no conoce este Bloc. La app pide
// la carga al arrancar (`main.dart` añade [ContentRequested]); ante un
// JSON corrupto o inválido el estado es error y la UI muestra la
// pantalla de error de arranque, nunca contenido parcial (PLAN-001 §D.2).

import 'package:bloc/bloc.dart';
import 'package:tukispeak/core/error/app_failure.dart';
import 'package:tukispeak/core/error/error_mapper.dart';
import 'package:tukispeak/features/content/domain/content_validator.dart';
import 'package:tukispeak/features/learn/data/content_repository.dart';

/// Eventos del [ContentBloc].
sealed class ContentEvent {
  const ContentEvent();
}

/// Pide (o reintenta) la carga del contenido desde assets.
final class ContentRequested extends ContentEvent {
  const ContentRequested();
}

/// Estados del [ContentBloc].
sealed class ContentState {
  const ContentState();
}

/// Estado inicial, antes de pedir la carga.
final class ContentInitial extends ContentState {
  const ContentInitial();
}

/// Cargando `course.json` desde assets.
final class ContentLoading extends ContentState {
  const ContentLoading();
}

/// Contenido válido y listo para usar.
final class ContentLoaded extends ContentState {
  const ContentLoaded(this.content);

  final CourseContent content;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ContentLoaded && identical(content, other.content);

  @override
  int get hashCode => content.hashCode;
}

/// La carga falló: JSON corrupto, inválido o asset ilegible.
final class ContentError extends ContentState {
  const ContentError(this.failure);

  final AppFailure failure;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ContentError &&
          failure.runtimeType == other.failure.runtimeType &&
          failure.messageEs == other.failure.messageEs;

  @override
  int get hashCode => Object.hash(failure.runtimeType, failure.messageEs);
}

/// Carga el contenido del curso y expone su estado a la UI.
class ContentBloc extends Bloc<ContentEvent, ContentState> {
  ContentBloc({required this.repository}) : super(const ContentInitial()) {
    on<ContentRequested>((event, emit) async {
      emit(const ContentLoading());
      try {
        final content = await repository.load();
        emit(ContentLoaded(content));
      } on ContentValidationException {
        // Contenido con estructura inválida: nunca arrancar a medias.
        emit(const ContentError(StorageFailure.invalidContent()));
      } catch (error) {
        // JSON corrupto (FormatException) u otro fallo de lectura.
        emit(ContentError(mapError(error)));
      }
    });
  }

  final ContentRepository repository;
}
