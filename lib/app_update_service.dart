part of 'main.dart';

class AppUpdateService {
  static const _releaseApi =
      'https://api.github.com/repos/claralimasilva/miau-remedios/releases/latest';

  static Future<Map<String, String>?> check() async {
    final packageInfo = await PackageInfo.fromPlatform();
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final request = await client
          .getUrl(Uri.parse(_releaseApi))
          .timeout(const Duration(seconds: 10));
      request.headers
          .set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
      request.headers.set(HttpHeaders.userAgentHeader, 'Miau-Remedios-Android');
      final response =
          await request.close().timeout(const Duration(seconds: 10));
      if (response.statusCode != HttpStatus.ok) return null;
      final body = await utf8.decoder
          .bind(response)
          .join()
          .timeout(const Duration(seconds: 10));
      final release = jsonDecode(body) as Map<String, dynamic>;
      final tag = (release['tag_name'] as String? ?? '')
          .replaceFirst(RegExp(r'^[vV]'), '');
      if (tag.isEmpty || !_isNewer(tag, packageInfo.version)) return null;

      final assets = (release['assets'] as List<dynamic>? ?? const []);
      final apk = assets
          .cast<Map<String, dynamic>>()
          .where((asset) =>
              (asset['name'] as String? ?? '').toLowerCase().endsWith('.apk'))
          .firstOrNull;
      final downloadUrl = apk?['browser_download_url'] as String?;
      if (downloadUrl == null || downloadUrl.isEmpty) return null;

      final releaseBody = (release['body'] as String? ?? '').trim();
      final notes = await _releaseNotes(tag, releaseBody);
      return {
        'version': tag,
        'currentVersion': packageInfo.version,
        'notes': notes,
        'downloadUrl': downloadUrl,
      };
    } finally {
      client.close(force: true);
    }
  }

  static Future<String> _releaseNotes(
      String version, String fallbackBody) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      final request = await client
          .getUrl(Uri.parse(
            'https://raw.githubusercontent.com/claralimasilva/miau-remedios/main/CHANGELOG.md',
          ))
          .timeout(const Duration(seconds: 7));
      request.headers.set(HttpHeaders.userAgentHeader, 'Miau-Remedios-Android');
      final response =
          await request.close().timeout(const Duration(seconds: 7));
      if (response.statusCode == HttpStatus.ok) {
        final changelog = await utf8.decoder
            .bind(response)
            .join()
            .timeout(const Duration(seconds: 7));
        final headingPattern = '^## \\[' + RegExp.escape(version) + '\\]';
        final heading =
            RegExp(headingPattern, multiLine: true).firstMatch(changelog);
        if (heading != null) {
          final remaining = changelog.substring(heading.end);
          final nextHeading =
              RegExp(r'^## \[', multiLine: true).firstMatch(remaining);
          final section = remaining
              .substring(
                0,
                nextHeading?.start ?? remaining.length,
              )
              .trim();
          if (section.isNotEmpty) return section;
        }
      }
    } catch (_) {
      debugPrint('Não foi possível ler o CHANGELOG.md.');
    } finally {
      client.close(force: true);
    }
    return _legacyReleaseNotes(fallbackBody);
  }

  static Future<String> _legacyReleaseNotes(String body) async {
    final compare = RegExp(
      r'https://github\.com/claralimasilva/miau-remedios/compare/([^\s)]+)',
    ).firstMatch(body);
    if (compare != null) {
      final apiUrl = Uri.parse(
        'https://api.github.com/repos/claralimasilva/miau-remedios/compare/' +
            compare.group(1)!,
      );
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 6);
      try {
        final request =
            await client.getUrl(apiUrl).timeout(const Duration(seconds: 7));
        request.headers
            .set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
        request.headers
            .set(HttpHeaders.userAgentHeader, 'Miau-Remedios-Android');
        final response =
            await request.close().timeout(const Duration(seconds: 7));
        if (response.statusCode == HttpStatus.ok) {
          final data = jsonDecode(await utf8.decoder
              .bind(response)
              .join()
              .timeout(const Duration(seconds: 7))) as Map<String, dynamic>;
          final commits = (data['commits'] as List<dynamic>? ?? const []);
          final messages = commits
              .map((entry) {
                final commit = entry as Map<String, dynamic>;
                final details = commit['commit'] as Map<String, dynamic>? ?? {};
                return (details['message'] as String? ?? '')
                    .split('\n')
                    .first
                    .trim();
              })
              .where((message) => message.isNotEmpty)
              .toList();
          if (messages.isNotEmpty) {
            return messages.map((message) => '- $message').join('\n');
          }
        }
      } catch (_) {
        // Mantém a interface disponível se a API do GitHub falhar.
      } finally {
        client.close(force: true);
      }
    }
    return body;
  }

  static bool _isNewer(String latest, String installed) {
    List<int> numbers(String value) => value
        .replaceFirst(RegExp(r'^[vV]'), '')
        .split('+')
        .first
        .split('.')
        .map((part) => int.tryParse(part) ?? 0)
        .toList();
    final a = numbers(latest);
    final b = numbers(installed);
    for (var i = 0; i < (a.length > b.length ? a.length : b.length); i++) {
      final left = i < a.length ? a[i] : 0;
      final right = i < b.length ? b[i] : 0;
      if (left != right) return left > right;
    }
    return false;
  }
}
