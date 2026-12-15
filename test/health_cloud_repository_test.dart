import 'package:flutter_test/flutter_test.dart';
import 'package:remedios_da_clara/health_cloud_repository.dart';
import 'package:remedios_da_clara/health_envelope.dart';

void main() {
  test('writes encrypted data, reads it and scopes deletion by revision',
      () async {
    Map<String, dynamic>? row;
    final repository = HealthCloudRepository(
      accountId: 'account-a',
      key: await HealthEnvelope.newKey(),
      request: (method, filters, body) async {
        if (method == 'POST') {
          expect(body!['user_id'], 'account-a');
          expect(body['app_id'], 'miau-remedios');
          expect(body['payload'].toString(), isNot(contains('private-name')));
          row = Map<String, dynamic>.from(body);
        } else {
          expect(filters['user_id'], 'eq.account-a');
          expect(filters['app_id'], 'eq.miau-remedios');
          if (method == 'PATCH' || method == 'DELETE') {
            if (filters['revision'] != 'eq.${row?['revision']}') return [];
            if (method == 'DELETE') {
              final deleted = row!;
              row = null;
              return [deleted];
            }
            row!.addAll(body!);
          }
        }
        return row == null ? [] : [row!];
      },
    );
    final snapshot = <String, dynamic>{
      'schemaVersion': 3,
      'medications': {
        '1': {'name': 'private-name'}
      },
      'history': {},
      'preferences': {},
    };
    expect(await repository.read(), isNull);
    expect(await repository.write(snapshot, expectedRevision: null), 1);
    expect((await repository.read())!.payload, snapshot);
    await expectLater(
        repository
            .write({...snapshot, 'schemaVersion': 2}, expectedRevision: 1),
        throwsFormatException);
    expect((await repository.read())!.revision, 1);
    expect(await repository.write(snapshot, expectedRevision: 1), 2);
    await expectLater(repository.delete(expectedRevision: 1),
        throwsA(isA<HealthCloudConflict>()));
    expect((await repository.read())!.revision, 2);
    await repository.delete(expectedRevision: 2);
    expect(await repository.read(), isNull);
  });

  test('legacy encrypted v2 snapshot is still readable', () async {
    final key = await HealthEnvelope.newKey();
    final snapshot = {
      'schemaVersion': 2,
      'medications': <String, dynamic>{},
      'history': <String, dynamic>{},
      'preferences': <String, dynamic>{},
    };
    final envelope = await HealthEnvelope.seal(
        {'revision': 1, 'snapshot': snapshot}, key, 'account-a');
    final repository = HealthCloudRepository(
      accountId: 'account-a',
      key: key,
      request: (_, __, ___) async => [
        {
          'user_id': 'account-a',
          'app_id': 'miau-remedios',
          'revision': 1,
          'payload': envelope,
        }
      ],
    );
    expect((await repository.read())!.payload, snapshot);
  });

  test('rejects a manipulated revision before returning any snapshot',
      () async {
    final key = await HealthEnvelope.newKey();
    final envelope = await HealthEnvelope.seal(
      {
        'revision': 1,
        'snapshot': {'schemaVersion': 2}
      },
      key,
      'account-a',
    );
    final repository = HealthCloudRepository(
      accountId: 'account-a',
      key: key,
      request: (_, __, ___) async => [
        {
          'user_id': 'account-a',
          'app_id': 'miau-remedios',
          'revision': 2,
          'payload': envelope,
        }
      ],
    );
    await expectLater(repository.read(), throwsFormatException);
  });
}
