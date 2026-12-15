import 'package:flutter_test/flutter_test.dart';
import 'package:remedios_da_clara/health_cloud_repository.dart';
import 'package:remedios_da_clara/health_envelope.dart';
import 'package:remedios_da_clara/health_snapshot.dart';
import 'package:remedios_da_clara/health_sync_coordinator.dart';

Map<String, dynamic> v2(Map<String, dynamic> backup) =>
    {...backup, 'schemaVersion': 2};

Map<String, dynamic> legacy() => {
      'format': 'miau-remedios-backup',
      'schemaVersion': 1,
      'medications': [
        {'id': 1, 'name': 'Fictício'}
      ],
      'history': <Map<String, dynamic>>[],
    };

void main() {
  test('first upload requires explicit confirmation', () async {
    final repository = HealthCloudRepository(
      accountId: 'synthetic',
      key: await HealthEnvelope.newKey(),
      request: (method, filters, body) async => [],
    );
    final coordinator = HealthSyncCoordinator(repository);
    await expectLater(
      coordinator.prepare(localBackup: legacy(), base: null),
      throwsA(isA<HealthCloudConflict>()),
    );
    final prepared = await coordinator.prepare(
      localBackup: legacy(),
      base: null,
      allowFirstUpload: true,
    );
    expect(prepared.canCommit, isTrue);
    expect(prepared.restoreCandidate(), v2(legacy()));
    final changed = legacy();
    changed['medications'] = [];
    await expectLater(
      coordinator.commitCloud(prepared, currentLocalBackup: changed),
      throwsA(isA<HealthCloudConflict>()),
    );
    await expectLater(
      coordinator.prepare(
        localBackup: legacy(),
        base: HealthCloudBackup(1, HealthSnapshot.stageLegacy(legacy())),
        allowFirstUpload: true,
      ),
      throwsA(isA<HealthCloudConflict>()),
    );
  });

  test('restoration rejects identity mismatches and omits tombstones', () {
    final snapshot = HealthSnapshot.stageLegacy(legacy());
    snapshot['medications'] = Map<String, dynamic>.from(
      snapshot['medications'] as Map,
    )..['2'] = null;
    expect(HealthSnapshot.restoreCandidate(snapshot), v2(legacy()));
    (snapshot['medications'] as Map)['3'] = {'id': 4};
    expect(
        () => HealthSnapshot.restoreCandidate(snapshot), throwsFormatException);
  });

  test('weekly sync requires opt-in and a successful initial sync', () {
    final start = DateTime.utc(2026, 12, 1);
    final due = start.add(const Duration(days: 7));
    expect(HealthSyncCoordinator.isDue(start, due, enabled: false), isFalse);
    expect(HealthSyncCoordinator.isDue(null, due, enabled: true), isFalse);
    expect(
      HealthSyncCoordinator.isDue(
          start, due.subtract(const Duration(seconds: 1)),
          enabled: true),
      isFalse,
    );
    expect(HealthSyncCoordinator.isDue(start, due, enabled: true), isTrue);
  });
}
