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
    expect(snapshot['schemaVersion'], 3);
    expect((snapshot['history'] as Map).length, 1);
    expect(snapshot['preferences'], {
      'ownedSkins': ['default']
    });
  });

  test('v3 preserves anchored intervals and rejects unknown snapshots', () {
    final backup = {
      ...source(),
      'schemaVersion': 3,
      'medications': [
        {
          'id': 1,
          'schedules': [
            {
              'intervalMinutes': 480,
              'intervalAnchor': '2026-12-15T11:00:00.000Z',
              'times': ['08:00'],
            }
          ],
        }
      ],
    };
    final staged = HealthSnapshot.stageLegacy(backup);
    expect(staged['schemaVersion'], 3);
    expect(HealthSnapshot.restoreCandidate(staged)['medications'],
        backup['medications']);
    expect(
        () => HealthSnapshot.restoreCandidate({
              ...staged,
              'schemaVersion': 4,
            }),
        throwsFormatException);
  });

  test('UTC identity survives zone changes and preserves repeated hours', () {
    final backup = source();
    final original = (backup['history'] as List).single as Map;
    final first = <String, dynamic>{
      ...Map<String, dynamic>.from(original),
      'occurrenceUtc': 1793511000000,
    };
    final second = {...first, 'occurrenceUtc': 1793514600000};
    final history = <Map<String, dynamic>>[first, second];
    backup['history'] = history;
    final staged = HealthSnapshot.stageLegacy(backup);
    expect(staged['history'], hasLength(2));
    expect(
        HealthSnapshot.occurrenceId(first),
        HealthSnapshot.occurrenceId(
            {...first, 'dateKey': '2026-12-13', 'scheduledTime': '23:00'}));
    expect(HealthSnapshot.restoreCandidate(staged)['history'], history);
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
    expect(staged['schemaVersion'], 3);
    final restored = HealthSnapshot.restoreCandidate(staged);
    expect(restored['schemaVersion'], 3);
    expect(restored['medications'], backup['medications']);
    expect(restored['history'], backup['history']);
    // v1 still stages; unknown versions are refused.
    expect(HealthSnapshot.stageLegacy(source())['schemaVersion'], 3);
    expect(() => HealthSnapshot.stageLegacy({...source(), 'schemaVersion': 4}),
        throwsFormatException);
  });
}
