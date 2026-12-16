import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

const updateSources = [
  'https://claralimasilva.github.io/miau-remedios/version.json',
  'https://github.com/claralimasilva/miau-remedios/releases/latest/download/version.json',
];
const _releaseRoot =
    'https://github.com/claralimasilva/miau-remedios/releases/download/';

class UpdateFailure implements Exception {
  const UpdateFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

int compareUpdateVersions(String left, String right) {
  List<int> parts(String value) => value
      .replaceFirst(RegExp(r'^[vV]'), '')
      .split('+')
      .first
      .split('.')
      .map(int.parse)
      .toList();
  final a = parts(left);
  final b = parts(right);
  for (var i = 0; i < 3; i++) {
    final x = i < a.length ? a[i] : 0;
    final y = i < b.length ? b[i] : 0;
    if (x != y) return x.compareTo(y);
  }
  return 0;
}

String deduplicateUpdateNotes(String notes) {
  final seen = <String>{};
  final bullet = RegExp(r'^[-*+]\s+(.+)
  const AndroidVersionManifest(
      this.version, this.apkUrl, this.checksum, this.notes);
  final String version;
  final String apkUrl;
  final String checksum;
  final String notes;

  factory AndroidVersionManifest.parse(String payload) {
    final json = jsonDecode(payload) as Map<String, dynamic>;
    final tag = json['tag'];
    if (json['schema'] != 1 ||
        json['app'] != 'miau-remedios' ||
        tag is! String ||
        !RegExp(r'^v[0-9]+\.[0-9]+\.[0-9]+$').hasMatch(tag)) {
      throw const FormatException('Manifesto inválido');
    }
    final version = tag.substring(1);
    final url = '$_releaseRoot$tag/miau-remedios-$version.apk';
    final hash = json['sha256'];
    final notes = json['notes'];
    if (json['apkUrl'] != url ||
        json['checksumUrl'] != '$url.sha256' ||
        hash is! String ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(hash) ||
        notes is! String ||
        notes.length > 16000) {
      throw const FormatException('Manifesto inválido');
    }
    return AndroidVersionManifest(
        version, url, hash, deduplicateUpdateNotes(notes));
  }
}

class ManifestResponse {
  const ManifestResponse(this.status, this.body, {this.retryAfter, this.reset});
  final int status;
  final String body;
  final String? retryAfter;
  final String? reset;
}

typedef ManifestFetch = Future<ManifestResponse> Function(String url);

int updateRetryAt(int now, String? retryAfter, String? reset) {
  var until = now + 60000;
  final seconds = int.tryParse(retryAfter ?? '');
  if (seconds != null && seconds >= 0) {
    final candidate = now + seconds * 1000;
    if (candidate > until) until = candidate;
  } else if (retryAfter != null) {
    try {
      final candidate = HttpDate.parse(retryAfter).millisecondsSinceEpoch;
      if (candidate > until) until = candidate;
    } on FormatException {
      // Use the minimum delay if the header is malformed.
    }
  }
  final epoch = int.tryParse(reset ?? '');
  if (epoch != null && epoch * 1000 > until) until = epoch * 1000;
  return until;
}

class UpdateManifestSource {
  UpdateManifestSource(this.prefs, this.fetch, {DateTime Function()? clock})
      : clock = clock ?? DateTime.now;
  final SharedPreferences prefs;
  final ManifestFetch fetch;
  final DateTime Function() clock;
  static const _payloadKey = 'android_update_manifest_v1';
  static const _timeKey = 'android_update_checked_v1';

  Future<AndroidVersionManifest> latest() async {
    final now = clock().millisecondsSinceEpoch;
    final cachedAt = prefs.getInt(_timeKey) ?? -1;
    final cached = prefs.getString(_payloadKey);
    if (cached != null && now >= cachedAt && now - cachedAt < 300000) {
      try {
        return AndroidVersionManifest.parse(cached);
      } on FormatException {
        // A corrupted cache is never trusted.
      } on TypeError {
        // Fetch a valid replacement.
      }
    }
    AndroidVersionManifest? best;
    String? bestPayload;
    var limited = false;
    for (var i = 0; i < updateSources.length; i++) {
      final key = 'android_update_retry_v1_$i';
      if ((prefs.getInt(key) ?? 0) > now) {
        limited = true;
        continue;
      }
      try {
        final response = await fetch(updateSources[i]);
        if (response.status == 403 || response.status == 429) {
          limited = true;
          await prefs.setInt(
              key,
              updateRetryAt(clock().millisecondsSinceEpoch, response.retryAfter,
                  response.reset));
          continue;
        }
        if (response.status != 200) continue;
        final manifest = AndroidVersionManifest.parse(response.body);
        if (best == null ||
            compareUpdateVersions(manifest.version, best.version) > 0) {
          best = manifest;
          bestPayload = response.body;
        }
        await prefs.remove(key);
      } catch (_) {
        // A failure at one endpoint does not prevent using the other one.
      }
    }
    if (best == null || bestPayload == null) {
      throw UpdateFailure(limited
          ? 'O serviço de atualizações limitou as consultas. Tente novamente mais tarde.'
          : 'Não foi possível consultar as atualizações. Verifique a conexão e tente novamente.');
    }
    await prefs.setString(_payloadKey, bestPayload);
    await prefs.setInt(_timeKey, clock().millisecondsSinceEpoch);
    return best;
  }
}

Future<ManifestResponse> fetchUpdateManifest(String url) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final request = await client
        .getUrl(Uri.parse(url))
        .timeout(const Duration(seconds: 10));
    request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
    request.headers.set(HttpHeaders.userAgentHeader, 'Miau-Remedios-Android');
    final response = await request.close().timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) {
      return ManifestResponse(response.statusCode, '',
          retryAfter: response.headers.value('retry-after'),
          reset: response.headers.value('x-ratelimit-reset'));
    }
    final bytes = <int>[];
    await for (final chunk in response.timeout(const Duration(seconds: 10))) {
      if (bytes.length + chunk.length > 200000) {
        throw const FormatException('Manifesto muito grande');
      }
      bytes.addAll(chunk);
    }
    return ManifestResponse(response.statusCode, utf8.decode(bytes));
  } finally {
    client.close(force: true);
  }
}

Future<bool> verifyUpdateChecksum(
    Stream<List<int>> bytes, String expected) async {
  if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(expected)) return false;
  return (await sha256.bind(bytes).first).toString() == expected;
}

class AppUpdateService {
  static const _channel = MethodChannel('miau_remedios/update');
  static Future<Map<String, String>?>? _checking;
  static bool _downloading = false;

  static Future<Map<String, String>?> check() {
    return _checking ??= _check().whenComplete(() => _checking = null);
  }

  static Future<Map<String, String>?> _check() async {
    if (!Platform.isAndroid) return null;
    final packageInfo = await PackageInfo.fromPlatform();
    final prefs = await SharedPreferences.getInstance();
    final release =
        await UpdateManifestSource(prefs, fetchUpdateManifest).latest();
    if (compareUpdateVersions(release.version, packageInfo.version) <= 0) {
      return null;
    }
    return {
      'version': release.version,
      'currentVersion': packageInfo.version,
      'notes': release.notes,
      'downloadUrl': release.apkUrl,
      'sha256': release.checksum,
    };
  }

  static Future<void> downloadAndInstall(
    Map<String, String> release, {
    required void Function(double?) onProgress,
  }) async {
    if (_downloading) {
      throw const UpdateFailure('Já existe um download em andamento.');
    }
    _downloading = true;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    File? temporary;
    File? apk;
    var installed = false;
    try {
      final version = release['version']!;
      final url = '$_releaseRoot' 'v$version/miau-remedios-$version.apk';
      if (!RegExp(r'^[0-9]+\.[0-9]+\.[0-9]+$').hasMatch(version) ||
          release['downloadUrl'] != url) {
        throw const UpdateFailure('Endereço de atualização inválido.');
      }
      final path = await _channel.invokeMethod<String>('prepare');
      if (path == null) {
        throw const UpdateFailure('Não foi possível preparar a instalação.');
      }
      apk = File(path);
      temporary = File('$path.part');
      if (await temporary.exists()) await temporary.delete();
      if (await apk.exists()) await apk.delete();
      final request = await client
          .getUrl(Uri.parse(url))
          .timeout(const Duration(seconds: 15));
      final response =
          await request.close().timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        throw const UpdateFailure(
            'Não foi possível baixar a atualização. Tente novamente.');
      }
      final sink = temporary.openWrite();
      var received = 0;
      try {
        await for (final chunk
            in response.timeout(const Duration(seconds: 30))) {
          sink.add(chunk);
          received += chunk.length;
          if (received > 500 * 1024 * 1024) {
            throw const UpdateFailure(
                'O arquivo de atualização excede o limite permitido.');
          }
          if (response.contentLength > 0) {
            onProgress(
                (received / response.contentLength).clamp(0.0, 1.0).toDouble());
          }
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
      if (received == 0 ||
          (response.contentLength > 0 && received != response.contentLength) ||
          !await verifyUpdateChecksum(
              temporary.openRead(), release['sha256'] ?? '')) {
        throw const UpdateFailure(
            'A integridade do APK não pôde ser confirmada. Baixe novamente.');
      }
      await temporary.rename(path);
      onProgress(1);
      await _channel.invokeMethod<void>('install');
      installed = true;
    } on PlatformException catch (error) {
      throw UpdateFailure(
          error.message ?? 'Não foi possível abrir o instalador Android.');
    } finally {
      client.close(force: true);
      try {
        if (temporary != null && await temporary.exists()) {
          await temporary.delete();
        }
        if (!installed && apk != null && await apk.exists()) await apk.delete();
      } finally {
        _downloading = false;
      }
    }
  }
}
);
  return notes.split('\n').where((line) {
    final match = bullet.firstMatch(line);
    if (match == null) return true;
    final key = match.group(1)!.trim().replaceAll(RegExp(r'\s+'), ' ');
    return seen.add(key.toLowerCase());
  }).join('\n');
}

class AndroidVersionManifest {
  const AndroidVersionManifest(
      this.version, this.apkUrl, this.checksum, this.notes);
  final String version;
  final String apkUrl;
  final String checksum;
  final String notes;

  factory AndroidVersionManifest.parse(String payload) {
    final json = jsonDecode(payload) as Map<String, dynamic>;
    final tag = json['tag'];
    if (json['schema'] != 1 ||
        json['app'] != 'miau-remedios' ||
        tag is! String ||
        !RegExp(r'^v[0-9]+\.[0-9]+\.[0-9]+$').hasMatch(tag)) {
      throw const FormatException('Manifesto inválido');
    }
    final version = tag.substring(1);
    final url = '$_releaseRoot$tag/miau-remedios-$version.apk';
    final hash = json['sha256'];
    final notes = json['notes'];
    if (json['apkUrl'] != url ||
        json['checksumUrl'] != '$url.sha256' ||
        hash is! String ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(hash) ||
        notes is! String ||
        notes.length > 16000) {
      throw const FormatException('Manifesto inválido');
    }
    return AndroidVersionManifest(version, url, hash, notes);
  }
}

class ManifestResponse {
  const ManifestResponse(this.status, this.body, {this.retryAfter, this.reset});
  final int status;
  final String body;
  final String? retryAfter;
  final String? reset;
}

typedef ManifestFetch = Future<ManifestResponse> Function(String url);

int updateRetryAt(int now, String? retryAfter, String? reset) {
  var until = now + 60000;
  final seconds = int.tryParse(retryAfter ?? '');
  if (seconds != null && seconds >= 0) {
    final candidate = now + seconds * 1000;
    if (candidate > until) until = candidate;
  } else if (retryAfter != null) {
    try {
      final candidate = HttpDate.parse(retryAfter).millisecondsSinceEpoch;
      if (candidate > until) until = candidate;
    } on FormatException {
      // Use the minimum delay if the header is malformed.
    }
  }
  final epoch = int.tryParse(reset ?? '');
  if (epoch != null && epoch * 1000 > until) until = epoch * 1000;
  return until;
}

class UpdateManifestSource {
  UpdateManifestSource(this.prefs, this.fetch, {DateTime Function()? clock})
      : clock = clock ?? DateTime.now;
  final SharedPreferences prefs;
  final ManifestFetch fetch;
  final DateTime Function() clock;
  static const _payloadKey = 'android_update_manifest_v1';
  static const _timeKey = 'android_update_checked_v1';

  Future<AndroidVersionManifest> latest() async {
    final now = clock().millisecondsSinceEpoch;
    final cachedAt = prefs.getInt(_timeKey) ?? -1;
    final cached = prefs.getString(_payloadKey);
    if (cached != null && now >= cachedAt && now - cachedAt < 300000) {
      try {
        return AndroidVersionManifest.parse(cached);
      } on FormatException {
        // A corrupted cache is never trusted.
      } on TypeError {
        // Fetch a valid replacement.
      }
    }
    AndroidVersionManifest? best;
    String? bestPayload;
    var limited = false;
    for (var i = 0; i < updateSources.length; i++) {
      final key = 'android_update_retry_v1_$i';
      if ((prefs.getInt(key) ?? 0) > now) {
        limited = true;
        continue;
      }
      try {
        final response = await fetch(updateSources[i]);
        if (response.status == 403 || response.status == 429) {
          limited = true;
          await prefs.setInt(
              key,
              updateRetryAt(clock().millisecondsSinceEpoch, response.retryAfter,
                  response.reset));
          continue;
        }
        if (response.status != 200) continue;
        final manifest = AndroidVersionManifest.parse(response.body);
        if (best == null ||
            compareUpdateVersions(manifest.version, best.version) > 0) {
          best = manifest;
          bestPayload = response.body;
        }
        await prefs.remove(key);
      } catch (_) {
        // A failure at one endpoint does not prevent using the other one.
      }
    }
    if (best == null || bestPayload == null) {
      throw UpdateFailure(limited
          ? 'O serviço de atualizações limitou as consultas. Tente novamente mais tarde.'
          : 'Não foi possível consultar as atualizações. Verifique a conexão e tente novamente.');
    }
    await prefs.setString(_payloadKey, bestPayload);
    await prefs.setInt(_timeKey, clock().millisecondsSinceEpoch);
    return best;
  }
}

Future<ManifestResponse> fetchUpdateManifest(String url) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final request = await client
        .getUrl(Uri.parse(url))
        .timeout(const Duration(seconds: 10));
    request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
    request.headers.set(HttpHeaders.userAgentHeader, 'Miau-Remedios-Android');
    final response = await request.close().timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) {
      return ManifestResponse(response.statusCode, '',
          retryAfter: response.headers.value('retry-after'),
          reset: response.headers.value('x-ratelimit-reset'));
    }
    final bytes = <int>[];
    await for (final chunk in response.timeout(const Duration(seconds: 10))) {
      if (bytes.length + chunk.length > 200000) {
        throw const FormatException('Manifesto muito grande');
      }
      bytes.addAll(chunk);
    }
    return ManifestResponse(response.statusCode, utf8.decode(bytes));
  } finally {
    client.close(force: true);
  }
}

Future<bool> verifyUpdateChecksum(
    Stream<List<int>> bytes, String expected) async {
  if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(expected)) return false;
  return (await sha256.bind(bytes).first).toString() == expected;
}

class AppUpdateService {
  static const _channel = MethodChannel('miau_remedios/update');
  static Future<Map<String, String>?>? _checking;
  static bool _downloading = false;

  static Future<Map<String, String>?> check() {
    return _checking ??= _check().whenComplete(() => _checking = null);
  }

  static Future<Map<String, String>?> _check() async {
    if (!Platform.isAndroid) return null;
    final packageInfo = await PackageInfo.fromPlatform();
    final prefs = await SharedPreferences.getInstance();
    final release =
        await UpdateManifestSource(prefs, fetchUpdateManifest).latest();
    if (compareUpdateVersions(release.version, packageInfo.version) <= 0) {
      return null;
    }
    return {
      'version': release.version,
      'currentVersion': packageInfo.version,
      'notes': release.notes,
      'downloadUrl': release.apkUrl,
      'sha256': release.checksum,
    };
  }

  static Future<void> downloadAndInstall(
    Map<String, String> release, {
    required void Function(double?) onProgress,
  }) async {
    if (_downloading) {
      throw const UpdateFailure('Já existe um download em andamento.');
    }
    _downloading = true;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    File? temporary;
    File? apk;
    var installed = false;
    try {
      final version = release['version']!;
      final url = '$_releaseRoot' 'v$version/miau-remedios-$version.apk';
      if (!RegExp(r'^[0-9]+\.[0-9]+\.[0-9]+$').hasMatch(version) ||
          release['downloadUrl'] != url) {
        throw const UpdateFailure('Endereço de atualização inválido.');
      }
      final path = await _channel.invokeMethod<String>('prepare');
      if (path == null) {
        throw const UpdateFailure('Não foi possível preparar a instalação.');
      }
      apk = File(path);
      temporary = File('$path.part');
      if (await temporary.exists()) await temporary.delete();
      if (await apk.exists()) await apk.delete();
      final request = await client
          .getUrl(Uri.parse(url))
          .timeout(const Duration(seconds: 15));
      final response =
          await request.close().timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        throw const UpdateFailure(
            'Não foi possível baixar a atualização. Tente novamente.');
      }
      final sink = temporary.openWrite();
      var received = 0;
      try {
        await for (final chunk
            in response.timeout(const Duration(seconds: 30))) {
          sink.add(chunk);
          received += chunk.length;
          if (received > 500 * 1024 * 1024) {
            throw const UpdateFailure(
                'O arquivo de atualização excede o limite permitido.');
          }
          if (response.contentLength > 0) {
            onProgress(
                (received / response.contentLength).clamp(0.0, 1.0).toDouble());
          }
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
      if (received == 0 ||
          (response.contentLength > 0 && received != response.contentLength) ||
          !await verifyUpdateChecksum(
              temporary.openRead(), release['sha256'] ?? '')) {
        throw const UpdateFailure(
            'A integridade do APK não pôde ser confirmada. Baixe novamente.');
      }
      await temporary.rename(path);
      onProgress(1);
      await _channel.invokeMethod<void>('install');
      installed = true;
    } on PlatformException catch (error) {
      throw UpdateFailure(
          error.message ?? 'Não foi possível abrir o instalador Android.');
    } finally {
      client.close(force: true);
      try {
        if (temporary != null && await temporary.exists()) {
          await temporary.delete();
        }
        if (!installed && apk != null && await apk.exists()) await apk.delete();
      } finally {
        _downloading = false;
      }
    }
  }
}
