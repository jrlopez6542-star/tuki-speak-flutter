// Fakes para los tests de sync (F2-4, I-F2-04). Nunca Firebase real.
//
// - [FakeFirestoreGateway]: documentos en memoria; registra lecturas y
//   batches; puede lanzar un [FirebaseException] de un solo uso.
// - [FakeSyncMetaStore]: dueño + `cloudMeta` en memoria.
// - [FakeConnectivityChecker]: conexión controlable.
// - [FakeSyncScheduler]: registra los `wait` programados; el test
//   decide cuándo dispara el ciclo (nada de `Timer` real).
// - [FakeSyncRepository]: falso de [SyncRepository] para los tests del
//   [SyncCubit] (sin Firestore ni red).

import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:tukispeak/core/sync/sync_firestore.dart';
import 'package:tukispeak/core/sync/sync_meta_store.dart';
import 'package:tukispeak/core/sync/sync_repository.dart';
import 'package:tukispeak/features/progress/domain/user_progress.dart';

/// Error de Firebase de un solo uso (código estilo Firestore).
FirebaseException firestoreError(String code) =>
    FirebaseException(plugin: 'cloud_firestore', code: code);

class FakeFirestoreGateway implements FirestoreGateway {
  /// Documentos por ruta (`users/{uid}`, `.../data/progress`, …).
  final Map<String, Map<String, dynamic>> docs = {};

  /// Lecturas realizadas, en orden.
  final List<String> reads = [];

  /// Batches confirmados, en orden (cada uno, su lista de escrituras).
  final List<List<BatchWrite>> commits = [];

  /// Error de un solo uso para la próxima operación.
  FirebaseException? errorToThrow;

  /// Error de un solo uso para la próxima lectura.
  FirebaseException? readErrorToThrow;

  void _maybeThrowRead() {
    final error = readErrorToThrow ?? errorToThrow;
    readErrorToThrow = null;
    errorToThrow = null;
    if (error != null) throw error;
  }

  @override
  Future<Map<String, dynamic>?> getDocument(String path) async {
    reads.add(path);
    _maybeThrowRead();
    final doc = docs[path];
    return doc == null ? null : Map<String, dynamic>.from(doc);
  }

  @override
  Future<void> commitBatch(List<BatchWrite> writes) async {
    final error = errorToThrow;
    errorToThrow = null;
    if (error != null) throw error;
    commits.add(List<BatchWrite>.of(writes));
    for (final write in writes) {
      if (write.merge) {
        docs[write.path] = <String, dynamic>{
          ...?docs[write.path],
          ...write.data,
        };
      } else {
        docs[write.path] = Map<String, dynamic>.from(write.data);
      }
    }
  }

  /// Número total de documentos escritos en todos los commits.
  int get totalWrites => commits.fold(0, (sum, batch) => sum + batch.length);
}

class FakeSyncMetaStore implements SyncMetaStore {
  CloudOwner? owner;
  final Map<String, CloudMeta> metas = {};

  @override
  Future<CloudOwner?> readOwner() async => owner;

  @override
  Future<void> saveOwner(CloudOwner value) async {
    owner = value;
  }

  @override
  Future<void> clearOwner() async {
    owner = null;
  }

  @override
  Future<CloudMeta?> readCloudMeta(String uid) async => metas[uid];

  @override
  Future<void> saveCloudMeta(String uid, CloudMeta meta) async {
    metas[uid] = meta;
  }
}

class FakeConnectivityChecker implements ConnectivityChecker {
  FakeConnectivityChecker({this.online = true});

  bool online;

  @override
  Future<bool> get isOnline async => online;
}

class FakeSyncScheduler implements SyncScheduler {
  /// `wait` de cada ciclo programado, en orden.
  final List<Duration> scheduledWaits = [];

  /// Ciclos disparados manualmente con [fire].
  int fired = 0;

  Future<void> Function()? _run;

  @override
  bool get hasScheduled => _run != null;

  @override
  void schedule(Duration wait, Future<void> Function() run) {
    if (_run != null) return;
    scheduledWaits.add(wait);
    _run = run;
  }

  @override
  void cancel() {
    _run = null;
  }

  /// Dispara el ciclo programado (si lo hay) y lo limpia.
  Future<void> fire() async {
    final run = _run;
    _run = null;
    if (run != null) {
      fired++;
      await run();
    }
  }
}

/// Reloj falso: el test mueve [now] a mano.
class FakeClock {
  FakeClock(this.now);

  DateTime now;

  DateTime call() => now;
}

/// Falso de [SyncRepository] para los tests del [SyncCubit].
class FakeSyncRepository implements SyncRepository {
  /// UID de la sesión (lo fija [attachSession]).
  String? _uid;

  /// Progreso local que devuelve [cloudPush]/[cloudSync] (sin efecto).
  UserProgress local = const UserProgress();

  @override
  bool dirty = false;

  @override
  bool busy = false;

  @override
  int rev = 0;

  @override
  DateTime? lastSyncAt;

  @override
  CloudMeta cloudMeta = const CloudMeta.empty();

  @override
  String? lastError;

  /// Llamadas recibidas, en orden.
  final List<String> calls = [];

  /// Ciclos programados con [scheduleCycle].
  int scheduleCycleCalls = 0;

  /// Resultado que devuelve [cloudSync] (por defecto, éxito sin
  /// escrituras).
  CloudSyncOutcome cloudSyncOutcome = const CloudSyncOutcome(
    writes: 0,
    pulled: false,
  );

  /// [cloudSync] que nunca completa (para F2-T54: el timeout manda).
  bool cloudSyncHangs = false;

  /// Resultado que devuelve [cloudFirstSync].
  FirstSyncOutcome firstSyncOutcome = const FirstSyncOutcome(
    mode: FirstSyncMode.upload,
    message: 'Tu progreso se subió a la nube',
  );

  /// Si es `true`, [cloudFirstSync] pregunta al diálogo (simula otra
  /// cuenta en el dispositivo); la elección registrada queda en
  /// [askedChoice].
  bool simulateOtherOwner = false;

  /// Elección recibida del diálogo (o `null` si no se preguntó).
  FirstSyncChoice? askedChoice;

  /// Datos del diálogo recibido.
  ({String ownerEmail, bool hasRemote})? askedOwner;

  @override
  String? get uid => _uid;

  @override
  void bindLocal({
    required UserProgress Function() readLocal,
    required Future<void> Function(UserProgress merged) adoptMerged,
    required Future<void> Function(UserProgress replacement) adoptCloud,
  }) {}

  @override
  Future<void> attachSession({
    required String uid,
    required String? email,
  }) async {
    calls.add('attachSession');
    _uid = uid;
  }

  @override
  void detachSession() {
    calls.add('detachSession');
    _uid = null;
  }

  @override
  void markDirty() {
    calls.add('markDirty');
    rev++;
    dirty = true;
  }

  @override
  void scheduleCycle() {
    calls.add('scheduleCycle');
    scheduleCycleCalls++;
  }

  @override
  void cancelScheduledCycle() {
    calls.add('cancelScheduledCycle');
  }

  @override
  Future<int> cloudPush({bool force = false}) async {
    calls.add('cloudPush');
    dirty = false;
    return 0;
  }

  @override
  Future<FirstSyncOutcome> cloudFirstSync({
    required Future<FirstSyncChoice> Function({
      required String ownerEmail,
      required bool hasRemote,
    })
    askOtherOwner,
  }) async {
    calls.add('cloudFirstSync');
    if (simulateOtherOwner) {
      askedOwner = (ownerEmail: 'otra@example.com', hasRemote: true);
      askedChoice = await askOtherOwner(
        ownerEmail: 'otra@example.com',
        hasRemote: true,
      );
      if (askedChoice == FirstSyncChoice.cancel) {
        return const FirstSyncOutcome(
          mode: FirstSyncMode.merge,
          message: '',
          cancelled: true,
        );
      }
    }
    return firstSyncOutcome;
  }

  /// Sync colgado (F2-T54): el futuro queda pendiente hasta que el
  /// test lo libere con [releaseHungSync]. Nunca se deja un futuro
  /// sin completar al final del test: el framework lo esperaría hasta
  /// el timeout (10 min).
  Completer<CloudSyncOutcome>? _hungSync;

  /// Libera un sync colgado por [cloudSyncHangs] (solo tests).
  void releaseHungSync() {
    _hungSync?.complete(cloudSyncOutcome);
    _hungSync = null;
  }

  @override
  Future<CloudSyncOutcome> cloudSync({required String reason}) async {
    calls.add('cloudSync:$reason');
    if (cloudSyncHangs) {
      _hungSync = Completer<CloudSyncOutcome>();
      return _hungSync!.future;
    }
    if (cloudSyncOutcome.error == null && !cloudSyncOutcome.offline) {
      dirty = false;
      lastSyncAt = DateTime.fromMillisecondsSinceEpoch(1796000000000);
    }
    return cloudSyncOutcome;
  }
}
