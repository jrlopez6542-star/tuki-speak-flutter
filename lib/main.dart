import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tukispeak/app/app.dart';
import 'package:tukispeak/features/content/presentation/content_bloc.dart';
import 'package:tukispeak/features/learn/data/content_repository.dart';
import 'package:tukispeak/features/learn/presentation/learn_cubit.dart';
import 'package:tukispeak/features/lesson/presentation/lesson_bloc.dart';
import 'package:tukispeak/features/progress/presentation/progress_cubit.dart';
import 'package:tukispeak/features/progress/presentation/settings_cubit.dart';

/// Solo bootstrap: repositorios/cubits en `MultiBlocProvider` + [App].
///
/// Nada de UI ni lógica aquí. El contenido se carga al arrancar
/// (`ContentRequested`): Aprender lista las 17 unidades desde JSON.
/// [LessonBloc] es solo el esqueleto de F0 (PLAN-001 §B.3).
void main() {
  final contentRepository = ContentRepository();
  runApp(
    MultiBlocProvider(
      providers: [
        BlocProvider<SettingsCubit>(create: (_) => SettingsCubit()),
        BlocProvider<ProgressCubit>(create: (_) => ProgressCubit()),
        BlocProvider<ContentBloc>(
          create: (_) =>
              ContentBloc(repository: contentRepository)
                ..add(const ContentRequested()),
        ),
        BlocProvider<LearnCubit>(create: (_) => LearnCubit()),
        BlocProvider<LessonBloc>(create: (_) => LessonBloc()),
      ],
      child: const App(),
    ),
  );
}
