// SyncRepository contra Firestore real (F2-4, I-F2-04).
//
// Port de `cloudPush` / `cloudFirstSync` / `cloudSync` (PWA
// `src/account.js:182-258`) con Firestore REAL detrás de [FirestoreGateway]
// (inyectable: en tests se usa un falso en memoria, nunca Firebase real).
//
// Rutas (PLAN-001 §B.4):
// - `users/{uid}` meta (`schemaVersion: 1`, `updatedAt`, `device`,
//   `progressSize`, `app: 'tuki-speak'`, batch con `merge: true`).
// - `users/{uid}/data/progress = {z, enc: 'TK0'|'TK1', n, updatedAt}`.
// - `users/{uid}/data/settings = {s, updatedAt}` (mapa ≤200 claves, SIN
//   claves API y SIN `azureRegion`, como `cloudSettings` + `LOCK_FIELDS`
//   en la PWA; ver [settingsForCloud]).
// - `profiles/*` y `feedback/*` NO se escriben en F2; `keysEnc` NO se
//   escribe (F2-D-07: sin sobre de claves).
//
// Divergencias documentadas frente a la PWA:
// 1. `cloudPush` sin cambios (0 escrituras) LIMPIA `dirty`: en la PWA
//    `dirty` queda como estaba y el `finally` de `cloudSync` reprograma
//    un ciclo aunque nada haya cambiado; aquí 0 escrituras significa
//    que lo local ya está en la nube, así que no se reprograma en vano.
// 2. `cloudSync` NO reprograma en su `finally` tras un fallo
//    permanente: F2-D-11 redefinida lo prohíbe (la PWA sí reprograma
//    siempre que `dirty` persista). Solo se programa UN ciclo tras
//    fallo transitorio con `dirty`, o tras un push exitoso al que
//    llegaron cambios nuevos durante el vuelo.
// 3. App oculta (`paused`): se PROGRAMA un ciclo (debounce/mínimo),
//    no se ejecuta `cloudSync` directo como hace la PWA en
//    `visibilitychange` (`account.js:254`); lo exige ACCEPTANCE F2-T31b.
// 4. `detached` NO se usa (la app en destrucción no puede ejecutar
//    trabajo asíncrono fiable).
//
// Sin reintento automático inmediato ni backoff (F2-D-11): el único
// reintento automático es UN ciclo programado tras fallo transitorio;
// el resto llega por acción manual o por el próximo cambio con `dirty`.

import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:tukispeak/core/sync/cloud_codec.dart';
import 'package:tukispeak/core/sync/field_merge.dart';
import 'package:tukispeak/core/sync/sync_meta_store.dart';
import 'package:tukispeak/core/sync/sync_repository.dart';
import 'package:tukispeak/features/progress/domain/merge_states.dart'
    show lockFieldKeys, sanitizeSettingsMap;
import 'package:tukispeak/features/progress/domain/user_progress.dart';
import 'package:tukispeak/l10n/es_419.dart';

/// Debounce entre cambios locales y push (`SYNC_DEBOUNCE_MS`, 8 s).
const Duration syncDebounce = Duration(milliseconds: 8000);

/// Mínimo entre pushes (`SYNC_MIN_MS`, 45 s).
const Duration syncMinInterval = Duration(milliseconds: 45000);

/// Tiempo desde la última sync para que ocultar la app programe un ciclo.
const Duration syncHiddenMinSinceLast = Duration(seconds: 10);

/// Una escritura de un batch de Firestore.
class BatchWrite {
  const BatchWrite({
    required this.path,
    required this.data,
    this.merge = false,
  });

  /// Ruta del documento (`users/{uid}/data/progress`, …).
  final String path;

  /// Datos completos del documento.
  final Map<String, dynamic> data;

  /// `true`: `set(..., SetOptions(merge: true))` (solo la meta).
  final bool merge;
}

/// Acceso a Firestore (inyectable para testear con fakes).
abstract class FirestoreGateway {
  /// Lee el documento de [path], o `null` si no existe.
  Future<Map<String, dynamic>?> getDocument(String path);

  /// Confirma el batch de escrituras.
  Future<void> commitBatch(List<BatchWrite> writes);
}

/// [FirestoreGateway] contra Firestore real.
class FirestoreGatewayImpl implements FirestoreGateway {
  FirestoreGatewayImpl(this._firestore);

  final FirebaseFirestore _firestore;

  @override
  Future<Map<String, dynamic>?> getDocument(String path) async {
    final snap = await _firestore.doc(path).get();
    return snap.exists ? snap.data() : null;
  }

  @override
  Future<void> commitBatch(List<BatchWrite> writes) async {
    final batch = _firestore.batch();
    for (final write in writes) {
      batch.set(
        _firestore.doc(write.path),
        write.data,
        write.merge ? SetOptions(merge: true) : null,
      );
    }
    await batch.commit();
  }
}

/// Comprueba si hay conexión (inyectable para testear con fakes).
abstract class ConnectivityChecker {
  Future<bool> get isOnline;
}

/// [ConnectivityChecker] real (`connectivity_plus` 7.3.2).
class ConnectivityCheckerImpl implements ConnectivityChecker {
  @override
  Future<bool> get isOnline async {
    final results = await Connectivity().checkConnectivity();
    return !results.contains(ConnectivityResult.none);
  }
}

/// Programa UN ciclo de sync (inyectable para testear con fakes).
abstract class SyncScheduler {
  /// Hay un ciclo programado.
  bool get hasScheduled;

  /// Programa [run] tras [wait]; si ya hay uno, no hace nada.
  void schedule(Duration wait, Future<void> Function() run);

  /// Cancela el ciclo programado, si lo hay.
  void cancel();
}

/// [SyncScheduler] real (un `Timer`; un solo ciclo a la vez).
class TimerSyncScheduler implements SyncScheduler {
  Timer? _timer;

  @override
  bool get hasScheduled => _timer != null;

  @override
  void schedule(Duration wait, Future<void> Function() run) {
    if (_timer != null) return;
    _timer = Timer(wait, () {
      _timer = null;
      unawaited(run());
    });
  }

  @override
  void cancel() {
    _timer?.cancel();
    _timer = null;
  }
}

/// Ajustes para el documento `data/settings` (port de `cloudSettings`,
/// `src/account.js:169`): `sanitizeSettings` + borrar `LOCK_FIELDS`
/// (`geminiKey`, `openaiKey`, `azureKey`, `azureRegion`).
///
/// OJO: `azureRegion` SE PRESERVA en local (`fromJson`/`toJson`,
/// H01-09) y SOLO se excluye aquí, en la nube.
Map<String, dynamic> settingsForCloud(Map<String, dynamic> settings) {
  final clean = sanitizeSettingsMap(settings);
  for (final key in lockFieldKeys) {
    clean.remove(key);
  }
  return clean;
}

/// Implementación de [SyncRepository] contra Firestore real (ver cabecera).
class SyncFirestore implements SyncRepository {
  SyncFirestore({
    required this._gateway,
    required this._metaStore,
    required this._connectivity,
    required this._scheduler,
    DateTime Function()? now,
    this._deviceLabel = 'Android · Flutter',
  }) : _now = now ?? DateTime.now;

  final FirestoreGateway _gateway;
  final SyncMetaStore _metaStore;
  final ConnectivityChecker _connectivity;
  final SyncScheduler _scheduler;
  final DateTime Function() _now;
  final String _deviceLabel;

  String? _uid;
  String? _email;
  CloudMeta _cloudMeta = const CloudMeta.empty();
  bool _dirty = false;
  int _rev = 0;
  bool _busy = false;
  DateTime? _lastSync;
  String? _lastError;
  bool _firstDone = false;

  UserProgress Function()? _readLocal;
  Future<void> Function(UserProgress merged)? _adoptMerged;
  Future<void> Function(UserProgress replacement)? _adoptCloud;

  @override
  String? get uid => _uid;

  @override
  bool get dirty => _dirty;

  @override
  bool get busy => _busy;

  @override
  int get rev => _rev;

  @override
  DateTime? get lastSyncAt => _lastSync;

  @override
  CloudMeta get cloudMeta => _cloudMeta;

  @override
  String? get lastError => _lastError;

  @override
  void bindLocal({
    required UserProgress Function() readLocal,
    required Future<void> Function(UserProgress merged) adoptMerged,
    required Future<void> Function(UserProgress replacement) adoptCloud,
  }) {
    _readLocal = readLocal;
    _adoptMerged = adoptMerged;
    _adoptCloud = adoptCloud;
  }

  UserProgress _local() {
    final read = _readLocal;
    if (read == null) {
      throw StateError('SyncFirestore sin progreso local vinculado.');
    }
    return read();
  }

  @override
  Future<void> attachSession({
    required String uid,
    required String? email,
  }) async {
    _uid = uid;
    _email = email;
    _firstDone = false;
    _dirty = false;
    _rev = 0;
    _busy = false;
    _lastSync = null;
    _lastError = null;
    _scheduler.cancel();
    _cloudMeta = await _metaStore.readCloudMeta(uid) ?? const CloudMeta.empty();
  }

  @override
  void detachSession() {
    _uid = null;
    _email = null;
    _firstDone = false;
    _dirty = false;
    _busy = false;
    _scheduler.cancel();
  }

  @override
  void markDirty() {
    _rev++;
    if (_uid == null) return;
    _dirty = true;
    if (!_busy) scheduleCycle();
  }

  /// `wait = max(8000, lastSync + 45000 − now)` (es un MÁXIMO, no una
  /// suma; `src/account.js:247-249`).
  Duration _scheduleWait(DateTime now) {
    final last = _lastSync;
    if (last == null) return syncDebounce;
    final minWait = last.add(syncMinInterval).difference(now);
    return minWait > syncDebounce ? minWait : syncDebounce;
  }

  @override
  void scheduleCycle() {
    if (_uid == null || _scheduler.hasScheduled) return;
    final wait = _scheduleWait(_now());
    _scheduler.schedule(wait, () => cloudSync(reason: 'auto'));
  }

  @override
  void cancelScheduledCycle() => _scheduler.cancel();

  /// `localHasData` (`src/account.js:164`): xp, `done`, `deck` o
  /// `sessions` no vacíos.
  static bool _hasLocalData(UserProgress local) =>
      local.xp != 0 ||
      local.done.isNotEmpty ||
      local.deck.isNotEmpty ||
      local.sessions > 0;

  /// Progreso vacío a efectos de la guarda anti-vacío (F2-T37b):
  /// `xp == 0` y `done`/`deck` vacíos.
  static bool _isEmptyProgress(UserProgress local) =>
      local.xp == 0 && local.done.isEmpty && local.deck.isEmpty;

  /// Clasifica un [FirebaseException] en [SyncFailure] (F2-D-11).
  static SyncFailure _classifyFirebaseError(FirebaseException e) {
    switch (e.code) {
      case 'permission-denied':
        return const SyncFailure.permanent(
          'La nube rechazó el acceso (reglas de seguridad).',
        );
      case 'invalid-argument':
        return const SyncFailure.permanent(
          'La nube rechazó los datos (argumento no válido).',
        );
      case 'resource-exhausted':
        return const SyncFailure.quota(
          'Se alcanzó el límite gratis de hoy. Se reintentará mañana.',
        );
      case 'unauthenticated':
        return const SyncFailure.unauthorized(
          'Tu sesión venció. Vuelve a iniciar sesión.',
        );
      case 'unavailable':
      case 'deadline-exceeded':
      case 'internal':
      case 'unknown':
        return const SyncFailure.transient(
          'La nube no responde. Se intentará más tarde.',
        );
      default:
        return const SyncFailure.transient(
          'La nube no responde. Se intentará más tarde.',
        );
    }
  }

  /// Ejecuta [run] clasificando los errores de Firebase/red/codec en
  /// [SyncFailure] (los [SyncFailure] pasan tal cual).
  static Future<T> _guarded<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on SyncFailure {
      rethrow;
    } on CloudBlobTooLargeException catch (e) {
      throw SyncFailure.tooLarge(e.message);
    } on CloudCodecException catch (e) {
      throw SyncFailure.invalidRemote(e.message);
    } on FirebaseException catch (e) {
      throw _classifyFirebaseError(e);
    } on TimeoutException {
      throw const SyncFailure.transient(
        'La nube tardó demasiado. Se intentará más tarde.',
      );
    }
  }

  /// Lee el progreso remoto (`readData`, `src/account.js:166-170`):
  /// `data/progress` (TK0/TK1 + `z` string, si no error explícito) +
  /// `data/settings` (sanitizado; sustituye los ajustes vacíos del
  /// blob, que `packProgress` deja en `{}`). `null` si no hay
  /// documento de progreso. Nunca devuelve un estado parcial.
  Future<UserProgress?> _readRemoteData(String uid) async {
    final progressDoc = await _guarded(
      () => _gateway.getDocument('users/$uid/data/progress'),
    );
    if (progressDoc == null) return null;
    final z = progressDoc['z'];
    final enc = progressDoc['enc'];
    if (z is! String || (enc != 'TK0' && enc != 'TK1')) {
      throw const SyncFailure.invalidRemote(
        'Los datos de la nube no son válidos.',
      );
    }
    final decoded = await _guarded(() async => decodeState('$enc$z'));
    final settingsDoc = await _guarded(
      () => _gateway.getDocument('users/$uid/data/settings'),
    );
    final remoteSettings = settingsDoc?['s'];
    if (remoteSettings is Map) {
      decoded['settings'] = sanitizeSettingsMap(remoteSettings);
    }
    return UserProgress.fromJson(decoded);
  }

  @override
  Future<int> cloudPush({bool force = false}) async {
    final uid = _uid;
    if (uid == null) {
      throw StateError('cloudPush sin sesión.');
    }
    final revAtStart = _rev;
    var local = _local();
    // Guarda anti-vacío (F2-T37b): nunca subir un local vacío cuando
    // `cloudMeta` indica un sync previo no vacío — pull + merge
    // primero, subir solo tras fusionar. Si el remoto también está
    // vacío (o no hay remoto), procede normal.
    if (_isEmptyProgress(local) &&
        _cloudMeta.seen != null &&
        _cloudMeta.progressSize > 0) {
      final remote = await _readRemoteData(uid);
      if (remote != null && !_isEmptyProgress(remote)) {
        local = mergeProgressWithFieldRules(local, remote);
        await _adoptMerged!(local);
      }
    }
    final packed = await _guarded(() async => encodeState(local.toJson()));
    final sets = settingsForCloud(local.settings);
    final sigP = numHash(packed.z).toString();
    final sigS = numHash(jsonEncode(sets)).toString();
    final last = _cloudMeta;
    final nowMs = _now().millisecondsSinceEpoch;
    final writes = <BatchWrite>[];
    if (force || sigP != last.p) {
      writes.add(
        BatchWrite(
          path: 'users/$uid/data/progress',
          data: <String, dynamic>{
            'z': packed.z,
            'enc': packed.enc,
            'n': packed.n,
            'updatedAt': nowMs,
          },
        ),
      );
    }
    if (force || sigS != last.s) {
      writes.add(
        BatchWrite(
          path: 'users/$uid/data/settings',
          data: <String, dynamic>{'s': sets, 'updatedAt': nowMs},
        ),
      );
    }
    if (writes.isEmpty) {
      // Nada cambió: 0 escrituras = al día (divergencia 1, cabecera).
      _dirty = false;
      return 0;
    }
    writes.add(
      BatchWrite(
        path: 'users/$uid',
        data: <String, dynamic>{
          'schemaVersion': 1,
          'updatedAt': nowMs,
          'device': _deviceLabel,
          'progressSize': packed.n,
          'app': 'tuki-speak',
        },
        merge: true,
      ),
    );
    await _guarded(() => _gateway.commitBatch(writes));
    _cloudMeta = _cloudMeta.copyWith(
      p: sigP,
      s: sigS,
      seen: nowMs,
      last: nowMs,
      progressSize: packed.n,
    );
    await _metaStore.saveCloudMeta(uid, _cloudMeta);
    _lastSync = _now();
    _dirty = _rev != revAtStart;
    return writes.length;
  }

  @override
  Future<FirstSyncOutcome> cloudFirstSync({
    required Future<FirstSyncChoice> Function({
      required String ownerEmail,
      required bool hasRemote,
    })
    askOtherOwner,
  }) async {
    final uid = _uid;
    if (uid == null) {
      throw StateError('cloudFirstSync sin sesión.');
    }
    if (_firstDone) {
      return const FirstSyncOutcome(
        mode: FirstSyncMode.upload,
        message: '',
        skipped: true,
      );
    }
    _firstDone = true;
    _busy = true;
    _lastError = null;
    try {
      final meta = await _guarded(() => _gateway.getDocument('users/$uid'));
      final remote = meta != null ? await _readRemoteData(uid) : null;
      var mode = remote != null ? FirstSyncMode.merge : FirstSyncMode.upload;
      final owner = await _metaStore.readOwner();
      if (owner != null && owner.uid != uid && _hasLocalData(_local())) {
        final choice = await askOtherOwner(
          ownerEmail: owner.email ?? 'otra cuenta',
          hasRemote: remote != null,
        );
        if (choice == FirstSyncChoice.cancel) {
          return const FirstSyncOutcome(
            mode: FirstSyncMode.merge,
            message: Es419.syncCancelledKeptLocal,
            cancelled: true,
          );
        }
        mode = choice == FirstSyncChoice.cloud
            ? FirstSyncMode.cloud
            : FirstSyncMode.merge;
      }
      if (mode == FirstSyncMode.cloud) {
        final replacement = remote ?? UserProgress.fresh();
        await _adoptCloud!(replacement);
      } else if (remote != null) {
        final merged = mergeProgressWithFieldRules(_local(), remote);
        await _adoptMerged!(merged);
      }
      await _metaStore.saveOwner(CloudOwner(uid: uid, email: _email));
      if (remote != null && meta != null) {
        final updatedAt = meta['updatedAt'];
        if (updatedAt is num) {
          _cloudMeta = _cloudMeta.copyWith(seen: updatedAt.toInt());
          await _metaStore.saveCloudMeta(uid, _cloudMeta);
        }
      }
      _busy = false;
      await cloudPush(force: remote == null);
      final message = remote == null
          ? Es419.syncUploaded
          : mode == FirstSyncMode.cloud
          ? Es419.syncCloudOnly
          : Es419.syncMerged;
      return FirstSyncOutcome(mode: mode, message: message);
    } on SyncFailure catch (e) {
      _lastError = e.message;
      return FirstSyncOutcome(
        mode: FirstSyncMode.upload,
        message: '',
        error: e,
      );
    } finally {
      _busy = false;
    }
  }

  @override
  Future<CloudSyncOutcome> cloudSync({required String reason}) async {
    final uid = _uid;
    if (uid == null) {
      throw StateError('cloudSync sin sesión.');
    }
    if (_busy) {
      return const CloudSyncOutcome(
        writes: 0,
        pulled: false,
        skippedBusy: true,
      );
    }
    // Sin conexión: retorno temprano, antes del try/finally (PWA
    // `account.js:238-239`): deja el error, refresca la UI (vía el
    // estado del Cubit), sin crash y sin pérdida local. No programa
    // ciclo: lo programa el listener de conectividad al volver la red.
    if (!await _connectivity.isOnline) {
      _lastError = Es419.syncOffline;
      return const CloudSyncOutcome(writes: 0, pulled: false, offline: true);
    }
    _busy = true;
    _lastError = null;
    var pulled = false;
    var scheduleAfter = false;
    SyncFailure? failure;
    var writes = 0;
    try {
      final meta = await _guarded(() => _gateway.getDocument('users/$uid'));
      final metaUpdatedAt = meta?['updatedAt'];
      if (meta != null &&
          metaUpdatedAt is num &&
          metaUpdatedAt.toInt() != _cloudMeta.seen) {
        final remote = await _readRemoteData(uid);
        if (remote != null) {
          final merged = mergeProgressWithFieldRules(_local(), remote);
          await _adoptMerged!(merged);
          pulled = true;
        }
        _cloudMeta = _cloudMeta.copyWith(seen: metaUpdatedAt.toInt());
        await _metaStore.saveCloudMeta(uid, _cloudMeta);
      }
      writes = await cloudPush();
      // Si durante el push llegaron cambios nuevos, programa un ciclo.
      if (_dirty) scheduleAfter = true;
    } on SyncFailure catch (e) {
      failure = e;
      _lastError = e.message;
      // F2-D-11 redefinida: UN ciclo solo tras fallo transitorio con
      // `dirty` persistente; permanente/cuota/sin autorización/remoto
      // inválido/demasiado grande: ningún ciclo (divergencia 2).
      if (e.schedulesNewCycle && _dirty) scheduleAfter = true;
    } finally {
      _busy = false;
      if (scheduleAfter) scheduleCycle();
    }
    if (failure != null) {
      return CloudSyncOutcome(writes: 0, pulled: pulled, error: failure);
    }
    return CloudSyncOutcome(
      writes: writes,
      pulled: pulled,
      message: reason == 'manual'
          ? (writes > 0 ? Es419.syncManualDone : Es419.syncManualUpToDate)
          : null,
    );
  }
}
