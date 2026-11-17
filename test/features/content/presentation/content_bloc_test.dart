// Tests de `ContentBloc` (I-07): transiciones loading → loaded/error
// con `blocTest`, con el repositorio mockeado (mocktail).

import 'dart:io';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:tukispeak/core/error/app_failure.dart';
import 'package:tukispeak/features/content/domain/content_validator.dart';
import 'package:tukispeak/features/content/presentation/content_bloc.dart';
import 'package:tukispeak/features/learn/data/content_repository.dart';

class MockContentRepository extends Mock implements ContentRepository {}

Future<CourseContent> loadRealContent() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  return ContentRepository().load();
}

void main() {
  late MockContentRepository repository;
  late CourseContent realContent;

  setUpAll(() async {
    realContent = await loadRealContent();
  });

  setUp(() {
    repository = MockContentRepository();
  });

  blocTest<ContentBloc, ContentState>(
    'estado inicial: ContentInitial',
    build: () => ContentBloc(repository: repository),
    verify: (bloc) => expect(bloc.state, const ContentInitial()),
  );

  blocTest<ContentBloc, ContentState>(
    'ContentRequested con repo válido: loading → loaded (17 unidades)',
    setUp: () {
      when(() => repository.load()).thenAnswer((_) async => realContent);
    },
    build: () => ContentBloc(repository: repository),
    act: (bloc) => bloc.add(const ContentRequested()),
    expect: () => [
      const ContentLoading(),
      isA<ContentLoaded>().having(
        (state) => state.content.units.length,
        'units',
        17,
      ),
    ],
  );

  blocTest<ContentBloc, ContentState>(
    'repo con contenido inválido: loading → error de contenido',
    setUp: () {
      when(
        () => repository.load(),
      ).thenThrow(const ContentValidationException(['contentVersion: falta']));
    },
    build: () => ContentBloc(repository: repository),
    act: (bloc) => bloc.add(const ContentRequested()),
    expect: () => [
      const ContentLoading(),
      isA<ContentError>().having(
        (state) => state.failure,
        'failure',
        isA<StorageFailure>(),
      ),
    ],
  );

  blocTest<ContentBloc, ContentState>(
    'repo sin red: loading → error de red reintentable',
    setUp: () {
      when(() => repository.load()).thenThrow(const SocketException('sin red'));
    },
    build: () => ContentBloc(repository: repository),
    act: (bloc) => bloc.add(const ContentRequested()),
    expect: () => [
      const ContentLoading(),
      isA<ContentError>()
          .having((state) => state.failure, 'failure', isA<NetworkFailure>())
          .having((state) => state.failure.retryable, 'retryable', isTrue),
    ],
  );

  blocTest<ContentBloc, ContentState>(
    'reintento tras error: segunda carga en verde',
    setUp: () {
      var calls = 0;
      when(() => repository.load()).thenAnswer((_) async {
        calls++;
        if (calls == 1) throw const SocketException('sin red');
        return realContent;
      });
    },
    build: () => ContentBloc(repository: repository),
    act: (bloc) {
      bloc.add(const ContentRequested());
      bloc.add(const ContentRequested());
    },
    expect: () => [
      const ContentLoading(),
      isA<ContentError>(),
      const ContentLoading(),
      isA<ContentLoaded>(),
    ],
  );
}
