import 'package:cryptography/cryptography.dart';

import 'health_envelope.dart';
import 'health_snapshot.dart';

typedef HealthCloudRequest = Future<List<Map<String, dynamic>>> Function(
  String method,
  Map<String, String> filters,
  Map<String, dynamic>? body,
);

class HealthCloudConflict implements Exception {
  const HealthCloudConflict();
}

/// The remote backup was deleted (tombstone) after this device's last sync.
/// Recreating it requires explicit confirmation.
class HealthCloudBackupDeleted extends HealthCloudConflict {
  const HealthCloudBackupDeleted(this.deletedAt);
  final DateTime? deletedAt;
}

/// No remote backup and no local sync history: creating the first backup
/// requires explicit confirmation.
class HealthCloudFirstUploadRequired extends HealthCloudConflict {
  const HealthCloudFirstUploadRequired();
}

/// A remote backup exists but this device never synchronized with it.
/// Use the restore preview instead of a merge.
class HealthCloudRestoreRequired extends HealthCloudConflict {
  const HealthCloudRestoreRequired();
}

/// This device synchronized before, but the remote row is gone (removed
/// outside the app, e.g. account data purge). Never recreate silently.
class HealthCloudBackupMissing extends HealthCloudConflict {
  const HealthCloudBackupMissing();
}

/// A remote state. A tombstone ([deleted]) has an empty payload: it keeps the
/// revision counter monotonic so old devices cannot recreate data silently.
class HealthCloudBackup {
  const HealthCloudBackup(this.revision, this.payload) : deletedAt = null;
  const HealthCloudBackup.tombstone(this.revision, DateTime this.deletedAt)
      : payload = const {};
  final int revision;
  final Map<String, dynamic> payload;
  final DateTime? deletedAt;
  bool get deleted => deletedAt != null;
}

/// Transport of encrypted snapshots only. The caller supplies a gated,
/// authenticated request implementation. No local medication data is changed.
abstract interface class HealthBackupRepository {
  String get accountId;
  Future<HealthCloudBackup?> read();
  Future<int> write(
    Map<String, dynamic> snapshot, {
    required int? expectedRevision,
    bool allowRecreate = false,
  });
  Future<int> markDeleted({
    required int expectedRevision,
    required DateTime at,
  });
}

class HealthCloudRepository implements HealthBackupRepository {
  HealthCloudRepository({
    required this.accountId,
    required this.key,
    required this.request,
  }) {
    if (accountId.isEmpty) throw ArgumentError('Conta inválida.');
  }

  static const appId = 'miau-remedios';
  @override
  final String accountId;
  final SecretKey key;
  final HealthCloudRequest request;

  Map<String, String> _filters([int? revision]) => {
        'user_id': 'eq.$accountId',
        'app_id': 'eq.$appId',
        if (revision != null) 'revision': 'eq.$revision',
        'select': 'user_id,app_id,revision,payload',
      };

  int _revision(Map<String, dynamic> row) {
    final revision = row['revision'];
    if (row['user_id'] != accountId ||
        row['app_id'] != appId ||
        revision is! int ||
        revision < 1) {
      throw const FormatException('Backup inválido.');
    }
    return revision;
  }

  @override
  Future<HealthCloudBackup?> read() async {
    final rows = await request('GET', _filters(), null);
    if (rows.isEmpty) return null;
    if (rows.length != 1) throw const FormatException('Backup inválido.');
    final row = rows.single;
    final revision = _revision(row);
    final decoded = await HealthEnvelope.open(
      Map<String, dynamic>.from(row['payload'] as Map),
      key,
      accountId,
    );
    if (decoded['revision'] == revision && decoded['deleted'] == true) {
      final at = DateTime.tryParse('${decoded['deletedAt']}');
      if (at == null || decoded.length != 3) {
        throw const FormatException('Registro de exclusão inválido.');
      }
      return HealthCloudBackup.tombstone(revision, at.toUtc());
    }
    if (decoded['revision'] != revision ||
        decoded['snapshot'] is! Map ||
        !HealthSnapshot.supportsSnapshotVersion(
            (decoded['snapshot'] as Map)['schemaVersion'])) {
      throw const FormatException('Revisão ou formato incompatível.');
    }
    return HealthCloudBackup(
      revision,
      Map<String, dynamic>.from(decoded['snapshot'] as Map),
    );
  }

  /// A null expectedRevision represents explicit creation only.
  /// Never use an unconditional upsert: another device may have newer data.
  @override
  Future<int> write(
    Map<String, dynamic> snapshot, {
    required int? expectedRevision,
    bool allowRecreate = false,
  }) async {
    if (snapshot['schemaVersion'] != HealthSnapshot.currentSchemaVersion ||
        (expectedRevision != null && expectedRevision < 1)) {
      throw const FormatException('Backup inválido.');
    }
    final next = (expectedRevision ?? 0) + 1;
    final envelope = await HealthEnvelope.seal(
      {'revision': next, 'snapshot': snapshot},
      key,
      accountId,
    );
    final rows = await request(
      expectedRevision == null ? 'POST' : 'PATCH',
      expectedRevision == null
          ? {'select': 'user_id,app_id,revision,payload'}
          : _filters(expectedRevision),
      {
        if (expectedRevision == null) 'user_id': accountId,
        if (expectedRevision == null) 'app_id': appId,
        'revision': next,
        'payload': envelope,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
    );
    if (rows.length != 1 || _revision(rows.single) != next) {
      throw const HealthCloudConflict();
    }
    return next;
  }

  /// Replaces the backup with an encrypted deletion marker (no health data)
  /// at the next revision. Scoped by owner, app and the exact observed
  /// revision. The row stays so revisions never restart: a device holding an
  /// older base sees the newer deletion and refuses to upload.
  @override
  Future<int> markDeleted({
    required int expectedRevision,
    required DateTime at,
  }) async {
    if (expectedRevision < 1) {
      throw const FormatException('Revisão inválida.');
    }
    final next = expectedRevision + 1;
    final envelope = await HealthEnvelope.seal(
      {
        'revision': next,
        'deleted': true,
        'deletedAt': at.toUtc().toIso8601String(),
      },
      key,
      accountId,
    );
    final rows = await request('PATCH', _filters(expectedRevision), {
      'revision': next,
      'payload': envelope,
      'updated_at': at.toUtc().toIso8601String(),
    });
    if (rows.length != 1 || _revision(rows.single) != next) {
      throw const HealthCloudConflict();
    }
    return next;
  }

  /// Physically removes the row. Not used by the app: it would restart the
  /// revision counter. Kept for completeness; only the selected app, owner
  /// and exact observed revision can be deleted.
  Future<void> delete({required int expectedRevision}) async {
    if (expectedRevision < 1) {
      throw const FormatException('Revisão inválida.');
    }
    final rows = await request('DELETE', _filters(expectedRevision), null);
    if (rows.length != 1 || _revision(rows.single) != expectedRevision) {
      throw const HealthCloudConflict();
    }
  }
}
