import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:remedios_da_clara/app_update_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

String manifest(String version) {
  final url =
      'https://github.com/claralimasilva/miau-remedios/releases/download/v$version/miau-remedios-$version.apk';
  return jsonEncode({
    'schema': 1,
    'app': 'miau-remedios',
    'tag': 'v$version',
    'apkUrl': url,
    'checksumUrl': '$url.sha256',
    'sha256': List.filled(64, 'a').join(),
    'notes': 'Correções',
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('duplicate release bullets are removed without losing other notes', () {
    final data = jsonDecode(manifest('1.0.10')) as Map<String, dynamic>;
    data['notes'] =
        '### Novidades\n- Login central\n- login  central\n- Alarmes';
    expect(AndroidVersionManifest.parse(jsonEncode(data)).notes,
        '### Novidades\n- Login central\n- Alarmes');
  });

  test('versions compare numerically', () {
    expect(compareUpdateVersions('v1.0.10', '1.0.9'), greaterThan(0));
    expect(compareUpdateVersions('1.0.9', '1.0.10'), lessThan(0));
    expect(compareUpdateVersions('1.0.10', '1.0.10+100'), 0);
  });

  test('reject wrong application or checksum', () {
    expect(
        () => AndroidVersionManifest.parse(manifest('1.0.10')
            .replaceFirst('"app":"miau-remedios"', '"app":"miau-treino"')),
        throwsFormatException);
    expect(
        () => AndroidVersionManifest.parse(manifest('1.0.10')
            .replaceFirst(List.filled(64, 'a').join(), 'invalid')),
        throwsFormatException);
  });

  test('fallback and five minute persistent cache', () async {
    final prefs = await SharedPreferences.getInstance();
    var now = DateTime.utc(2026, 1, 1);
    var calls = 0;
    Future<ManifestResponse> fetch(String url) async {
      calls++;
      if (url == updateSources.first) throw StateError('offline');
      return ManifestResponse(200, manifest('1.0.10'));
    }

    UpdateManifestSource source() =>
        UpdateManifestSource(prefs, fetch, clock: () => now);
    expect((await source().latest()).version, '1.0.10');
    expect(calls, 2);
    now = now.add(const Duration(minutes: 4));
    expect((await source().latest()).version, '1.0.10');
    expect(calls, 2);
    now = now.add(const Duration(minutes: 1));
    await source().latest();
    expect(calls, 4);
  });

  test('fresh fallback wins over stale Pages', () async {
    final prefs = await SharedPreferences.getInstance();
    final source = UpdateManifestSource(
        prefs,
        (url) async => ManifestResponse(
            200, manifest(url == updateSources.first ? '1.0.9' : '1.0.10')));
    expect((await source.latest()).version, '1.0.10');
  });

  test('rate limit persists per source and honors server delay', () async {
    final prefs = await SharedPreferences.getInstance();
    var now = DateTime.utc(2026, 1, 1);
    var calls = 0;
    final source = UpdateManifestSource(prefs, (_) async {
      calls++;
      return const ManifestResponse(429, '', retryAfter: '600');
    }, clock: () => now);
    await expectLater(source.latest(), throwsA(isA<UpdateFailure>()));
    now = now.add(const Duration(minutes: 9));
    await expectLater(source.latest(), throwsA(isA<UpdateFailure>()));
    expect(calls, 2);
    now = now.add(const Duration(minutes: 1));
    await expectLater(source.latest(), throwsA(isA<UpdateFailure>()));
    expect(calls, 4);
    expect(updateRetryAt(100000, '10', '500'), 500000);
  });

  test('offline is an error, not a false up-to-date result', () async {
    final prefs = await SharedPreferences.getInstance();
    final source =
        UpdateManifestSource(prefs, (_) async => throw StateError('offline'));
    await expectLater(source.latest(), throwsA(isA<UpdateFailure>()));
  });

  test('stream checksum rejects altered APK', () async {
    const hash =
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';
    expect(await verifyUpdateChecksum(Stream.value(utf8.encode('abc')), hash),
        isTrue);
    expect(await verifyUpdateChecksum(Stream.value(utf8.encode('abd')), hash),
        isFalse);
  });
}
