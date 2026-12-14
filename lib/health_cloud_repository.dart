import 'package:cryptography/cryptography.dart';

import 'health_envelope.dart';

typedef HealthCloudRequest = Future<List<Map<String, dynamic>>> Function(
  String method,
  Map<String, String> filters,
  Map<String, dynamic>? body,
);

class HealthCloudConflict implements Exception {
  const HealthCloudConflict();
}

class HealthCloudBackup {
  const HealthCloudBackup(this.revision, this.payload);
  final int revision;
  final Map<String, dynamic> payload;
}

/// Transport of encrypted snapshots only. The caller supplies a gated,
/// authenticated request implementation. No local medication data is changed.
class HealthCloudRepository {
  HealthCloudRepository({
    required this.accountId,
    required this.key,
    required this.request,
  }) {
    if (accountId.isEmpty) throw ArgumentError('Conta inválida.');
  }

  static const appId = 'miau-remedios';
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
    if (decoded['revision'] != revision ||
        decoded['snapshot'] is! Map ||
        (decoded['snapshot'] as Map)['schemaVersion'] != 2) {
      throw const FormatException('Revisão ou formato incompatível.');
    }
    return HealthCloudBackup(
      revision,
      Map<String, dynamic>.from(decoded['snapshot'] as Map),
    );
  }

  /// A null expectedRevision represents explicit creation only.
  /// Never use an unconditional upsert: another device may have newer data.
  Future<int> write(
    Map<String, dynamic> snapshot, {
    required int? expectedRevision,
  }) async {
    if (snapshot['schemaVersion'] != 2 ||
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

  /// Only the selected app, owner and exact observed revision can be deleted.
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
