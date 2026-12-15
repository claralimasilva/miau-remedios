import 'dart:convert';
import 'package:cryptography/cryptography.dart';

/// Offline-only prototype. The recovery key must never be sent to Supabase.
class HealthEnvelope {
  static final _cipher = AesGcm.with256bits();
  static const version = 1;
  static const maxPlaintextBytes = 7 * 1024 * 1024;

  static Future<SecretKey> newKey() => _cipher.newSecretKey();

  static List<int> _aad(String accountId) {
    if (accountId.isEmpty) throw const FormatException('Conta inválida.');
    return utf8.encode(jsonEncode(['miau-remedios', version, accountId]));
  }

  static Future<Map<String, dynamic>> seal(
    Map<String, dynamic> payload,
    SecretKey key,
    String accountId,
  ) async {
    final bytes = utf8.encode(jsonEncode(payload));
    if (bytes.length > maxPlaintextBytes) {
      throw const FormatException('Backup excede o limite.');
    }
    final box =
        await _cipher.encrypt(bytes, secretKey: key, aad: _aad(accountId));
    return {
      'version': version,
      'algorithm': 'AES-256-GCM',
      'nonce': base64Encode(box.nonce),
      'ciphertext': base64Encode(box.cipherText),
      'tag': base64Encode(box.mac.bytes),
    };
  }

  static Future<Map<String, dynamic>> open(
    Map<String, dynamic> envelope,
    SecretKey key,
    String accountId,
  ) async {
    if (envelope.length != 5 ||
        envelope['version'] != version ||
        envelope['algorithm'] != 'AES-256-GCM') {
      throw const FormatException('Envelope incompatível.');
    }
    final nonce = base64Decode(envelope['nonce'] as String);
    final tag = base64Decode(envelope['tag'] as String);
    final encoded = envelope['ciphertext'] as String;
    if (nonce.length != 12 ||
        tag.length != 16 ||
        encoded.length > ((maxPlaintextBytes + 2) ~/ 3) * 4) {
      throw const FormatException('Envelope inválido.');
    }
    final ciphertext = base64Decode(encoded);
    if (ciphertext.length > maxPlaintextBytes) {
      throw const FormatException('Envelope inválido.');
    }
    final bytes = await _cipher.decrypt(
      SecretBox(ciphertext, nonce: nonce, mac: Mac(tag)),
      secretKey: key,
      aad: _aad(accountId),
    );
    return jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
  }
}
