import 'package:flutter_test/flutter_test.dart';
import 'package:remedios_da_clara/health_sync_plan.dart';

Map<String, dynamic> snapshot(
        Map<String, dynamic> medications, Map<String, dynamic> history) =>
    {
      'schemaVersion': 2,
      'medications': medications,
      'history': history,
      'preferences': <String, dynamic>{},
    };

void main() {
  test('independent new records are preserved', () {
    final plan = HealthSyncPlan.compare(
      base: snapshot({}, {}),
      local: snapshot({
        'a': {'name': 'synthetic a'}
      }, {}),
      remote: snapshot({
        'b': {'name': 'synthetic b'}
      }, {}),
    );
    expect(plan.canCommit, isTrue);
    expect(plan.payload['schemaVersion'], 3);
    expect((plan.payload['medications'] as Map).keys, containsAll(['a', 'b']));
  });

  test('a taken dose conflict blocks the entire staged commit', () {
    final plan = HealthSyncPlan.compare(
      base: snapshot({}, {
        'dose': {'status': 'taken'}
      }),
      local: snapshot({}, {
        'dose': {'status': 'taken'}
      }),
      remote: snapshot({}, {
        'dose': {'status': 'skipped'}
      }),
    );
    expect(plan.canCommit, isFalse);
    expect(plan.conflicts, contains('history/dose'));
  });
}
