import 'dart:convert';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'health_consent.dart';
import 'health_envelope.dart';
import 'health_recovery_key.dart';

class HealthVault {
  HealthVault(this.accountId, {FlutterSecureStorage? storage})
      : storage = storage ?? const FlutterSecureStorage() {
    if (accountId.isEmpty) throw ArgumentError('Conta inválida.');
  }
  final String accountId;
  final FlutterSecureStorage storage;
  String get _key => 'miau_health_key_v1_$accountId';
  String get _consent => 'miau_health_consent_v1_$accountId';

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
  }

  Future<void> forgetLocalSecrets() async {
    await storage.delete(key: _key);
    await storage.delete(key: _consent);
  }
}
