import 'package:cryptography/cryptography.dart';

import 'health_cloud_repository.dart';
import 'health_envelope.dart';
import 'health_snapshot.dart';

typedef HealthGatewayRequest = Future<Map<String, dynamic>> Function(
    Map<String, dynamic> body);

/// Separate per-device capability. Never includes the AES recovery key.
class HealthGatewayCredential {
  HealthGatewayCredential(this.deviceId, this.deviceToken) {
    if (!_uuid.hasMatch(deviceId) || !_token.hasMatch(deviceToken)) {
      throw const FormatException('Dispositivo inválido.');
    }
  }

  static final _uuid = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');
  static final _token = RegExp(r'^[0-9a-f]{64}$');
  final String deviceId;
  final String deviceToken;

  factory HealthGatewayCredential.fromJson(Map<String, dynamic> data) {
    if (data['deviceId'] is! String || data['deviceToken'] is! String) {
      throw const FormatException('Dispositivo inválido.');
    }
    return HealthGatewayCredential(
        data['deviceId'] as String, data['deviceToken'] as String);
  }

  Map<String, dynamic> toJson() =>
      {'deviceId': deviceId, 'deviceToken': deviceToken};
}

/// Protocol for the isolated server. Deletion is server metadata with no
/// ciphertext; snapshots still authenticate owner and revision inside AEAD.
/// The server is trusted for tombstone availability, not plaintext integrity.
class HealthGatewayRepository implements HealthBackupRepository {
  HealthGatewayRepository({
    required this.accountId,
    required this.key,
    required this.credential,
    required this.request,
  });
  @override
  final String accountId;
  final SecretKey key;
  final HealthGatewayCredential credential;
  final HealthGatewayRequest request;

  Future<Map<String, dynamic>> _send(String action,
          [Map<String, dynamic> fields = const {}]) =>
      request({
        'action': action,
        ...credential.toJson(),
        ...fields,
      });

  @override
  Future<HealthCloudBackup?> read() async {
    final state = await _send('read');
    final revision = state['revision'];
    final deleted = state['deleted'];
    if (revision is! int || revision < 0 || deleted is! bool) {
      throw const FormatException('Backup inválido.');
    }
    if (deleted) {
      if (state['payload'] != null) {
        throw const FormatException('Marcador inválido.');
      }
      if (revision == 0 && state['deleted_at'] == null) return null;
      final at = DateTime.tryParse('${state['deleted_at']}');
      if (revision == 0 || at == null) {
        throw const FormatException('Marcador inválido.');
      }
      return HealthCloudBackup.tombstone(revision, at.toUtc());
    }
    if (revision == 0 ||
        state['deleted_at'] != null ||
        state['payload'] is! Map) {
      throw const FormatException('Backup inválido.');
    }
    final decoded = await HealthEnvelope.open(
        Map<String, dynamic>.from(state['payload'] as Map), key, accountId);
    final snapshot = decoded['snapshot'];
    if (decoded['revision'] != revision ||
        snapshot is! Map ||
        !HealthSnapshot.supportsSnapshotVersion(snapshot['schemaVersion'])) {
      throw const FormatException('Revisão ou formato incompatível.');
    }
    return HealthCloudBackup(revision, Map<String, dynamic>.from(snapshot));
  }

  @override
  Future<int> write(
    Map<String, dynamic> snapshot, {
    required int? expectedRevision,
    bool allowRecreate = false,
  }) async {
    if (snapshot['schemaVersion'] != HealthSnapshot.currentSchemaVersion ||
        (expectedRevision != null && expectedRevision < 1) ||
        (allowRecreate && expectedRevision == null)) {
      throw const FormatException('Backup inválido.');
    }
    final expected = expectedRevision ?? 0;
    final next = expected + 1;
    final envelope = await HealthEnvelope.seal(
        {'revision': next, 'snapshot': snapshot}, key, accountId);
    final result = await _send(allowRecreate ? 'recreate' : 'write', {
      'expectedRevision': expected,
      'envelope': envelope,
      if (allowRecreate) 'confirmed': true,
    });
    if (result['revision'] != next) throw const HealthCloudConflict();
    return next;
  }

  @override
  Future<int> markDeleted({
    required int expectedRevision,
    required DateTime at,
  }) async {
    if (expectedRevision < 1) throw const FormatException('Revisão inválida.');
    final result = await _send('delete', {
      'expectedRevision': expectedRevision,
      'confirmed': true,
    });
    if (result['revision'] != expectedRevision + 1) {
      throw const HealthCloudConflict();
    }
    return expectedRevision + 1;
  }
}
