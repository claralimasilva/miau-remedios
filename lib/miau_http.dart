import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Minimal HTTP abstraction for the Conta Miau. Tests inject a fake; the app
/// uses [sendMiauHttp]. Never log requests or responses: they carry tokens,
/// e-mail addresses and encrypted health payloads.
class MiauHttpRequest {
  const MiauHttpRequest({
    required this.method,
    required this.uri,
    this.headers = const {},
    this.body,
  });

  final String method;
  final Uri uri;
  final Map<String, String> headers;
  final String? body;
}

class MiauHttpResponse {
  const MiauHttpResponse(this.statusCode, this.body);
  final int statusCode;
  final String body;

  bool get ok => statusCode >= 200 && statusCode < 300;

  /// Parses a JSON object body; returns an empty map for empty or non-object
  /// bodies (proxies may answer with HTML).
  Map<String, dynamic> jsonObject() {
    if (body.isEmpty) return {};
    try {
      final decoded = jsonDecode(body);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : {};
    } on FormatException {
      return {};
    }
  }
}

typedef MiauHttp = Future<MiauHttpResponse> Function(MiauHttpRequest request);

/// Responses above this size are rejected (backups are capped at 10 MiB).
const miauHttpMaxResponseBytes = 12 * 1024 * 1024;

Future<MiauHttpResponse> sendMiauHttp(MiauHttpRequest request) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final outgoing = await client
        .openUrl(request.method, request.uri)
        .timeout(const Duration(seconds: 20));
    outgoing.followRedirects = false;
    request.headers.forEach(outgoing.headers.set);
    if (request.body != null) {
      if (outgoing.headers.contentType == null) {
        outgoing.headers.contentType = ContentType.json;
      }
      outgoing.add(utf8.encode(request.body!));
    }
    final response =
        await outgoing.close().timeout(const Duration(seconds: 30));
    final bytes = <int>[];
    await for (final chunk in response.timeout(const Duration(seconds: 30))) {
      bytes.addAll(chunk);
      if (bytes.length > miauHttpMaxResponseBytes) {
        throw const HttpException('Resposta excede o limite.');
      }
    }
    return MiauHttpResponse(
        response.statusCode, utf8.decode(bytes, allowMalformed: true));
  } finally {
    client.close(force: true);
  }
}
