import 'dart:convert';

import 'health_cloud_repository.dart';
import 'health_snapshot.dart';
import 'health_sync_plan.dart';

/// A preview is deliberately separated from committing and restoring.
class PreparedHealthSync {
  const PreparedHealthSync({
    required this.plan,
    required this.remoteRevision,
    required this.localSnapshot,
  });

  final HealthSyncPlan plan;
  final int? remoteRevision;
  final Map<String, dynamic> localSnapshot;

  bool get canCommit => plan.canCommit;

  Map<String, dynamic> restoreCandidate() {
    if (!canCommit) throw const HealthCloudConflict();
    return HealthSnapshot.restoreCandidate(plan.payload);
  }
}

class HealthSyncCoordinator {
  HealthSyncCoordinator(this.repository);
  final HealthCloudRepository repository;

  /// Never interpret a missing remote backup as consent to recreate a
  /// previously deleted one. A first upload requires explicit confirmation.
  Future<PreparedHealthSync> prepare({
    required Map<String, dynamic> localBackup,
    required HealthCloudBackup? base,
    bool allowFirstUpload = false,
  }) async {
    final local = HealthSnapshot.stageLegacy(localBackup);
    final remote = await repository.read();
    if (remote == null) {
      if (base != null || !allowFirstUpload) {
        throw const HealthCloudConflict();
      }
      return PreparedHealthSync(
        plan: HealthSyncPlan(payload: local, conflicts: const {}),
        remoteRevision: null,
        localSnapshot: local,
      );
    }
    if (base == null || remote.revision < base.revision) {
      // A new device needs a separate, explicit restore preview.
      throw const HealthCloudConflict();
    }
    // Local absence only becomes a tombstone relative to a known base.
    for (final group in ['medications', 'history']) {
      final records = Map<String, dynamic>.from(local[group] as Map);
      local[group] = records;
      final previous = base.payload[group] as Map;
      for (final id in previous.keys) {
        if (!records.containsKey(id)) records[id] = null;
      }
    }
    final plan = HealthSyncPlan.compare(
      base: base.payload,
      local: local,
      remote: remote.payload,
    );
    return PreparedHealthSync(
      plan: plan,
      remoteRevision: remote.revision,
      localSnapshot: local,
    );
  }

  /// Validates a candidate for explicit restoration on another device.
  Future<Map<String, dynamic>?> previewRestore() async {
    final remote = await repository.read();
    if (remote == null) return null;
    return HealthSnapshot.restoreCandidate(remote.payload);
  }

  /// This only commits cloud data. The caller must coordinate local writes,
  /// alarm reconciliation and an encrypted recovery journal separately.
  Future<int> commitCloud(
    PreparedHealthSync prepared, {
    required Map<String, dynamic> currentLocalBackup,
  }) async {
    if (!prepared.canCommit) throw const HealthCloudConflict();
    final current = HealthSnapshot.stageLegacy(currentLocalBackup);
    for (final group in ['medications', 'history']) {
      final records = Map<String, dynamic>.from(current[group] as Map);
      current[group] = records;
      final previous = prepared.localSnapshot[group] as Map;
      for (final id in previous.keys) {
        if (previous[id] == null && !records.containsKey(id)) {
          records[id] = null;
        }
      }
    }
    if (!_same(current, prepared.localSnapshot)) {
      throw const HealthCloudConflict();
    }
    prepared.restoreCandidate();
    return repository.write(
      prepared.plan.payload,
      expectedRevision: prepared.remoteRevision,
    );
  }

  static bool isDue(DateTime? lastSuccess, DateTime now,
      {required bool enabled}) {
    if (!enabled) return false;
    if (lastSuccess == null) return false;
    return !now.toUtc().isBefore(
          lastSuccess.toUtc().add(const Duration(days: 7)),
        );
  }

  static Object? _canonical(Object? value) {
    if (value is Map) {
      final keys = value.keys.cast<String>().toList()..sort();
      return {for (final key in keys) key: _canonical(value[key])};
    }
    if (value is List) return value.map(_canonical).toList();
    return value;
  }

  static bool _same(Object? a, Object? b) =>
      jsonEncode(_canonical(a)) == jsonEncode(_canonical(b));
}
