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
}
