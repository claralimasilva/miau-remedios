import 'dart:convert';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'health_cloud_repository.dart';
import 'health_consent.dart';
import 'health_envelope.dart';
import 'health_gateway_repository.dart';
import 'health_recovery_key.dart';
import 'health_snapshot.dart';

class HealthVault {
  HealthVault(this.accountId, {FlutterSecureStorage? storage})
      : storage = storage ?? const FlutterSecureStorage() {
    if (accountId.isEmpty) throw ArgumentError('Conta inválida.');
  }
  final String accountId;
  final FlutterSecureStorage storage;
  String get _key => 'miau_health_key_v1_$accountId';
  String get _consent => 'miau_health_consent_v1_$accountId';

  String get _device => 'miau_health_gateway_device_v1_$accountId';

  Future<HealthGatewayCredential?> readGatewayCredential() async {
    final raw = await storage.read(key: _device);
    if (raw == null) return null;
    return HealthGatewayCredential.fromJson(
        jsonDecode(raw) as Map<String, dynamic>);
  }

  Future<void> saveGatewayCredential(HealthGatewayCredential credential) =>
      storage.write(key: _device, value: jsonEncode(credential.toJson()));

  Future<void> forgetGatewayCredential() => storage.delete(key: _device);

  Future<SecretKey?> readKey() async {
    final raw = await storage.read(key: _key);
    return raw == null ? null : HealthRecoveryKey.decode(raw);
  }

  Future<String> createRecoveryCode() async {
    final existing = await readKey();
    if (existing != null) return HealthRecoveryKey.encode(existing);
    final key = await HealthEnvelope.newKey();
    final code = await HealthRecoveryKey.encode(key);
    await storage.write(key: _key, value: code);
    return code;
  }

  Future<void> recover(String code) async {
    final key = HealthRecoveryKey.decode(code);
    final canonical = await HealthRecoveryKey.encode(key);
    final previous = await storage.read(key: _key);
    if (previous != null && previous != canonical) {
      throw StateError('Já existe uma chave diferente neste aparelho.');
    }
    await storage.write(key: _key, value: canonical);
  }

  Future<HealthConsent?> readConsent() async {
    final raw = await storage.read(key: _consent);
    if (raw == null) return null;
    final data = jsonDecode(raw) as Map<String, dynamic>;
    return HealthConsent(
      accountId: data['accountId'] as String,
      policyVersion: data['policyVersion'] as int,
      acceptedAt: DateTime.parse(data['acceptedAt'] as String),
      revokedAt: data['revokedAt'] == null
          ? null
          : DateTime.parse(data['revokedAt'] as String),
    );
  }

  Future<void> _writeConsent(HealthConsent consent) => storage.write(
      key: _consent,
      value: jsonEncode({
        'accountId': consent.accountId,
        'policyVersion': consent.policyVersion,
        'acceptedAt': consent.acceptedAt.toUtc().toIso8601String(),
        'revokedAt': consent.revokedAt?.toUtc().toIso8601String(),
      }));

  Future<void> accept() => _writeConsent(HealthConsent(
        accountId: accountId,
        policyVersion: HealthConsent.currentPolicyVersion,
        acceptedAt: DateTime.now().toUtc(),
      ));

  Future<void> revoke() async {
    final consent = await readConsent();
    if (consent != null) {
      await _writeConsent(consent.revoke(DateTime.now().toUtc()));
    }
    await setWeeklyEnabled(false);
  }

  String get _checkpoint => 'miau_health_checkpoint_v1_$accountId';
  String get _weekly => 'miau_health_weekly_v1_$accountId';

  Future<bool> weeklyEnabled() async =>
      await storage.read(key: _weekly) == 'true';

  Future<void> setWeeklyEnabled(bool enabled) =>
      storage.write(key: _weekly, value: enabled.toString());

  Future<void> saveCheckpoint(HealthCloudBackup backup, DateTime at) async {
    final key = await readKey();
    if (key == null || backup.revision < 1) {
      throw StateError('Checkpoint indisponível.');
    }
    final envelope = await HealthEnvelope.seal({
      'kind': 'sync-checkpoint',
      'revision': backup.revision,
      'snapshot': backup.payload,
      'lastSuccess': at.toUtc().toIso8601String(),
    }, key, accountId);
    await storage.write(key: _checkpoint, value: jsonEncode(envelope));
  }

  Future<({HealthCloudBackup backup, DateTime lastSuccess})?>
      readCheckpoint() async {
    final raw = await storage.read(key: _checkpoint);
    if (raw == null) return null;
    final key = await readKey();
    if (key == null) throw StateError('Chave indisponível.');
    final decoded = await HealthEnvelope.open(
      jsonDecode(raw) as Map<String, dynamic>,
      key,
      accountId,
    );
    final revision = decoded['revision'];
    if (decoded['kind'] != 'sync-checkpoint' ||
        revision is! int ||
        revision < 1 ||
        decoded['snapshot'] is! Map ||
        !HealthSnapshot.supportsSnapshotVersion(
            (decoded['snapshot'] as Map)['schemaVersion'])) {
      throw const FormatException('Checkpoint inválido.');
    }
    return (
      backup: HealthCloudBackup(
        revision,
        Map<String, dynamic>.from(decoded['snapshot'] as Map),
      ),
      lastSuccess: DateTime.parse(decoded['lastSuccess'] as String),
    );
  }

  /// Forgets the sync base after the user explicitly confirmed creating a
  /// new backup because the remote one no longer exists.
  Future<void> clearCheckpoint() => storage.delete(key: _checkpoint);

  String get _restoreJournal => 'miau_health_restore_journal_v1_$accountId';

  /// Keep the pre-restore snapshot until the user has verified the result.
  /// A subsequent restore must not overwrite an unresolved journal.
  Future<void> beginRestore(Map<String, dynamic> localBackup) async {
    if (await storage.read(key: _restoreJournal) != null) {
      throw StateError('Existe uma restauração anterior pendente.');
    }
    final key = await readKey();
    if (key == null) throw StateError('Chave indisponível.');
    final snapshot = HealthSnapshot.stageLegacy(localBackup);
    final envelope = await HealthEnvelope.seal({
      'kind': 'restore-journal',
      'snapshot': snapshot,
    }, key, accountId);
    await storage.write(key: _restoreJournal, value: jsonEncode(envelope));
  }

  Future<Map<String, dynamic>?> readRestoreJournal() async {
    final raw = await storage.read(key: _restoreJournal);
    if (raw == null) return null;
    final key = await readKey();
    if (key == null) throw StateError('Chave indisponível.');
    final decoded = await HealthEnvelope.open(
      jsonDecode(raw) as Map<String, dynamic>,
      key,
      accountId,
    );
    if (decoded['kind'] != 'restore-journal' || decoded['snapshot'] is! Map) {
      throw const FormatException('Registro de recuperação inválido.');
    }
    return HealthSnapshot.restoreCandidate(
      Map<String, dynamic>.from(decoded['snapshot'] as Map),
    );
  }

  Future<void> clearRestoreJournal() => storage.delete(key: _restoreJournal);

  String get _review => 'miau_health_review_v1_$accountId';

  /// Reason codes only (never health data): why an automatic sync stopped
  /// and needs the user's review in the account panel.
  static const reviewConflict = 'conflict';
  static const reviewDeleted = 'deleted';
  static const reviewMissing = 'missing';

  Future<void> markReviewNeeded(String reason) =>
      storage.write(key: _review, value: reason);

  Future<String?> readReviewNeeded() => storage.read(key: _review);

  Future<void> clearReviewNeeded() => storage.delete(key: _review);

  Future<void> forgetLocalSecrets() async {
    if (await storage.read(key: _restoreJournal) != null) {
      throw StateError(
          'Resolva a restauração pendente antes de apagar a chave.');
    }
    await storage.delete(key: _key);
    await forgetGatewayCredential();
    await storage.delete(key: _consent);
    await storage.delete(key: _checkpoint);
    await storage.delete(key: _weekly);
    await storage.delete(key: _review);
  }
}
