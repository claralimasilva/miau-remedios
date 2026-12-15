import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remedios_da_clara/health_cloud_repository.dart';
import 'package:remedios_da_clara/health_envelope.dart';
import 'package:remedios_da_clara/health_snapshot.dart';
import 'package:remedios_da_clara/health_sync_service.dart';
import 'package:remedios_da_clara/health_vault.dart';

Map<String, dynamic> legacy(String name) => {
      'format': 'miau-remedios-backup',
      'schemaVersion': 1,
      'medications': [
        {'id': 1, 'name': name}
      ],
      'history': <Map<String, dynamic>>[],
    };

class MemoryVault extends HealthVault {
  MemoryVault() : super('synthetic');
  Map<String, dynamic>? journal;
  HealthCloudBackup? saved;

  @override
  Future<Map<String, dynamic>?> readRestoreJournal() async => journal;

  @override
  Future<void> beginRestore(Map<String, dynamic> localBackup) async {
    journal = localBackup;
  }

  @override
  Future<void> saveCheckpoint(HealthCloudBackup backup, DateTime at) async {
    saved = backup;
  }
}

Future<HealthCloudRepository> repository() async {
  final key = await HealthEnvelope.newKey();
  final payload = await HealthEnvelope.seal({
    'revision': 1,
    'snapshot': HealthSnapshot.stageLegacy(legacy('remote')),
  }, key, 'synthetic');
  return HealthCloudRepository(
    accountId: 'synthetic',
    key: key,
    request: (method, filters, body) async {
      expect(method, 'GET');
      return [
        {
          'user_id': 'synthetic',
          'app_id': 'miau-remedios',
          'revision': 1,
          'payload': payload,
        }
      ];
    },
  );
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('comparison ignores export timestamps but detects medication edits', () {
    final a = legacy('original')..['exportedAt'] = 'old';
    final b = legacy('original')..['exportedAt'] = 'new';
    expect(HealthSyncService.sameLocal(a, b), isTrue);
    expect(HealthSyncService.sameLocal(a, legacy('edited')), isFalse);
  });

  test('restore leaves recovery journal until explicitly acknowledged',
      () async {
    final vault = MemoryVault();
    var local = legacy('local');
    final service = HealthSyncService(
      repository: await repository(),
      vault: vault,
      readLocal: () => local,
      restoreLocal: (candidate) async {
        expect(vault.journal, legacy('local'));
        local = candidate;
      },
    );
    final remote = (await service.previewRestore())!;
    await service.restore(remote);
    expect(local, {...legacy('remote'), 'schemaVersion': 3});
    expect(vault.journal, legacy('local'));
    expect(vault.saved?.revision, 1);
  });

  test('failed restoration retains original data and no checkpoint', () async {
    final vault = MemoryVault();
    final service = HealthSyncService(
      repository: await repository(),
      vault: vault,
      readLocal: () => legacy('local'),
      restoreLocal: (_) async => throw StateError('synthetic failure'),
    );
    final remote = (await service.previewRestore())!;
    await expectLater(service.restore(remote), throwsStateError);
    expect(vault.journal, legacy('local'));
    expect(vault.saved, isNull);
    await expectLater(service.restore(remote), throwsStateError);
  });
}
