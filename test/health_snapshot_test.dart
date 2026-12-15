import 'package:flutter_test/flutter_test.dart';
import 'package:remedios_da_clara/health_snapshot.dart';

void main() {
  Map<String, dynamic> source() => {
        'format': 'miau-remedios-backup',
        'schemaVersion': 1,
        'medications': [
          {'id': 1, 'name': 'synthetic'}
        ],
        'history': [
          {
            'medicationId': 1,
            'dateKey': '2026-12-14',
            'scheduledTime': '08:00',
            'status': 'taken'
          }
        ],
        'ownedSkins': ['default'],
      };

  test('staging never mutates legacy data', () {
    final legacy = source();
    final snapshot = HealthSnapshot.stageLegacy(legacy);
    expect(legacy['schemaVersion'], 1);
    expect(snapshot['schemaVersion'], 2);
    expect((snapshot['history'] as Map).length, 1);
    expect(snapshot['preferences'], {
      'ownedSkins': ['default']
    });
  });

  test('conflicting duplicate requires local review', () {
    final legacy = source();
    (legacy['history'] as List).add({
      'medicationId': 1,
      'dateKey': '2026-12-14',
      'scheduledTime': '08:00',
      'status': 'skipped'
    });
    expect(() => HealthSnapshot.stageLegacy(legacy), throwsFormatException);
    expect((legacy['history'] as List).length, 2);
  });

  test('local v2 backups keep medication schedules through a round trip', () {
    final schedules = [
      {
        'type': 'weekly',
        'effectiveFrom': '2026-12-01',
        'weekdays': [1, 3, 5],
        'times': ['08:00'],
      },
      {'type': 'asNeeded', 'effectiveFrom': '2026-12-10'},
    ];
    final backup = {
      ...source(),
      'schemaVersion': 2,
      'medications': [
        {'id': 1, 'name': 'synthetic', 'schedules': schedules}
      ],
    };
    final staged = HealthSnapshot.stageLegacy(backup);
    expect(staged['schemaVersion'], 2);
    final restored = HealthSnapshot.restoreCandidate(staged);
    expect(restored['schemaVersion'], 2);
    expect(restored['medications'], backup['medications']);
    expect(restored['history'], backup['history']);
    // v1 still stages; unknown versions are refused.
    expect(HealthSnapshot.stageLegacy(source())['schemaVersion'], 2);
    expect(() => HealthSnapshot.stageLegacy({...source(), 'schemaVersion': 3}),
        throwsFormatException);
  });
}
