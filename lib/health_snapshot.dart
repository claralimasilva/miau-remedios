import 'dart:convert';

/// Stages a copy only. Never writes legacy preferences or schedules alarms.
/// Legacy IDs remain unchanged until an atomic native migration is available.
class HealthSnapshot {
  static String occurrenceId(Map<String, dynamic> row) {
    final id = row['medicationId'];
    final day = row['dateKey'];
    final time = row['scheduledTime'];
    if (id is! int ||
        day is! String ||
        time is! String ||
        !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(day) ||
        !RegExp(r'^(?:[01]\d|2[0-3]):[0-5]\d$').hasMatch(time)) {
      throw const FormatException('Ocorrência inválida.');
    }
    return jsonEncode([id, day, time]);
  }

  static Map<String, dynamic> stageLegacy(Map<String, dynamic> data) {
    // Local backups: v1 (legacy) and v2 (medications carry `schedules`).
    if (data['format'] != 'miau-remedios-backup' ||
        !const [1, 2].contains(data['schemaVersion'])) {
      throw const FormatException('Versão de backup incompatível.');
    }
    final copy = jsonDecode(jsonEncode(data)) as Map<String, dynamic>;
    final medications = <String, Map<String, dynamic>>{};
    final history = <String, Map<String, dynamic>>{};
    for (final value in copy['medications'] as List) {
      final row = Map<String, dynamic>.from(value as Map);
      final id = row['id'];
      if (id is! int || medications.containsKey('$id')) {
        throw const FormatException('Identidade de medicamento inválida.');
      }
      medications['$id'] = row;
    }
    for (final value in copy['history'] as List) {
      final row = Map<String, dynamic>.from(value as Map);
      final id = occurrenceId(row);
      if (history.containsKey(id) &&
          jsonEncode(history[id]) != jsonEncode(row)) {
        throw const FormatException('Histórico exige revisão local.');
      }
      history[id] = row;
    }
    final preferences = <String, dynamic>{
      for (final key in [
        'profileName',
        'themePreference',
        'coins',
        'ownedItems',
        'equippedItem',
        'ownedSkins',
        'equippedSkin'
      ])
        if (copy.containsKey(key)) key: copy[key],
    };
    return {
      'schemaVersion': 2,
      'medications': medications,
      'history': history,
      'preferences': preferences,
    };
  }

  /// Converts an already merged snapshot into a legacy restore candidate.
  /// Tombstones are deliberately retained in the cloud snapshot, not in the
  /// local medication lists. Validate identities before handing it to the store.
  static Map<String, dynamic> restoreCandidate(Map<String, dynamic> snapshot) {
    if (snapshot['schemaVersion'] != 2) {
      throw const FormatException('Versão de backup incompatível.');
    }
    final medications = <Map<String, dynamic>>[];
    final history = <Map<String, dynamic>>[];
    for (final group in ['medications', 'history']) {
      final entries = snapshot[group];
      if (entries is! Map) throw const FormatException('Backup inválido.');
      for (final entry in entries.entries) {
        if (entry.key is! String) {
          throw const FormatException('Identidade inválida.');
        }
        if (entry.value == null) continue;
        final row = Map<String, dynamic>.from(entry.value as Map);
        if (group == 'medications') {
          if (row['id'] is! int || '${row['id']}' != entry.key) {
            throw const FormatException('Medicamento inválido.');
          }
          medications.add(row);
        } else {
          if (occurrenceId(row) != entry.key) {
            throw const FormatException('Ocorrência inválida.');
          }
          history.add(row);
        }
      }
    }
    final preferences = snapshot['preferences'];
    if (preferences is! Map) {
      throw const FormatException('Preferências inválidas.');
    }
    return jsonDecode(jsonEncode({
      for (final key in [
        'profileName',
        'themePreference',
        'coins',
        'ownedItems',
        'equippedItem',
        'ownedSkins',
        'equippedSkin'
      ])
        if (preferences.containsKey(key)) key: preferences[key],
      'format': 'miau-remedios-backup',
      // Local format v2 keeps medication `schedules`; the store accepts 1 and 2.
      'schemaVersion': 2,
      'medications': medications,
      'history': history,
    })) as Map<String, dynamic>;
  }
}
