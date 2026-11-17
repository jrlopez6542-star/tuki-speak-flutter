import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tukispeak/app/app.dart';
import 'package:tukispeak/core/audio/speech_service.dart';
import 'package:tukispeak/core/audio/speech_stt.dart';
import 'package:tukispeak/core/audio/tts_flutter.dart';
import 'package:tukispeak/core/audio/tts_service.dart';
import 'package:tukispeak/core/audio/voice_audio_cache.dart';
import 'package:tukispeak/core/audio/voice_audio_cache_impl.dart';
import 'package:tukispeak/core/storage/local_store_prefs.dart';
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
/// [ProgressCubit] carga el progreso guardado al arrancar
/// (`LocalStorePrefs`, clave `tuki_flutter.v1`, F1-2) y guarda en cada
/// mutación; con el store vacío arranca con un estado nuevo.
void main() {
  final contentRepository = ContentRepository();
  runApp(
    MultiRepositoryProvider(
      providers: [
        RepositoryProvider<TtsService>(create: (_) => TtsFlutter()),
        RepositoryProvider<SpeechService>(create: (_) => SpeechStt()),
        RepositoryProvider<VoiceAudioCache>(
          create: (_) => VoiceAudioCacheImpl(),
        ),
      ],
      child: MultiBlocProvider(
        providers: [
          BlocProvider<SettingsCubit>(create: (_) => SettingsCubit()),
          BlocProvider<ProgressCubit>(
            create: (_) {
              final cubit = ProgressCubit(store: LocalStorePrefs());
              unawaited(cubit.load());
              return cubit;
            },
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
        child: const App(),
      ),
    ),
  );
}
