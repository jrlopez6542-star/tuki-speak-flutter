import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tukispeak/app/app.dart';
import 'package:tukispeak/core/audio/speech_service.dart';
import 'package:tukispeak/core/audio/speech_stt.dart';
import 'package:tukispeak/core/audio/tts_flutter.dart';
import 'package:tukispeak/core/audio/tts_service.dart';
import 'package:tukispeak/core/audio/voice_audio_cache.dart';
import 'package:tukispeak/core/audio/voice_audio_cache_impl.dart';
import 'package:tukispeak/core/auth/auth_firebase.dart';
import 'package:tukispeak/core/auth/auth_repository.dart';
import 'package:tukispeak/core/config/env.dart';
import 'package:tukispeak/core/config/firebase_options.dart';
import 'package:tukispeak/core/storage/local_store_prefs.dart';
import 'package:tukispeak/core/storage/local_store_sqflite.dart';
import 'package:tukispeak/core/storage/migrate_prefs_to_sqflite.dart';
import 'package:tukispeak/core/sync/sync_firestore.dart';
import 'package:tukispeak/core/sync/sync_meta_store.dart';
import 'package:tukispeak/core/sync/sync_repository.dart';
import 'package:tukispeak/features/account/presentation/auth_cubit.dart';
import 'package:tukispeak/features/account/presentation/sync_cubit.dart';
import 'package:tukispeak/features/content/presentation/content_bloc.dart';
import 'package:tukispeak/features/learn/data/content_repository.dart';
import 'package:tukispeak/features/learn/presentation/learn_cubit.dart';
import 'package:tukispeak/features/lesson/presentation/lesson_bloc.dart';
import 'package:tukispeak/features/progress/presentation/progress_cubit.dart';
import 'package:tukispeak/features/progress/presentation/settings_cubit.dart';
import 'package:tukispeak/l10n/es_419.dart';

/// Solo bootstrap: repositorios/cubits en `MultiBlocProvider` + [App].
///
/// Nada de UI ni lógica aquí. El contenido se carga al arrancar
/// (`ContentRequested`): Aprender lista las 17 unidades desde JSON.
/// [LessonBloc] es el motor completo de lección (F1-5): ejecuta la cola
/// con `prepareLessonQueue`, coordina `SpeechService` (inicialización al
/// primer ejercicio de voz, modo escucha si falla), `VoiceAudioCache.stop()`
/// + `TtsService.stop()` al salir (I-F1-04c: el habla del modelo pasa por
/// la caché —la leen los widgets— y el Bloc para ambos al cerrar, para
/// que no quede audio sonando), y las vidas en `ProgressCubit`
/// (`hearts`/`heartTs`).
/// [TtsService] se registra con su implementación de dispositivo
/// ([TtsFlutter], F1-3); tras I-F1-04c ningún widget lo usa para hablar
/// (el habla en vivo solo vive como fallback dentro de
/// [VoiceAudioCacheImpl]); el Bloc lo conserva y lo para al salir.
/// [SpeechService] se registra con su implementación de dispositivo
/// ([SpeechStt], F1-4, C-6); ningún widget lo consume aún (lo hará
/// I-F1-05 con el motor de lección).
/// [VoiceAudioCache] se registra con su implementación
/// ([VoiceAudioCacheImpl], F1-4b, solo voz online + caché) y se inyecta
/// en el [LessonBloc] (I-F1-04c) y en los widgets de lección, que leen
/// el modelo a través de ella (`learn`/`quiz`/`speak`/`shadow`/`order`
/// + feedback, incluido el modo escucha).
/// [ProgressCubit] carga el progreso guardado al arrancar desde el
/// almacén estructurado (`LocalStoreSqflite`, F2) y guarda en cada
/// mutación (blob + tablas derivadas en una transacción). Antes del
/// primer `load()` se ejecuta la migración única desde
/// `shared_preferences` (clave `tuki_flutter.v1`, I-F2-07): si la
/// migración no se completa (cuarentena, versión más nueva o fallo),
/// el Cubit arranca con el estado vacío solo en memoria y las
/// escrituras suspendidas (`writesSuspended`) hasta que el usuario
/// decida en el aviso que muestra [App].
/// [AuthCubit] registra la sesión Firebase (F2-3): [AuthRepository] es
/// [AuthFirebase] (correo/contraseña + Google). Sin sesión no hay
/// llamadas a Firestore (F2-T41): Auth no conoce Firestore.
/// [SyncCubit] (F2-4) escucha al [AuthCubit] y al [ProgressCubit]:
/// al entrar una sesión corre `cloudFirstSync`; cada mutación local
/// marca `dirty` y programa el push (debounce 8 s / mínimo 45 s); el
/// diálogo de otra cuenta y el «Sincronizar ahora» viven en la página
/// de cuenta. El [ProgressCubit] recibe también el almacén
/// prefs (`store: prefs`) solo para que `wipeLocal()` pueda borrar las
/// claves prefs de respaldo; sus lecturas/escrituras normales siguen
/// usando el almacén estructurado.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // F2-2: Firebase del flavor activo, antes de cualquier uso. La
  // guarda de projectId falla explícito si el build mezclara flavors
  // (p. ej. JSON de prod en un build dev): nunca se sincroniza contra
  // el proyecto equivocado en silencio (PLAN-001 §B.7, F2-T50).
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  final actualProjectId = Firebase.app().options.projectId;
  if (actualProjectId != Env.expectedProjectId) {
    throw StateError(
      'Firebase projectId inesperado: $actualProjectId '
      '(flavor ${Env.flavor} espera ${Env.expectedProjectId}). '
      'Revisa el google-services.json del flavor activo.',
    );
  }
  final prefs = LocalStorePrefs();
  final structuredStore = LocalStoreSqflite();
  await structuredStore.open();
  final migration = await migratePrefsToSqflite(
    prefs: prefs,
    store: structuredStore,
  );
  final needsAttention =
      migration.outcome == MigrationOutcome.quarantined ||
      migration.outcome == MigrationOutcome.notMigratedNewerVersion ||
      migration.outcome == MigrationOutcome.failed;
  final backupInfo = await _readBackupInfo(prefs);
  final contentRepository = ContentRepository();
  runApp(
    MultiRepositoryProvider(
      providers: [
        RepositoryProvider<TtsService>(create: (_) => TtsFlutter()),
        RepositoryProvider<SpeechService>(create: (_) => SpeechStt()),
        RepositoryProvider<VoiceAudioCache>(
          create: (_) => VoiceAudioCacheImpl(),
        ),
        RepositoryProvider<AuthRepository>(create: (_) => AuthFirebase()),
        RepositoryProvider<SyncRepository>(
          create: (_) => SyncFirestore(
            gateway: FirestoreGatewayImpl(FirebaseFirestore.instance),
            metaStore: SharedPrefsSyncMetaStore(),
            connectivity: ConnectivityCheckerImpl(),
            scheduler: TimerSyncScheduler(),
          ),
        ),
      ],
      child: MultiBlocProvider(
        providers: [
          BlocProvider<SettingsCubit>(create: (_) => SettingsCubit()),
          BlocProvider<AuthCubit>(
            create: (context) =>
                AuthCubit(repository: context.read<AuthRepository>()),
          ),
          BlocProvider<ProgressCubit>(
            create: (_) {
              final cubit = ProgressCubit(
                store: prefs,
                structuredStore: structuredStore,
                writesSuspended: needsAttention,
              );
              unawaited(cubit.load());
              return cubit;
            },
          ),
          BlocProvider<SyncCubit>(
            create: (context) => SyncCubit(
              repository: context.read<SyncRepository>(),
              authCubit: context.read<AuthCubit>(),
              progressCubit: context.read<ProgressCubit>(),
            ),
          ),
          BlocProvider<ContentBloc>(
            create: (_) =>
                ContentBloc(repository: contentRepository)
                  ..add(const ContentRequested()),
          ),
          BlocProvider<LearnCubit>(create: (_) => LearnCubit()),
          BlocProvider<LessonBloc>(
            create: (context) => LessonBloc(
              contentRepository: contentRepository,
              speechService: context.read<SpeechService>(),
              ttsService: context.read<TtsService>(),
              voiceAudioCache: context.read<VoiceAudioCache>(),
              progressCubit: context.read<ProgressCubit>(),
            ),
          ),
        ],
        child: App(
          migrationResult: migration,
          backupInfo: backupInfo,
          onRetryMigration: () =>
              migratePrefsToSqflite(prefs: prefs, store: structuredStore),
        ),
      ),
    ),
  );
}

/// Lee el sobre de respaldo (`tuki_flutter.v1.backup-f2`) y devuelve el
/// texto para «Ver respaldo», o `null` si no hay respaldo.
Future<String?> _readBackupInfo(LocalStorePrefs prefs) async {
  try {
    final encoded = await prefs.read(progressBackupKey);
    if (encoded == null) return null;
    final envelope = decodeBackupEnvelope(encoded);
    final date =
        '${envelope.at.year}-${envelope.at.month.toString().padLeft(2, '0')}-'
        '${envelope.at.day.toString().padLeft(2, '0')} '
        '${envelope.at.hour.toString().padLeft(2, '0')}:'
        '${envelope.at.minute.toString().padLeft(2, '0')}';
    return Es419.migrationBackupBody(date, envelope.raw.length);
  } catch (_) {
    return null;
  }
}
