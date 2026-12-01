// Contrato de sincronización (F2-4, I-F2-04).
//
// Port de `cloudPush` / `cloudFirstSync` / `cloudSync` (PWA
// `src/account.js:182-258`). Interfaz pura: la UI y los cubits solo
// conocen [SyncRepository]; la implementación real ([SyncFirestore])
// vive aparte y en tests se usa un falso de esta interfaz (nunca
// Firebase real en unit tests).
//
// Glosario canónico (PLAN-001 §B.4, F2-D-11 redefinida):
// - `dirty` = cambios locales con `rev` mayor que el último push
//   confirmado; solo se limpia con un push exitoso (o con un push sin
//   cambios: nada que subir = al día).
// - Debounce 8 s; mínimo entre pushes 45 s; una sola fórmula
//   `wait = max(8000, lastSync + 45000 − now)` (es un MÁXIMO, no una
//   suma). Un nuevo ciclo = una ejecución de `cloudSync`.
// - Sin reintento automático inmediato ni con backoff. Tras un fallo
//   transitorio (5xx, `unavailable`, timeout) con `dirty` persistente
//   se programa UN nuevo ciclo vía [scheduleCycle]; tras un fallo
//   permanente (`permission-denied`, `invalid-argument`, blob >
//   `CLOUD_MAX`, 429/`resource-exhausted`) no se programa ninguno.
//   NUNCA se reintenta un 429/`resource-exhausted` automáticamente.
//   El reintento además llega por acción manual («Sincronizar ahora»,
//   inmediata, solo guard de un solo vuelo) o por el próximo cambio
//   con `dirty`.

import 'package:tukispeak/features/progress/domain/user_progress.dart';

/// Firma de la nube (`cloudMeta`, PWA `CLOUD_META` + `cloudMeta()`).
///
/// `p`/`s` son las firmas `numHash` del blob de progreso y de los
/// ajustes; `seen` es el `updatedAt` remoto visto por última vez;
/// `last` es la última sincronización; `progressSize` es `n` (bytes sin
/// comprimir) del último push. Persistente local (ver [SyncMetaStore]).
class CloudMeta {
  const CloudMeta({
    this.p,
    this.s,
    this.seen,
    this.last,
    this.progressSize = 0,
  });

  const CloudMeta.empty() : this();

  factory CloudMeta.fromJson(Map<String, dynamic> json) => CloudMeta(
    p: json['p'] as String?,
    s: json['s'] as String?,
    seen: (json['seen'] as num?)?.toInt(),
    last: (json['last'] as num?)?.toInt(),
    progressSize: (json['progressSize'] as num?)?.toInt() ?? 0,
  );

  /// Firma `numHash` del blob de progreso (`z`), o `null` sin push.
  final String? p;

  /// Firma `numHash` de los ajustes en la nube, o `null` sin push.
  final String? s;

  /// `updatedAt` remoto visto por última vez, o `null`.
  final int? seen;

  /// Última sincronización exitosa (ms), o `null`.
  final int? last;

  /// `n` (bytes sin comprimir) del último push; 0 si nunca se subió.
  final int progressSize;

  CloudMeta copyWith({
    String? p,
    String? s,
    int? seen,
    int? last,
    int? progressSize,
  }) => CloudMeta(
    p: p ?? this.p,
    s: s ?? this.s,
    seen: seen ?? this.seen,
    last: last ?? this.last,
    progressSize: progressSize ?? this.progressSize,
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'p': p,
    's': s,
    'seen': seen,
    'last': last,
    'progressSize': progressSize,
  };
}

/// Modo de primer sync (port de `cloudFirstSync`, `account.js:205-224`).
enum FirstSyncMode {
  /// Hay remoto: fusionar (`adoptMerged`) y luego subir.
  merge,

  /// No hay remoto: subir el progreso local.
  upload,

  /// Elección explícita del usuario: reemplazar lo local por el remoto
  /// (o por un estado nuevo si no hay remoto).
  cloud,
}

/// Elección del diálogo «Otra cuenta en este dispositivo»
/// (port de `askOtherOwner`, `account.js:225-242`).
enum FirstSyncChoice {
  /// Combinar el progreso del dispositivo con la cuenta.
  merge,

  /// Usar solo mi cuenta (reemplaza lo local).
  cloud,

  /// Cancelar y cerrar sesión (sin tocar lo local).
  cancel,
}

/// Resultado de `cloudFirstSync`.
class FirstSyncOutcome {
  const FirstSyncOutcome({
    required this.mode,
    required this.message,
    this.cancelled = false,
    this.skipped = false,
    this.error,
  });

  final FirstSyncMode mode;

  /// Mensaje de resultado es-419 (vacío si no hay nada que mostrar).
  final String message;

  /// `true` si el usuario eligió Cancelar (la sesión debe cerrarse
  /// sin tocar lo local).
  final bool cancelled;

  /// `true` si ya se había hecho el primer sync en esta sesión
  /// (segunda llamada: no-op, como `FB.first` en la PWA).
  final bool skipped;

  /// Fallo, si lo hubo (el `message` queda vacío en ese caso).
  final SyncFailure? error;
}

/// Resultado de `cloudSync`.
class CloudSyncOutcome {
  const CloudSyncOutcome({
    required this.writes,
    required this.pulled,
    this.message,
    this.error,
    this.offline = false,
    this.skippedBusy = false,
  });

  /// Documentos escritos por el push (0 = nada cambió).
  final int writes;

  /// `true` si se descargó y adoptó un remoto antes de subir.
  final bool pulled;

  /// Mensaje es-419 (solo para el sync manual: «Sincronizado» /
  /// «Todo al día»).
  final String? message;

  /// Fallo, si lo hubo.
  final SyncFailure? error;

  /// `true` si no había conexión (retorno temprano, sin crash y sin
  /// pérdida local; `dirty` sobrevive).
  final bool offline;

  /// `true` si ya había un sync en vuelo (guard de un solo vuelo).
  final bool skippedBusy;
}

/// Clase de fallo de sync (F2-D-11 redefinida).
enum SyncFailureKind {
  /// 5xx, `unavailable`, timeout: se programa UN nuevo ciclo si hay
  /// `dirty` persistente.
  transient,

  /// `permission-denied`, `invalid-argument`: ningún ciclo.
  permanent,

  /// 429 / `resource-exhausted` (cuota): NUNCA se reintenta de forma
  /// automática; ningún ciclo.
  quota,

  /// Sesión vencida (`unauthenticated`): volver a entrar; ningún ciclo.
  unauthorized,

  /// Remoto inválido (`enc` distinto de TK0/TK1, `z` no-string, blob
  /// dañado): error explícito, sin adopción parcial; ningún ciclo.
  invalidRemote,

  /// Blob mayor que `CLOUD_MAX`: error explícito, sin subida parcial;
  /// ningún ciclo.
  tooLarge,
}

/// Fallo de sync con mensaje es-419 para la UI.
class SyncFailure implements Exception {
  const SyncFailure(this.kind, this.message);

  const SyncFailure.transient(this.message) : kind = SyncFailureKind.transient;

  const SyncFailure.permanent(this.message) : kind = SyncFailureKind.permanent;

  const SyncFailure.quota(this.message) : kind = SyncFailureKind.quota;

  const SyncFailure.unauthorized(this.message)
    : kind = SyncFailureKind.unauthorized;

  const SyncFailure.invalidRemote(this.message)
    : kind = SyncFailureKind.invalidRemote;

  const SyncFailure.tooLarge(this.message) : kind = SyncFailureKind.tooLarge;

  final SyncFailureKind kind;
  final String message;

  /// `true` si tras este fallo se programa UN nuevo ciclo (solo
  /// transitorio con `dirty` persistente).
  bool get schedulesNewCycle => kind == SyncFailureKind.transient;

  @override
  String toString() => 'SyncFailure($kind): $message';
}

/// Sincronización contra Firestore.
///
/// El repositorio NO conoce widgets ni cubits: el acceso al progreso
/// local llega por [bindLocal] (leer el estado actual, adoptar un
/// fusionado, adoptar un reemplazo en modo `cloud`). El [SyncCubit]
/// es quien lo cablea con el [ProgressCubit].
abstract class SyncRepository {
  /// UID de la sesión actual, o `null` sin sesión.
  String? get uid;

  /// Cambios locales pendientes de subir.
  bool get dirty;

  /// Hay un sync en vuelo (guard de un solo vuelo).
  bool get busy;

  /// Contador de revisiones locales (crece con cada [markDirty]).
  int get rev;

  /// Última sincronización exitosa, o `null`.
  DateTime? get lastSyncAt;

  /// Firma de la nube persistida localmente.
  CloudMeta get cloudMeta;

  /// Último mensaje de error es-419, o `null`.
  String? get lastError;

  /// Vincula el acceso al progreso local (lo llama el [SyncCubit] al
  /// construirse, con el [ProgressCubit]).
  void bindLocal({
    required UserProgress Function() readLocal,
    required Future<void> Function(UserProgress merged) adoptMerged,
    required Future<void> Function(UserProgress replacement) adoptCloud,
  });

  /// Abre la sesión de sync para [uid] (carga `cloudMeta` persistida).
  Future<void> attachSession({required String uid, required String? email});

  /// Cierra la sesión de sync: cancela el ciclo programado y olvida
  /// el UID (no borra `cloudMeta` persistida ni toca la nube).
  void detachSession();

  /// Marca `dirty` (`rev++`) y programa un ciclo si hay sesión y no
  /// hay uno en vuelo (port de `fbMarkDirty`, `account.js:250`).
  void markDirty();

  /// Programa UN nuevo ciclo de sync (debounce 8 s / mínimo 45 s,
  /// fórmula `max`, no suma). Si ya hay uno programado, no hace nada.
  /// Port de `fbSchedule` (`account.js:247-249`).
  void scheduleCycle();

  /// Cancela el ciclo programado, si lo hay.
  void cancelScheduledCycle();

  /// Sube el progreso local (port de `cloudPush`, `account.js:182-204`).
  ///
  /// Solo escribe el documento que cambió (si nada cambió, 0
  /// escrituras); actualiza `cloudMeta` y `lastSync`. Lanza
  /// [SyncFailure] si falla (transitorio, permanente, cuota, remoto
  /// inválido o demasiado grande).
  ///
  /// Guarda anti-vacío (F2-T37b): nunca sube un local vacío cuando
  /// `cloudMeta` indica un sync previo no vacío — hace pull + merge
  /// primero y solo sube tras fusionar; si el remoto también está
  /// vacío, procede normal.
  Future<int> cloudPush({bool force = false});

  /// Primer sync tras el login (port de `cloudFirstSync`,
  /// `account.js:205-224`). Lee meta + datos remotos; `upload` si no
  /// hay remoto, `merge` si lo hay; si el dispositivo tiene progreso
  /// de OTRA cuenta, pregunta con [askOtherOwner] (Combinar / Usar
  /// solo mi cuenta / Cancelar). Después, `cloudPush` con
  /// `force: !remote` y mensaje de resultado.
  Future<FirstSyncOutcome> cloudFirstSync({
    required Future<FirstSyncChoice> Function({
      required String ownerEmail,
      required bool hasRemote,
    })
    askOtherOwner,
  });

  /// Sync posterior (port de `cloudSync`, `account.js:236-258`): si
  /// `meta.updatedAt != cloudMeta.seen`, descarga y adopta el remoto
  /// fusionado y luego hace `cloudPush`. Sin conexión retorna antes
  /// del intento con `offline: true` (deja `lastError` y no programa
  /// ciclo). Nunca lanza [SyncFailure]: el fallo viene en
  /// [CloudSyncOutcome.error].
  Future<CloudSyncOutcome> cloudSync({required String reason});
}
