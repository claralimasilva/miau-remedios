import 'dart:convert';
import 'health_merge.dart';
import 'health_snapshot.dart';

class HealthSyncPlan {
  const HealthSyncPlan({required this.payload, required this.conflicts});
  final Map<String, dynamic> payload;
  final Set<String> conflicts;
  bool get canCommit => conflicts.isEmpty;

  static Map<String, Map<String, dynamic>?> _records(
      Map<String, dynamic> snapshot, String group) {
    return (snapshot[group] as Map).map((key, value) => MapEntry(
          key as String,
          value == null ? null : Map<String, dynamic>.from(value as Map),
        ));
  }

  static HealthSyncPlan compare({
    required Map<String, dynamic> base,
    required Map<String, dynamic> local,
    required Map<String, dynamic> remote,
  }) {
    for (final snapshot in [base, local, remote]) {
      if (!HealthSnapshot.supportsSnapshotVersion(snapshot['schemaVersion'])) {
        throw const FormatException('Versão incompatível.');
      }
    }
    final payload = <String, dynamic>{
      'schemaVersion': HealthSnapshot.currentSchemaVersion,
    };
    final conflicts = <String>{};
    for (final group in ['medications', 'history']) {
      final result = mergeHealthRecords(
        base: _records(base, group),
        local: _records(local, group),
        remote: _records(remote, group),
        doseHistory: group == 'history',
      );
      payload[group] = result.records;
      conflicts.addAll(result.conflicts.map((id) => '$group/$id'));
    }
    final b = base['preferences'];
    final l = local['preferences'];
    final r = remote['preferences'];
    // Treat balances and settings as a unit until their invariants are defined.
    if (jsonEncode(l) == jsonEncode(r)) {
      payload['preferences'] = l;
    } else if (jsonEncode(l) == jsonEncode(b)) {
      payload['preferences'] = r;
    } else if (jsonEncode(r) == jsonEncode(b)) {
      payload['preferences'] = l;
    } else {
      conflicts.add('preferences');
    }
    return HealthSyncPlan(payload: payload, conflicts: conflicts);
  }
}
