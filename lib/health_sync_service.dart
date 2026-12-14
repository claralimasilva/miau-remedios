import 'dart:convert';

import 'health_cloud_repository.dart';
import 'health_snapshot.dart';
import 'health_sync_coordinator.dart';
import 'health_vault.dart';

/// Conservative sync: only upload when the merge leaves the local records
/// unchanged. Remote changes require a separate reviewed restore.
class HealthSyncService {
  HealthSyncService({
    required this.repository,
    required this.vault,
    required this.readLocal,
    required this.restoreLocal,
  }) {
    if (repository.accountId != vault.accountId) {
      throw ArgumentError('Conta incompatível.');
    }
  }

  final HealthCloudRepository repository;
  final HealthVault vault;
  final Map<String, dynamic> Function() readLocal;
  final Future<void> Function(Map<String, dynamic>) restoreLocal;
  static final Set<String> _activeAccounts = {};

  Future<T> _exclusive<T>(Future<T> Function() operation) async {
    if (!_activeAccounts.add(repository.accountId)) {
      throw StateError('Operação em andamento.');
    }
    try {
      return await operation();
    } finally {
      _activeAccounts.remove(repository.accountId);
    }
  }

  Future<void> _requireNoJournal() async {
    if (await vault.readRestoreJournal() != null) {
      throw StateError('Resolva a restauração anterior.');
    }
  }

  static Object? _canonical(Object? value) {
    if (value is Map) {
      final keys = value.keys.cast<String>().toList()..sort();
      return {for (final key in keys) key: _canonical(value[key])};
    }
    if (value is List) return value.map(_canonical).toList();
    return value;
  }

  static bool sameLocal(Map<String, dynamic> a, Map<String, dynamic> b) =>
      jsonEncode(_canonical(HealthSnapshot.stageLegacy(a))) ==
      jsonEncode(_canonical(HealthSnapshot.stageLegacy(b)));

  Future<int> synchronize({bool allowFirstUpload = false}) =>
      _exclusive(() async {
        await _requireNoJournal();
        final checkpoint = await vault.readCheckpoint();
        final coordinator = HealthSyncCoordinator(repository);
        final before = readLocal();
        final prepared = await coordinator.prepare(
          localBackup: before,
          base: checkpoint?.backup,
          allowFirstUpload: allowFirstUpload,
        );
        if (!prepared.canCommit ||
            !sameLocal(before, prepared.restoreCandidate())) {
          throw const HealthCloudConflict();
        }
        final revision = await coordinator.commitCloud(
          prepared,
          currentLocalBackup: readLocal(),
        );
        // If local data changed during the request, it must be reviewed,
        // not silently recorded as the synchronized baseline.
        if (!sameLocal(before, readLocal())) {
          throw const HealthCloudConflict();
        }
        await vault.saveCheckpoint(
          HealthCloudBackup(revision, prepared.plan.payload),
          DateTime.now(),
        );
        return revision;
      });

  Future<bool> synchronizeIfDue(DateTime now) async {
    final checkpoint = await vault.readCheckpoint();
    if (!HealthSyncCoordinator.isDue(
      checkpoint?.lastSuccess,
      now,
      enabled: await vault.weeklyEnabled(),
    )) {
      return false;
    }
    await synchronize();
    return true;
  }

  Future<HealthCloudBackup?> previewRestore() => repository.read();

  /// Caller must present the preview and obtain explicit confirmation.
  /// A failed or interrupted restore leaves the encrypted journal intact.
  Future<void> restore(HealthCloudBackup reviewed) => _exclusive(() async {
        await _requireNoJournal();
        final before = readLocal();
        final current = await repository.read();
        if (current == null ||
            current.revision != reviewed.revision ||
            jsonEncode(_canonical(current.payload)) !=
                jsonEncode(_canonical(reviewed.payload))) {
          throw const HealthCloudConflict();
        }
        final candidate = HealthSnapshot.restoreCandidate(current.payload);
        await vault.beginRestore(before);
        if (!sameLocal(before, readLocal())) {
          // Retain the journal. Never overwrite newly recorded doses.
          throw const HealthCloudConflict();
        }
        await restoreLocal(candidate);
        if (!sameLocal(candidate, readLocal())) {
          throw StateError('Restauração exige revisão.');
        }
        await vault.saveCheckpoint(current, DateTime.now());
        // The UI must explicitly acknowledge and clear the journal.
      });

  Future<void> deleteBackup(HealthCloudBackup reviewed) => _exclusive(() async {
        await _requireNoJournal();
        final current = await repository.read();
        if (current == null ||
            current.revision != reviewed.revision ||
            jsonEncode(_canonical(current.payload)) !=
                jsonEncode(_canonical(reviewed.payload))) {
          throw const HealthCloudConflict();
        }
        // Disable the local periodic schedule before deleting.
        await vault.setWeeklyEnabled(false);
        await repository.delete(expectedRevision: reviewed.revision);
        await vault.revoke();
        // Keep the previous checkpoint to block silent recreation.
      });
}
