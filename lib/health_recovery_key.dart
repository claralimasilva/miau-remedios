import 'dart:convert';
import 'package:cryptography/cryptography.dart';

/// A recovery key is independent of the account password. Never log it,
/// send it to the server, or persist it in ordinary preferences.
class HealthRecoveryKey {
  static const _prefix = 'miau-health-v1:';

  static Future<String> encode(SecretKey key) async {
    final bytes = await key.extractBytes();
    if (bytes.length != 32) {
      throw const FormatException('Chave de recuperação inválida.');
    }
    return '$_prefix${base64UrlEncode(bytes)}';
  }

  static SecretKey decode(String input) {
    final text = input.trim();
    if (!text.startsWith(_prefix) || text.length != _prefix.length + 44) {
      throw const FormatException('Chave de recuperação inválida.');
    }
    final bytes = base64Url.decode(text.substring(_prefix.length));
    if (bytes.length != 32) {
      throw const FormatException('Chave de recuperação inválida.');
    }
    return SecretKey(bytes);
  }
}
