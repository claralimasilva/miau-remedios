import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:remedios_da_clara/health_envelope.dart';
import 'package:remedios_da_clara/health_gateway_repository.dart';
import 'package:remedios_da_clara/health_vault.dart';

void main() {
  final credential = HealthGatewayCredential(
      '30000000-0000-4000-8000-00000000000a', List.filled(64, 'a').join());
  const snapshot = <String, dynamic>{
    'schemaVersion': 3,
    'medications': {
      '1': {'name': 'ficticio'}
    },
    'history': {},
    'preferences': {},
  };

  test('device credential stored separately per account', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final a = HealthVault('a');
    final b = HealthVault('b');
    await a.saveGatewayCredential(credential);
    expect(
        (await a.readGatewayCredential())!.deviceToken, credential.deviceToken);
    expect(await b.readGatewayCredential(), isNull);
    await a.forgetGatewayCredential();
    expect(await a.readGatewayCredential(), isNull);
    expect(() => HealthGatewayCredential('bad', 'bad'), throwsFormatException);
  });

  test('dedicated gateway round-trip, tombstone and explicit recreation',
      () async {
    var revision = 0;
    var deleted = true;
    String? deletedAt;
    Map<String, dynamic>? envelope;
    final actions = <String>[];
    final repository = HealthGatewayRepository(
      accountId: 'a',
      key: await HealthEnvelope.newKey(),
      credential: credential,
      request: (body) async {
        expect(body['deviceId'], credential.deviceId);
        expect(body['deviceToken'], credential.deviceToken);
        final action = body['action'] as String;
        actions.add(action);
        if (action == 'read') {
          return {
            'revision': revision,
            'deleted': deleted,
            'deleted_at': deletedAt,
            'payload': envelope,
          };
        }
        expect(body['expectedRevision'], revision);
        if (action == 'delete') {
          expect(body['confirmed'], true);
          envelope = null;
          deleted = true;
          deletedAt = '2026-12-15T12:00:00Z';
        } else {
          if (deleted && revision > 0) {
            expect(action, 'recreate');
            expect(body['confirmed'], true);
          }
          envelope = Map<String, dynamic>.from(body['envelope'] as Map);
          expect(envelope.toString(), isNot(contains('ficticio')));
          deleted = false;
          deletedAt = null;
        }
        return {'revision': ++revision};
      },
    );
    expect(await repository.read(), isNull);
    expect(await repository.write(snapshot, expectedRevision: null), 1);
    expect((await repository.read())!.payload, snapshot);
    expect(
        await repository.markDeleted(
            expectedRevision: 1, at: DateTime.utc(2026, 12, 15)),
        2);
    expect((await repository.read())!.deleted, true);
    expect(
        await repository.write(snapshot,
            expectedRevision: 2, allowRecreate: true),
        3);
    expect(actions, ['read', 'write', 'read', 'delete', 'read', 'recreate']);
  });

  test('rejects altered revision and plaintext or malformed tombstone',
      () async {
    final key = await HealthEnvelope.newKey();
    final envelope = await HealthEnvelope.seal(
        {'revision': 1, 'snapshot': snapshot}, key, 'a');
    final repository = HealthGatewayRepository(
      accountId: 'a',
      key: key,
      credential: credential,
      request: (_) async => {
        'revision': 2,
        'deleted': false,
        'payload': envelope,
      },
    );
    await expectLater(repository.read(), throwsFormatException);
    final deleted = HealthGatewayRepository(
      accountId: 'a',
      key: key,
      credential: credential,
      request: (_) async => {
        'revision': 2,
        'deleted': true,
        'payload': {'private': 'data'},
      },
    );
    await expectLater(deleted.read(), throwsFormatException);
    await expectLater(
        repository.write(snapshot, expectedRevision: null, allowRecreate: true),
        throwsFormatException);
  });
  test(
      'legacy tombstone is authenticated and explicitly converted without payload',
      () async {
    final key = await HealthEnvelope.newKey();
    final envelope = await HealthEnvelope.seal({
      'revision': 7,
      'deleted': true,
      'deletedAt': '2026-12-15T12:00:00Z',
    }, key, 'a');
    var imports = 0;
    final repository = HealthGatewayRepository(
      accountId: 'a',
      key: key,
      credential: credential,
      request: (body) async {
        if (body['action'] == 'legacy_preview') {
          return {
            'legacy': {
              'revision': 7,
              'fingerprint': List.filled(64, 'b').join(),
              'payload': envelope,
            }
          };
        }
        imports++;
        expect(body['action'], 'legacy_import');
        expect(body['deleted'], true);
        expect(body['envelope'], isNull);
        expect(body['expectedRevision'], 7);
        expect(body['confirmed'], true);
        return {'revision': 8};
      },
    );
    final preview = (await repository.previewLegacy())!;
    expect(preview.deleted, true);
    await expectLater(
        repository.importLegacy(preview, confirmed: false), throwsException);
    expect(imports, 0);
    expect(await repository.importLegacy(preview, confirmed: true), 8);
    expect(imports, 1);
  });
}
