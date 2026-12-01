// Persistencia local mínima de sync (F2-4, I-F2-04).
//
// Guarda lo que `cloudFirstSync` / `cloudPush` necesitan entre
// arranques sin tocar `local_store_sqflite.dart` ni
// `migrate_prefs_to_sqflite.dart` (prohibido en I-F2-04):
//
// - Dueño del dispositivo (`FB_OWNER`, PWA `src/account.js:119`):
//   `{uid, email}` de la cuenta que dejó progreso local.
// - `cloudMeta` por UID (`CLOUD_META`, PWA `src/account.js:119`):
//   firmas `p`/`s`, `seen`, `last` y `progressSize`.
//
// Claves con prefijo claro en `SharedPreferences`:
// `tuki_sync.owner.v1` y `tuki_sync.cloudMeta.v1` (mapa UID → meta).
// El wipe de `ProgressCubit` NO las borra (el wipe es del progreso;
// el dueño y la meta se re-escriben en el próximo login).

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:tukispeak/core/sync/sync_repository.dart' show CloudMeta;

/// Dueño del dispositivo (port de `FB_OWNER`, `src/account.js:119`).
class CloudOwner {
  const CloudOwner({required this.uid, required this.email});

  factory CloudOwner.fromJson(Map<String, dynamic> json) =>
      CloudOwner(uid: json['uid'] as String, email: json['email'] as String?);

  final String uid;
  final String? email;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'uid': uid,
    'email': email,
  };
}

/// Almacenamiento local de dueño + `cloudMeta` (ver cabecera).
abstract class SyncMetaStore {
  Future<CloudOwner?> readOwner();
  Future<void> saveOwner(CloudOwner owner);
  Future<void> clearOwner();
  Future<CloudMeta?> readCloudMeta(String uid);
  Future<void> saveCloudMeta(String uid, CloudMeta meta);
}

/// Implementación en `SharedPreferences` (ver cabecera).
class SharedPrefsSyncMetaStore implements SyncMetaStore {
  /// Clave del dueño (`FB_OWNER`).
  static const String ownerKey = 'tuki_sync.owner.v1';

  /// Clave del mapa UID → `cloudMeta` (`CLOUD_META`).
  static const String cloudMetaKey = 'tuki_sync.cloudMeta.v1';

  @override
  Future<CloudOwner?> readOwner() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(ownerKey);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      return CloudOwner.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> saveOwner(CloudOwner owner) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(ownerKey, jsonEncode(owner.toJson()));
  }

  @override
  Future<void> clearOwner() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(ownerKey);
  }

  @override
  Future<CloudMeta?> readCloudMeta(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(cloudMetaKey);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final entry = decoded[uid];
      if (entry is! Map<String, dynamic>) return null;
      return CloudMeta.fromJson(entry);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> saveCloudMeta(String uid, CloudMeta meta) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(cloudMetaKey);
    final all = <String, dynamic>{};
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) all.addAll(decoded);
      } catch (_) {
        // Mapa corrupto: se re-escribe solo con esta entrada.
      }
    }
    all[uid] = meta.toJson();
    await prefs.setString(cloudMetaKey, jsonEncode(all));
  }
}
