import 'dart:convert';

/// A null value is a persistent tombstone; missing keys mean unknown records.
/// Conflicted records must never be applied or uploaded automatically.
class HealthMergeResult {
  const HealthMergeResult(this.records, this.conflicts);
  final Map<String, Map<String, dynamic>?> records;
  final Set<String> conflicts;
  bool get canApply => conflicts.isEmpty;
}

Object? _canonical(Object? value) {
  if (value is Map) {
    final keys = value.keys.cast<String>().toList()..sort();
    return {for (final key in keys) key: _canonical(value[key])};
  }
  if (value is List) return value.map(_canonical).toList();
  return value;
}

bool _same(Object? a, Object? b) =>
    jsonEncode(_canonical(a)) == jsonEncode(_canonical(b));

HealthMergeResult mergeHealthRecords({
  required Map<String, Map<String, dynamic>?> base,
  required Map<String, Map<String, dynamic>?> local,
  required Map<String, Map<String, dynamic>?> remote,
  bool doseHistory = false,
}) {
  final records = <String, Map<String, dynamic>?>{};
  final conflicts = <String>{};
  for (final id in {...base.keys, ...local.keys, ...remote.keys}) {
    final b = base[id], l = local[id], r = remote[id];
    final hasLocal = local.containsKey(id), hasRemote = remote.containsKey(id);
    // Missing entries are not proof of deletion.
    if (!hasLocal || !hasRemote) {
      if (base.containsKey(id) || (hasLocal ? l : r) == null) {
        conflicts.add(id);
      } else {
        records[id] = hasLocal ? l : r;
      }
      continue;
    }
    if (_same(l, r)) {
      records[id] = l;
    } else if (doseHistory &&
        (l?['status'] == 'taken' ||
            r?['status'] == 'taken' ||
            b?['status'] == 'taken')) {
      conflicts.add(id);
    } else if (base.containsKey(id) && _same(l, b)) {
      // Never resurrect a tombstoned record through an ordinary edit.
      if (b == null && r != null) {
        conflicts.add(id);
      } else {
        records[id] = r;
      }
    } else if (base.containsKey(id) && _same(r, b)) {
      if (b == null && l != null) {
        conflicts.add(id);
      } else {
        records[id] = l;
      }
    } else {
      conflicts.add(id);
    }
  }
  return HealthMergeResult(records, conflicts);
}
