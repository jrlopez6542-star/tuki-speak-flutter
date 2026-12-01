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
//
// F1-6: `pumpApp` también registra [TtsService] y [SpeechService]
// (los mismos `RepositoryProvider` que `main.dart`) y construye el
// [LessonBloc] con el repositorio inyectado (sin esto, el Bloc usaría
// el `ContentRepository` real y se colgaría en `rootBundle` al
// arrancar una lección). I-F1-04c: también registra [VoiceAudioCache]
// (misma razón: los widgets leen el modelo por la caché). Con
// [lessonId] la home es la [LessonPage] de esa lección en vez de la
// [App] (los tests de lección no pasan por la navegación de Aprender;
// el cableado Aprender → lección es I-F1-08).

import 'dart:async';
import 'dart:math';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tukispeak/app/app.dart';
import 'package:tukispeak/core/audio/score_speech.dart';
import 'package:tukispeak/core/audio/speech_service.dart';
import 'package:tukispeak/core/audio/tts_service.dart';
import 'package:tukispeak/core/audio/voice_audio_cache.dart';
import 'package:tukispeak/core/auth/auth_repository.dart';
import 'package:tukispeak/features/account/presentation/auth_cubit.dart';
import 'package:tukispeak/features/account/presentation/sync_cubit.dart';
import 'package:tukispeak/features/content/presentation/content_bloc.dart';
import 'package:tukispeak/features/learn/data/content_repository.dart';
import 'package:tukispeak/features/learn/presentation/learn_cubit.dart';
import 'package:tukispeak/features/lesson/presentation/lesson_bloc.dart';
import 'package:tukispeak/features/lesson/presentation/lesson_page.dart';
import 'package:tukispeak/features/progress/presentation/progress_cubit.dart';
import 'package:tukispeak/features/progress/presentation/settings_cubit.dart';
import 'package:tukispeak/l10n/es_419.dart';

import 'core/sync/fakes.dart';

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

/// TTS falso: registra las lecturas pedidas (texto, idioma, rate) y
/// las paradas, sin plataforma real.
class FakeTtsService implements TtsService {
  /// Lecturas pedidas, en orden: `(texto, idioma, rate)`.
  final List<({String text, String language, double rate})> speaks = [];

  /// Veces que se llamó a `stop()`.
  int stopCalls = 0;

  @override
  Future<void> speak(
    String text, {
    String language = 'en-US',
    double rate = 0.9,
  }) async {
    speaks.add((text: text, language: language, rate: rate));
  }

  @override
  Future<void> stop() async {
    stopCalls++;
  }
}

/// Caché de audio falsa (I-F1-04c): registra las lecturas pedidas
/// (texto, idioma, rate) y las paradas, sin plataforma real. Misma
/// forma que [FakeTtsService] para que las aserciones de habla del
/// modelo se trasladen tal cual (`cache.speaks` en vez de
/// `tts.speaks`); un hit de caché NO llama a [TtsService.speak], así
/// que `FakeTtsService.speaks` debe quedar vacío en los widget tests
/// de lección.
class FakeVoiceAudioCache implements VoiceAudioCache {
  /// Lecturas pedidas, en orden: `(texto, idioma, rate)`.
  final List<({String text, String language, double rate})> speaks = [];

  /// Veces que se llamó a `stop()`.
  int stopCalls = 0;

  @override
  Future<void> speak(
    String text, {
    String language = 'en-US',
    double rate = 0.9,
  }) async {
    speaks.add((text: text, language: language, rate: rate));
  }

  @override
  Future<void> stop() async {
    stopCalls++;
  }
}

/// Reconocimiento falso: captura los callbacks de `listen()`; el test
/// decide cuándo llega un resultado o un error. Mismo contrato que el
/// `FakeSpeechService` de `lesson_bloc_test.dart` (definido allí de
/// forma local; este es el compartido para los widget tests).
class FakeSpeechService implements SpeechService {
  FakeSpeechService({this.initializeResult = true});

  bool initializeResult;
  bool initializeCalled = false;
  int listenCalls = 0;
  int cancelCalls = 0;
  void Function(SpeechListenResult result)? _onResult;
  void Function(SpeechError error)? _onError;

  @override
  bool isAvailable = true;

  @override
  bool isListening = false;

  @override
  Future<bool> initialize() async {
    initializeCalled = true;
    return initializeResult;
  }

  @override
  Future<void> listen({
    required void Function(SpeechListenResult result) onResult,
    void Function(SpeechError error)? onError,
  }) async {
    listenCalls++;
    _onResult = onResult;
    _onError = onError;
  }

  @override
  Future<void> stop() async {}

  @override
  Future<void> cancel() async {
    cancelCalls++;
  }

  @override
  Future<List<SpeechLocale>> locales() async => const [];

  /// Entrega una transcripción final al Bloc (como si el usuario
  /// hubiera hablado).
  void deliver(String transcript) {
    _onResult?.call(
      SpeechListenResult(
        alternatives: [SpeechAlternative(transcript: transcript)],
        isFinal: true,
      ),
    );
  }

  /// Entrega un error del reconocedor al Bloc.
  void fail(SpeechError error) => _onError?.call(error);
}

/// Repositorio de Auth falso para widget tests y tests de [AuthCubit]
/// (F2-3, F2-T27…F2-T29): sin Firebase real, sin Firestore, sin red.
///
/// Replica las validaciones del lado del cliente de [AuthFirebase]
/// (correo/contraseña obligatorios, mínimo 6 caracteres al crear) para
/// que los widget tests vean los mismos errores es-419 que en
/// producción. Los métodos NO emiten por el stream (el [AuthCubit]
/// emite desde el valor devuelto); para pilotar el stream se usan
/// [signInAs]/[signOutAs]. [errorToThrow] es de un solo uso: el próximo
/// método que falle lo lanza y lo limpia.
/// [calls] registra cada llamada (sin contar la suscripción al stream,
/// que no es una llamada a Firebase): F2-T41 afirma que sin sesión la
/// app no llama a nada de Auth salvo suscribirse.
class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({AppUser? initialUser}) : _currentUser = initialUser;

  final StreamController<AppUser?> _controller =
      StreamController<AppUser?>.broadcast();

  AppUser? _currentUser;

  /// Llamadas recibidas, en orden.
  final List<String> calls = <String>[];

  /// Error de un solo uso para el próximo método que falle.
  Object? errorToThrow;

  /// Emite [user] por el stream (sesión iniciada externamente).
  void signInAs(AppUser user) {
    _currentUser = user;
    _controller.add(user);
  }

  /// Emite `null` por el stream (sesión cerrada externamente).
  void signOutAs() {
    _currentUser = null;
    _controller.add(null);
  }

  Object? _takeError() {
    final error = errorToThrow;
    errorToThrow = null;
    return error;
  }

  @override
  Stream<AppUser?> authStateChanges() {
    calls.add('authStateChanges');
    return _controller.stream;
  }

  @override
  AppUser? get currentUser => _currentUser;

  @override
  Future<AppUser> signUpWithEmail({
    required String email,
    required String password,
  }) async {
    calls.add('signUpWithEmail');
    final error = _takeError();
    if (error != null) throw error;
    if (email.trim().isEmpty) {
      throw const AuthException('auth/missing-email');
    }
    if (password.isEmpty) {
      throw const AuthException('auth/missing-password');
    }
    if (password.length < 6) {
      throw const AuthException('auth/weak-password');
    }
    final user = AppUser(
      uid: 'fake-${email.trim()}',
      email: email.trim(),
      displayName: null,
      emailVerified: false,
      providerId: 'password',
    );
    _currentUser = user;
    return user;
  }

  @override
  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    calls.add('signInWithEmail');
    final error = _takeError();
    if (error != null) throw error;
    if (email.trim().isEmpty) {
      throw const AuthException('auth/missing-email');
    }
    if (password.isEmpty) {
      throw const AuthException('auth/missing-password');
    }
    final user = AppUser(
      uid: 'fake-${email.trim()}',
      email: email.trim(),
      displayName: null,
      emailVerified: false,
      providerId: 'password',
    );
    _currentUser = user;
    return user;
  }

  @override
  Future<AppUser> signInWithGoogle() async {
    calls.add('signInWithGoogle');
    final error = _takeError();
    if (error != null) throw error;
    const user = AppUser(
      uid: 'fake-google-1',
      email: 'google@example.com',
      displayName: 'Google User',
      emailVerified: true,
      providerId: 'google.com',
    );
    _currentUser = user;
    return user;
  }

  @override
  Future<void> sendPasswordReset({required String email}) async {
    calls.add('sendPasswordReset');
    final error = _takeError();
    if (error != null) throw error;
    if (email.trim().isEmpty) {
      throw const AuthException('auth/missing-email');
    }
  }

  @override
  Future<void> sendEmailVerification() async {
    calls.add('sendEmailVerification');
    final error = _takeError();
    if (error != null) throw error;
    if (_currentUser == null) {
      throw const AuthException('auth/user-token-expired');
    }
  }

  @override
  Future<AppUser?> reloadUser() async {
    calls.add('reloadUser');
    final error = _takeError();
    if (error != null) throw error;
    return _currentUser;
  }

  @override
  Future<void> signOut() async {
    calls.add('signOut');
    final error = _takeError();
    if (error != null) throw error;
    _currentUser = null;
  }
}

/// Monta [App] con los providers de producción (o la [LessonPage] de
/// [lessonId] si se pasa).
///
/// Si [loadContent] es false, no se añade [ContentRequested] al
/// arrancar (el test controla cuándo se pide la carga).
/// [ttsService]/[speechService]/[voiceAudioCache] se registran como
/// `RepositoryProvider` (como en `main.dart`) y se inyectan en el
/// [LessonBloc]; sin ellos se usan fakes silenciosos. [lessonBloc]
/// permite inyectar un Bloc ya construido; sin él se crea uno con el
/// repositorio, los servicios de voz, el [progressCubit] y
/// [lessonRandom] dados (semilla fija para un barajado reproducible).
/// [progressCubit] se comparte entre el provider y el Bloc; sin él se
/// crea uno en memoria. [authCubit] es el Cubit de sesión (F2-3); sin
/// él se crea uno con [FakeAuthRepository] sin sesión (la app real lo
/// crea en `main.dart` con [AuthFirebase]). [syncCubit] es el Cubit de
/// sincronización (I-F2-04); sin él se crea uno con
/// [FakeSyncRepository] (la app real lo crea con [SyncFirestore]).
Future<void> pumpApp(
  WidgetTester tester, {
  ContentRepository? repository,
  bool loadContent = true,
  TtsService? ttsService,
  SpeechService? speechService,
  VoiceAudioCache? voiceAudioCache,
  LessonBloc? lessonBloc,
  ProgressCubit? progressCubit,
  AuthCubit? authCubit,
  SyncCubit? syncCubit,
  Random? lessonRandom,
  String? lessonId,
}) async {
  final tts = ttsService ?? FakeTtsService();
  final speech = speechService ?? FakeSpeechService();
  final cache = voiceAudioCache ?? FakeVoiceAudioCache();
  final progress = progressCubit ?? ProgressCubit();
  final auth = authCubit ?? AuthCubit(repository: FakeAuthRepository());
  final sync =
      syncCubit ??
      SyncCubit(
        repository: FakeSyncRepository(),
        authCubit: auth,
        progressCubit: progress,
        connectivityChanges: const Stream<List<ConnectivityResult>>.empty(),
      );
  await tester.pumpWidget(
    MultiRepositoryProvider(
      providers: [
        RepositoryProvider<TtsService>.value(value: tts),
        RepositoryProvider<SpeechService>.value(value: speech),
        RepositoryProvider<VoiceAudioCache>.value(value: cache),
      ],
      child: MultiBlocProvider(
        providers: [
          BlocProvider<SettingsCubit>(create: (_) => SettingsCubit()),
          BlocProvider<AuthCubit>.value(value: auth),
          BlocProvider<ProgressCubit>.value(value: progress),
          BlocProvider<SyncCubit>.value(value: sync),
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
          BlocProvider<LessonBloc>.value(
            value:
                lessonBloc ??
                LessonBloc(
                  contentRepository: repository ?? ContentRepository(),
                  speechService: speech,
                  ttsService: tts,
                  voiceAudioCache: cache,
                  progressCubit: progress,
                  random: lessonRandom,
                ),
          ),
        ],
        child: lessonId == null
            ? const App()
            : MaterialApp(home: _LessonTestHost(lessonId: lessonId)),
      ),
    ),
  );
}

/// Host de test para [LessonPage]: la empuja sobre una página vacía
/// para que los `pop` de la lección (salir, victoria, sin vidas)
/// tengan a dónde volver — una página como `home` no se puede cerrar.
class _LessonTestHost extends StatefulWidget {
  const _LessonTestHost({required this.lessonId});

  final String lessonId;

  @override
  State<_LessonTestHost> createState() => _LessonTestHostState();
}

class _LessonTestHostState extends State<_LessonTestHost> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Navigator.of(context).push(LessonPage.route(widget.lessonId));
    });
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: Text(Es419.appTitle)));
  }
}

/// Viewport alto para que `ListView.builder` construya las 17 tarjetas
/// de Aprender (con 800×600 solo caben ~3). Llamar antes de [pumpApp].
void setTallSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 2800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}
