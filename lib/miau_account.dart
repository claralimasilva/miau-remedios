import 'dart:convert';
import 'dart:io';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Authentication only. No health payload transport exists in this build.
class MiauAccount {
  static const healthCloudEnabled = false;
  static const _origin = 'https://gpdlrimrskohvgcanuod.supabase.co';
  static const _key = 'sb_publishable_s_rss8MaInl5RhnhbaltRQ_ey0oqBMM';
  static const _sessionKey = 'miau_remedios_account_v1';
  final FlutterSecureStorage storage = const FlutterSecureStorage();
  Map<String, dynamic>? _session;
  String? get userId => (_session?['user'] as Map?)?['id'] as String?;
  String? get email => (_session?['user'] as Map?)?['email'] as String?;

  Future<void> load() async {
    final raw = await storage.read(key: _sessionKey);
    _session = raw == null ? null : jsonDecode(raw) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> _request(String path, Map<String, dynamic> body,
      {String? token}) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client
          .postUrl(Uri.parse('$_origin$path'))
          .timeout(const Duration(seconds: 20));
      request.followRedirects = false;
      request.headers.set('apikey', _key);
      request.headers.contentType = ContentType.json;
      if (token != null) request.headers.set('Authorization', 'Bearer $token');
      request.write(jsonEncode(body));
      final response =
          await request.close().timeout(const Duration(seconds: 20));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw StateError('Operação não concluída.');
      }
      final raw = await utf8.decoder
          .bind(response)
          .join()
          .timeout(const Duration(seconds: 20));
      return raw.isEmpty ? {} : jsonDecode(raw) as Map<String, dynamic>;
    } finally {
      client.close(force: true);
    }
  }

  Future<bool> authenticate(String email, String password,
      {required bool create}) async {
    final data = await _request(
        create ? '/auth/v1/signup' : '/auth/v1/token?grant_type=password',
        {'email': email.trim(), 'password': password});
    if (data['access_token'] == null && create) return false;
    await _save(data);
    return true;
  }

  Future<void> _save(Map<String, dynamic> data) async {
    if (data['access_token'] is! String ||
        data['refresh_token'] is! String ||
        data['user'] is! Map) {
      throw StateError('Sessão inválida.');
    }
    await storage.write(key: _sessionKey, value: jsonEncode(data));
    _session = data;
  }

  Future<void> signOut() async {
    await storage.delete(key: _sessionKey);
    _session = null;
  }

  Future<void> deleteAccount(String password) async {
    final current = email;
    if (current == null) throw StateError('Conta indisponível.');
    final fresh = await _request('/auth/v1/token?grant_type=password',
        {'email': current, 'password': password});
    final token = fresh['access_token'];
    if (token is! String) throw StateError('Sessão inválida.');
    final result = await _request('/functions/v1/delete-miau-account',
        {'confirm': 'EXCLUIR CONTA MIAU', 'password': password},
        token: token);
    if (result['deleted'] != true) throw StateError('Exclusão não confirmada.');
    await signOut();
  }
}
