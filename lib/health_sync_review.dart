import 'dart:convert';

import 'health_sync_coordinator.dart';
import 'health_sync_plan.dart';

enum HealthConflictChoice { keepLocal, keepRemote }

enum HealthConflictKind { medication, dose, preferences }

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

Map<String, Map<String, dynamic>> _present(
    Map<String, dynamic>? snapshot, String group) {
  final records = snapshot?[group];
  if (records is! Map) return {};
  return {
    for (final entry in records.entries)
      if (entry.value is Map)
        entry.key as String: Map<String, dynamic>.from(entry.value as Map),
  };
}

/// What would change when going from one snapshot to another. Tombstones
/// count as absent. Used for the restore preview and the sync review.
class HealthChangeSummary {
  const HealthChangeSummary({
    this.medicationsAdded = 0,
    this.medicationsRemoved = 0,
    this.medicationsChanged = 0,
    this.stockChanged = 0,
    this.dosesAdded = 0,
    this.dosesRemoved = 0,
    this.dosesChanged = 0,
    this.takenDosesRemoved = 0,
    this.preferencesChanged = false,
    this.coinsBefore,
    this.coinsAfter,
  });

  final int medicationsAdded;
  final int medicationsRemoved;
  final int medicationsChanged;
  final int stockChanged;
  final int dosesAdded;
  final int dosesRemoved;
  final int dosesChanged;
  final int takenDosesRemoved;
  final bool preferencesChanged;
  final Object? coinsBefore;
  final Object? coinsAfter;

  bool get coinsChanged => !_same(coinsBefore, coinsAfter);

  bool get isEmpty =>
      medicationsAdded == 0 &&
      medicationsRemoved == 0 &&
      medicationsChanged == 0 &&
      dosesAdded == 0 &&
      dosesRemoved == 0 &&
      dosesChanged == 0 &&
      !preferencesChanged;

  static HealthChangeSummary between(
    Map<String, dynamic>? from,
    Map<String, dynamic> to,
  ) {
    final fromMeds = _present(from, 'medications');
    final toMeds = _present(to, 'medications');
    final fromDoses = _present(from, 'history');
    final toDoses = _present(to, 'history');
    var medsChanged = 0, stock = 0, dosesChanged = 0, takenRemoved = 0;
    for (final id in fromMeds.keys.where(toMeds.containsKey)) {
      if (!_same(fromMeds[id], toMeds[id])) medsChanged++;
      if (!_same(
          fromMeds[id]!['stockRemaining'], toMeds[id]!['stockRemaining'])) {
        stock++;
      }
    }
    for (final id in fromDoses.keys.where(toDoses.containsKey)) {
      if (!_same(fromDoses[id], toDoses[id])) dosesChanged++;
    }
    for (final id in fromDoses.keys.where((id) => !toDoses.containsKey(id))) {
      if (fromDoses[id]!['status'] == 'taken') takenRemoved++;
    }
    final fromPrefs = from?['preferences'];
    final toPrefs = to['preferences'];
    return HealthChangeSummary(
      medicationsAdded:
          toMeds.keys.where((id) => !fromMeds.containsKey(id)).length,
      medicationsRemoved:
          fromMeds.keys.where((id) => !toMeds.containsKey(id)).length,
      medicationsChanged: medsChanged,
      stockChanged: stock,
      dosesAdded: toDoses.keys.where((id) => !fromDoses.containsKey(id)).length,
      dosesRemoved:
          fromDoses.keys.where((id) => !toDoses.containsKey(id)).length,
      dosesChanged: dosesChanged,
      takenDosesRemoved: takenRemoved,
      preferencesChanged: !_same(fromPrefs, toPrefs),
      coinsBefore: fromPrefs is Map ? fromPrefs['coins'] : null,
      coinsAfter: toPrefs is Map ? toPrefs['coins'] : null,
    );
  }

  /// Portuguese, user-facing lines. Counts only, no record contents.
  List<String> describe() {
    if (isEmpty) return const ['Nenhuma alteração.'];
    String part(int n, String one, String many) => '$n ${n == 1 ? one : many}';
    final lines = <String>[];
    final meds = [
      if (medicationsAdded > 0)
        part(medicationsAdded, 'adicionado', 'adicionados'),
      if (medicationsRemoved > 0)
        part(medicationsRemoved, 'removido', 'removidos'),
      if (medicationsChanged > 0)
        part(medicationsChanged, 'alterado', 'alterados'),
    ];
    if (meds.isNotEmpty) lines.add('Medicamentos: ${meds.join(', ')}.');
    if (stockChanged > 0) {
      lines.add(
          'Estoque alterado em ${part(stockChanged, 'medicamento', 'medicamentos')}.');
    }
    final doses = [
      if (dosesAdded > 0) part(dosesAdded, 'adicionado', 'adicionados'),
      if (dosesRemoved > 0) part(dosesRemoved, 'removido', 'removidos'),
      if (dosesChanged > 0) part(dosesChanged, 'alterado', 'alterados'),
    ];
    if (doses.isNotEmpty) lines.add('Registros de dose: ${doses.join(', ')}.');
    if (takenDosesRemoved > 0) {
      lines.add(
          'Atenção: ${part(takenDosesRemoved, 'dose tomada deixa', 'doses tomadas deixam')} de constar no histórico.');
    }
    if (coinsChanged) {
      lines.add('Moedas: ${coinsBefore ?? 0} → ${coinsAfter ?? 0}.');
    }
    if (preferencesChanged && !coinsChanged) {
      lines.add('Preferências (perfil, tema ou itens) alteradas.');
    } else if (preferencesChanged) {
      lines.add('Preferências também podem mudar (perfil, tema ou itens).');
    }
    return lines;
  }
}

/// One record that changed on both sides. The user must pick a side; no
/// value is ever combined or inferred (a dose is never created).
class HealthConflictItem {
  const HealthConflictItem({
    required this.key,
    required this.kind,
    required this.id,
    required this.local,
    required this.hasLocal,
    required this.remote,
    required this.hasRemote,
    required this.hasBase,
  });

  final String key;
  final HealthConflictKind kind;
  final String? id;
  final Object? local;
  final bool hasLocal;
  final Object? remote;
  final bool hasRemote;
  final bool hasBase;

  String get group => switch (kind) {
        HealthConflictKind.medication => 'medications',
        HealthConflictKind.dose => 'history',
        HealthConflictKind.preferences => 'preferences',
      };

  String get title {
    final record = (local is Map ? local : remote) as Map?;
    return switch (kind) {
      HealthConflictKind.medication =>
        'Medicamento: ${record?['name'] ?? 'sem nome'}',
      HealthConflictKind.dose =>
        'Dose: ${record?['medicationName'] ?? 'medicamento'} em '
            '${_date(record?['dateKey'])} às ${record?['scheduledTime'] ?? '--:--'}',
      HealthConflictKind.preferences => 'Moedas, itens e preferências',
    };
  }

  static String _date(Object? key) {
    final parts = '$key'.split('-');
    return parts.length == 3 ? '${parts[2]}/${parts[1]}/${parts[0]}' : '$key';
  }

  static String _status(Object? status) => switch (status) {
        'taken' => 'tomada',
        'skipped' => 'pulada',
        'missed' => 'esquecida',
        _ => 'registrada ($status)',
      };

  /// Short description of one side, shown only on screen.
  String describe(HealthConflictChoice side) {
    final present =
        side == HealthConflictChoice.keepLocal ? hasLocal : hasRemote;
    final value = side == HealthConflictChoice.keepLocal ? local : remote;
    if (!present) return 'sem registro';
    if (value == null) return 'excluído';
    final row = value as Map;
    return switch (kind) {
      HealthConflictKind.medication => [
          '${row['name'] ?? 'sem nome'}',
          if (row['amount'] != null && '${row['amount']}'.isNotEmpty)
            '${row['amount']}',
          if (row['times'] is List)
            'horários ${(row['times'] as List).join(', ')}',
          if (row['stockRemaining'] != null)
            'estoque ${row['stockRemaining']} ${row['stockUnit'] ?? ''}'.trim(),
        ].join(' · '),
      HealthConflictKind.dose => [
          _status(row['status']),
          if (row['takenAt'] != null) 'registrada em ${row['takenAt']}',
          if (row['stockConsumed'] is num && (row['stockConsumed'] as num) > 0)
            'estoque usado ${row['stockConsumed']}',
        ].join(' · '),
      HealthConflictKind.preferences => [
          'moedas ${row['coins'] ?? 0}',
          if (row['ownedSkins'] is List)
            '${(row['ownedSkins'] as List).length} gato(s)',
          if (row['ownedItems'] is List)
            '${(row['ownedItems'] as List).length} item(ns)',
          if (row['profileName'] is String &&
              (row['profileName'] as String).isNotEmpty)
            'perfil ${row['profileName']}',
        ].join(' · '),
    };
  }
}

/// A prepared sync together with everything the user must review.
class HealthSyncReview {
  HealthSyncReview(this.prepared, {this.recreatesDeletedBackup = false})
      : conflicts = _conflicts(prepared);

  final PreparedHealthSync prepared;
  final List<HealthConflictItem> conflicts;
  final bool recreatesDeletedBackup;

  bool get createsBackup =>
      prepared.remoteRevision == null || recreatesDeletedBackup;

  static List<HealthConflictItem> _conflicts(PreparedHealthSync prepared) {
    final items = <HealthConflictItem>[];
    final keys = prepared.plan.conflicts.toList()..sort();
    for (final key in keys) {
      if (key == 'preferences') {
        items.add(HealthConflictItem(
          key: key,
          kind: HealthConflictKind.preferences,
          id: null,
          local: prepared.localSnapshot['preferences'],
          hasLocal: true,
          remote: prepared.remoteSnapshot?['preferences'],
          hasRemote: prepared.remoteSnapshot != null,
          hasBase: prepared.baseSnapshot != null,
        ));
        continue;
      }
      final slash = key.indexOf('/');
      final group = key.substring(0, slash);
      final id = key.substring(slash + 1);
      Map? records(Map<String, dynamic>? snapshot) => snapshot?[group] as Map?;
      final local = records(prepared.localSnapshot);
      final remote = records(prepared.remoteSnapshot);
      final base = records(prepared.baseSnapshot);
      items.add(HealthConflictItem(
        key: key,
        kind: group == 'medications'
            ? HealthConflictKind.medication
            : HealthConflictKind.dose,
        id: id,
        local: local?[id],
        hasLocal: local?.containsKey(id) ?? false,
        remote: remote?[id],
        hasRemote: remote?.containsKey(id) ?? false,
        hasBase: base?.containsKey(id) ?? false,
      ));
    }
    return items;
  }

  bool isComplete(Map<String, HealthConflictChoice> choices) =>
      conflicts.every((item) => choices.containsKey(item.key));

  /// Payload with every conflict resolved by an explicit choice. With
  /// [fallback], unresolved items use it (only for live previews).
  Map<String, dynamic> resolvedPayload(
    Map<String, HealthConflictChoice> choices, {
    HealthConflictChoice? fallback,
  }) {
    final payload =
        jsonDecode(jsonEncode(prepared.plan.payload)) as Map<String, dynamic>;
    for (final item in conflicts) {
      final choice = choices[item.key] ?? fallback;
      if (choice == null) {
        throw StateError('Escolha uma versão para cada conflito.');
      }
      final keepLocal = choice == HealthConflictChoice.keepLocal;
      final present = keepLocal ? item.hasLocal : item.hasRemote;
      final value =
          jsonDecode(jsonEncode(keepLocal ? item.local : item.remote));
      if (item.kind == HealthConflictKind.preferences) {
        payload['preferences'] = present ? value : <String, dynamic>{};
        continue;
      }
      final records = payload[item.group] as Map<String, dynamic>;
      if (present) {
        records[item.id!] = value;
      } else if (item.hasBase) {
        records[item.id!] = null;
      } else {
        records.remove(item.id);
      }
    }
    return payload;
  }

  /// What this device would change, given the current choices.
  HealthChangeSummary localChanges(Map<String, HealthConflictChoice> choices) =>
      HealthChangeSummary.between(
        prepared.localSnapshot,
        resolvedPayload(choices, fallback: HealthConflictChoice.keepLocal),
      );

  /// What the cloud backup would change, given the current choices.
  HealthChangeSummary cloudChanges(Map<String, HealthConflictChoice> choices) =>
      HealthChangeSummary.between(
        prepared.remoteSnapshot,
        resolvedPayload(choices, fallback: HealthConflictChoice.keepRemote),
      );

  PreparedHealthSync resolve(Map<String, HealthConflictChoice> choices) {
    if (!isComplete(choices)) {
      throw StateError('Escolha uma versão para cada conflito.');
    }
    return PreparedHealthSync(
      plan: HealthSyncPlan(
          payload: resolvedPayload(choices), conflicts: const {}),
      remoteRevision: prepared.remoteRevision,
      localSnapshot: prepared.localSnapshot,
      remoteSnapshot: prepared.remoteSnapshot,
      baseSnapshot: prepared.baseSnapshot,
    );
  }
}
