import 'dart:convert';

import 'health_cloud_repository.dart';
import 'health_snapshot.dart';
import 'health_sync_coordinator.dart';
import 'health_sync_review.dart';
import 'health_vault.dart';

/// Another sync, restore or deletion is running for this account.
class HealthSyncBusy implements Exception {
  const HealthSyncBusy();
  @override
  String toString() => 'Operação em andamento.';
}

/// Result of applying a reviewed sync.
class HealthSyncOutcome {
  const HealthSyncOutcome(this.revision, {required this.localChanged});
  final int revision;

  /// True when local data was replaced. The encrypted recovery journal is
  /// then kept until the user finalizes or rolls back in the panel.
  final bool localChanged;
}

/// Restore preview: the remote backup and what applying it would change.
class HealthRestorePreview {
  const HealthRestorePreview(this.backup, this.changes);
  final HealthCloudBackup backup;
  final HealthChangeSummary changes;
}

/// Sync flows. Every operation is single-flight per account and leaves local
/// data untouched on failure. Local changes are applied only after the cloud
/// commit succeeded, under an encrypted recovery journal.
class HealthSyncService {
  HealthSyncService({
    required this.repository,
    required this.vault,
    required this.readLocal,
    required this.restoreLocal,
    DateTime Function()? clock,
  }) : clock = clock ?? DateTime.now {
    if (repository.accountId != vault.accountId) {
      throw ArgumentError('Conta incompatível.');
    }
  }

  final HealthBackupRepository repository;
  final HealthVault vault;
  final Map<String, dynamic> Function() readLocal;
  final Future<void> Function(Map<String, dynamic>) restoreLocal;
  final DateTime Function() clock;
  static final Set<String> _activeAccounts = {};

  /// Whether an operation is running for [accountId] (any instance).
  static bool isRunning(String accountId) =>
      _activeAccounts.contains(accountId);

  Future<T> _exclusive<T>(Future<T> Function() operation) async {
    if (!_activeAccounts.add(repository.accountId)) {
      throw const HealthSyncBusy();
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

  Future<DateTime?> lastSynchronizedAt() async =>
      (await vault.readCheckpoint())?.lastSuccess;

  /// Backup without review: uploads only when the merge leaves local records
  /// unchanged. Remote changes or conflicts throw [HealthCloudConflict] and
  /// must go through [prepareReview].
  Future<int> synchronize({
    bool allowFirstUpload = false,
    bool allowRecreate = false,
  }) =>
      _exclusive(() async {
        await _requireNoJournal();
        final checkpoint = await vault.readCheckpoint();
        final coordinator = HealthSyncCoordinator(repository);
        final before = readLocal();
        final prepared = await coordinator.prepare(
          localBackup: before,
          base: checkpoint?.backup,
          allowFirstUpload: allowFirstUpload,
          allowRecreate: allowRecreate,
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
          clock(),
        );
        await vault.clearReviewNeeded();
        return revision;
      });

  /// Weekly sync on app open. Never applies remote data; anything needing a
  /// decision is flagged for the panel instead.
  Future<bool> synchronizeIfDue(DateTime now) async {
    final checkpoint = await vault.readCheckpoint();
    if (!HealthSyncCoordinator.isDue(
      checkpoint?.lastSuccess,
      now,
      enabled: await vault.weeklyEnabled(),
    )) {
      return false;
    }
    try {
      await synchronize();
    } on HealthCloudBackupDeleted {
      await vault.markReviewNeeded(HealthVault.reviewDeleted);
      rethrow;
    } on HealthCloudBackupMissing {
      await vault.markReviewNeeded(HealthVault.reviewMissing);
      rethrow;
    } on HealthCloudConflict {
      await vault.markReviewNeeded(HealthVault.reviewConflict);
      rethrow;
    }
    return true;
  }

  /// Step 1 of a manual sync: compare without changing anything.
  Future<HealthSyncReview> prepareReview({
    bool allowFirstUpload = false,
    bool allowRecreate = false,
  }) =>
      _exclusive(() async {
        await _requireNoJournal();
        final checkpoint = await vault.readCheckpoint();
        final prepared = await HealthSyncCoordinator(repository).prepare(
          localBackup: readLocal(),
          base: checkpoint?.backup,
          allowFirstUpload: allowFirstUpload,
          allowRecreate: allowRecreate,
        );
        return HealthSyncReview(prepared,
            recreatesDeletedBackup: allowRecreate &&
                prepared.remoteRevision != null &&
                prepared.remoteSnapshot == null);
      });

  /// Step 2: commit the reviewed result. The cloud is written first with a
  /// revision check; local data is then replaced under the recovery journal
  /// only if the result differs from it. Any failure leaves local data as it
  /// was and the previous checkpoint in place.
  Future<HealthSyncOutcome> commitReview(
    HealthSyncReview review,
    Map<String, HealthConflictChoice> choices,
  ) =>
      _exclusive(() async {
        await _requireNoJournal();
        final resolved = review.resolve(choices);
        final candidate = resolved.restoreCandidate();
        final before = readLocal();
        final revision = await HealthSyncCoordinator(repository).commitCloud(
          resolved,
          currentLocalBackup: before,
        );
        final localChanged = !sameLocal(before, candidate);
        if (localChanged) {
          await vault.beginRestore(before);
          if (!sameLocal(before, readLocal())) {
            // Retain the journal. Never overwrite newly recorded doses.
            throw const HealthCloudConflict();
          }
          await restoreLocal(candidate);
          if (!sameLocal(candidate, readLocal())) {
            throw StateError('Sincronização exige revisão.');
          }
        } else if (!sameLocal(before, readLocal())) {
          throw const HealthCloudConflict();
        }
        await vault.saveCheckpoint(
          HealthCloudBackup(revision, resolved.plan.payload),
          clock(),
        );
        await vault.clearReviewNeeded();
        return HealthSyncOutcome(revision, localChanged: localChanged);
      });

  Future<HealthCloudBackup?> previewRestore() => repository.read();

  /// Remote backup plus a summary of what restoring it would change here.
  /// Null when there is no backup; throws [HealthCloudBackupDeleted] for a
  /// deletion marker.
  Future<HealthRestorePreview?> restorePreview() async {
    final remote = await repository.read();
    if (remote == null) return null;
    if (remote.deleted) throw HealthCloudBackupDeleted(remote.deletedAt);
    // Validate before showing anything.
    HealthSnapshot.restoreCandidate(remote.payload);
    final local = HealthSnapshot.stageLegacy(readLocal());
    return HealthRestorePreview(
      remote,
      HealthChangeSummary.between(local, remote.payload),
    );
  }

  /// Caller must present the preview and obtain explicit confirmation.
  /// A failed or interrupted restore leaves the encrypted journal intact.
  Future<void> restore(HealthCloudBackup reviewed) => _exclusive(() async {
        await _requireNoJournal();
        if (reviewed.deleted) {
          throw HealthCloudBackupDeleted(reviewed.deletedAt);
        }
        final before = readLocal();
        final current = await repository.read();
        if (current == null ||
            current.deleted ||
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
        await vault.saveCheckpoint(current, clock());
        await vault.clearReviewNeeded();
        // The UI must explicitly acknowledge and clear the journal.
      });

  /// Deletes only this app's backup for this account: the row is replaced by
  /// an encrypted deletion marker at the next revision (no health data). The
  /// local checkpoint is kept, so this and other devices see a deletion newer
  /// than their base and refuse to upload without explicit confirmation.
  Future<int> deleteBackup(HealthCloudBackup reviewed) => _exclusive(() async {
        await _requireNoJournal();
        final current = await repository.read();
        if (current == null ||
            current.deleted ||
            current.revision != reviewed.revision ||
            jsonEncode(_canonical(current.payload)) !=
                jsonEncode(_canonical(reviewed.payload))) {
          throw const HealthCloudConflict();
        }
        // Disable the local periodic schedule before deleting.
        await vault.setWeeklyEnabled(false);
        final revision = await repository.markDeleted(
          expectedRevision: reviewed.revision,
          at: clock(),
        );
        await vault.revoke();
        await vault.clearReviewNeeded();
        return revision;
      });
}
