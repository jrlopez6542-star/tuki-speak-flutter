// Helper para widget tests: monta la app real con los mismos
// providers que `main.dart`, con un [ContentRepository] inyectable
// (real por defecto; falso/mock en los tests de estados).
//
// NOTA: `rootBundle.loadString` no completa dentro de `testWidgets`
// (la zona FakeAsync no entrega la respuesta del canal de assets;
// verificado 2026-11-16: se cuelga en `ContentLoading`). Por eso los
// widget tests pasan un [FakeContentRepository] con el contenido
// precargado en `setUpAll` (contexto plano, donde sí carga). La ruta
// real de carga desde assets la cubre el smoke test de integración
// (binding en vivo, async real).

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tukispeak/app/app.dart';
import 'package:tukispeak/features/content/presentation/content_bloc.dart';
import 'package:tukispeak/features/learn/data/content_repository.dart';
import 'package:tukispeak/features/learn/presentation/learn_cubit.dart';
import 'package:tukispeak/features/lesson/presentation/lesson_bloc.dart';
import 'package:tukispeak/features/progress/presentation/progress_cubit.dart';
import 'package:tukispeak/features/progress/presentation/settings_cubit.dart';

/// Repositorio falso que devuelve contenido ya cargado (sin assets).
class FakeContentRepository implements ContentRepository {
  FakeContentRepository(this.content);

  final CourseContent content;

  @override
  Future<CourseContent> load() async => content;
}

/// Carga el contenido real desde assets. Solo en contexto plano
/// (`setUpAll`, tests unitarios): NO dentro de `testWidgets`.
Future<CourseContent> loadRealContent() => ContentRepository().load();

/// Monta [App] con los providers de producción.
///
/// Si [loadContent] es false, no se añade [ContentRequested] al
/// arrancar (el test controla cuándo se pide la carga).
Future<void> pumpApp(
  WidgetTester tester, {
  ContentRepository? repository,
  bool loadContent = true,
}) async {
  await tester.pumpWidget(
    MultiBlocProvider(
      providers: [
        BlocProvider<SettingsCubit>(create: (_) => SettingsCubit()),
        BlocProvider<ProgressCubit>(create: (_) => ProgressCubit()),
        BlocProvider<ContentBloc>(
          create: (_) {
            final bloc = ContentBloc(
              repository: repository ?? ContentRepository(),
            );
            if (loadContent) bloc.add(const ContentRequested());
            return bloc;
          },
        ),
        BlocProvider<LearnCubit>(create: (_) => LearnCubit()),
        BlocProvider<LessonBloc>(create: (_) => LessonBloc()),
      ],
      child: const App(),
    ),
  );
}

/// Viewport alto para que `ListView.builder` construya las 17 tarjetas
/// de Aprender (con 800×600 solo caben ~3). Llamar antes de [pumpApp].
void setTallSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 2800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}
