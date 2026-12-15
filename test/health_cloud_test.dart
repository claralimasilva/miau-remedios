import 'package:flutter_test/flutter_test.dart';
import 'package:remedios_da_clara/health_envelope.dart';
import 'package:remedios_da_clara/health_merge.dart';

void main() {
  test('envelope roundtrip, nonce uniqueness and account binding', () async {
    final key = await HealthEnvelope.newKey();
    final data = <String, dynamic>{
      'medications': ['synthetic']
    };
    final first = await HealthEnvelope.seal(data, key, 'account-a');
    final second = await HealthEnvelope.seal(data, key, 'account-a');
    expect(first['nonce'], isNot(second['nonce']));
    expect(first.toString(), isNot(contains('synthetic')));
    expect(await HealthEnvelope.open(first, key, 'account-a'), data);
    await expectLater(
        HealthEnvelope.open(first, key, 'account-b'), throwsA(anything));
    final wrong = await HealthEnvelope.newKey();
    await expectLater(
        HealthEnvelope.open(first, wrong, 'account-a'), throwsA(anything));
    final modified = Map<String, dynamic>.from(first)
      ..['tag'] = 'AAAAAAAAAAAAAAAAAAAAAA==';
    await expectLater(
        HealthEnvelope.open(modified, key, 'account-a'), throwsA(anything));
  });

  test('an explicit deletion survives an unchanged peer', () {
    final result = mergeHealthRecords(
      base: {
        'm': {'name': 'synthetic'}
      },
      local: {'m': null},
      remote: {
        'm': {'name': 'synthetic'}
      },
    );
    expect(result.canApply, isTrue);
    expect(result.records.containsKey('m'), isTrue);
    expect(result.records['m'], isNull);
  });

  test('taken dose is never changed by automatic merge', () {
    final result = mergeHealthRecords(
      base: {
        'd': {'status': 'taken'}
      },
      local: {
        'd': {'status': 'taken'}
      },
      remote: {
        'd': {'status': 'skipped'}
      },
      doseHistory: true,
    );
    expect(result.canApply, isFalse);
    expect(result.conflicts, contains('d'));
  });

  test('missing record is not interpreted as a deletion', () {
    final result = mergeHealthRecords(
      base: {
        'm': {'name': 'synthetic'}
      },
      local: {},
      remote: {
        'm': {'name': 'synthetic'}
      },
    );
    expect(result.canApply, isFalse);
  });
}
