import 'package:flutter_test/flutter_test.dart';
import 'package:remedios_da_clara/main.dart';

void main() {
  DoseRecord record(int id, String day, String time,
          {int? utc, String status = 'taken'}) =>
      DoseRecord(
        medicationId: id,
        medicationName: 'Teste',
        amount: '1',
        scheduledTime: time,
        dateKey: day,
        occurrenceUtc: utc,
        takenAt: status == 'taken' ? DateTime.utc(2026, 1, 1) : null,
        status: status,
      );

  test('history index matches linear reference with a large unsorted history',
      () {
    final records = [
      for (var i = 0; i < 5000; i++)
        record(i % 17, '2026-01-${(i % 28 + 1).toString().padLeft(2, '0')}',
            '08:00',
            status: i.isEven ? 'taken' : 'skipped'),
    ];
    final first = record(99, '2026-11-01', '01:30', utc: 1793511000000);
    final second = record(99, '2026-11-01', '01:30',
        utc: 1793514600000, status: 'skipped');
    final legacy = record(99, '2026-11-01', '01:30');
    records.addAll([first, second, legacy]);
    final index = DoseHistoryIndex(records);
    for (final r in records.take(500).followedBy([first, second, legacy])) {
      final matching = records.where((x) => x.identity == r.identity);
      expect(
          index.recordFor(r.medicationId, r.dateKey, r.scheduledTime,
              occurrenceUtc: r.occurrenceUtc),
          same(matching.first));
      expect(
          index.isTaken(r.medicationId, r.dateKey, r.scheduledTime,
              occurrenceUtc: r.occurrenceUtc),
          matching.any((x) => x.status == 'taken'));
      expect(
          index.recordsOn(r.medicationId, r.dateKey),
          records.where((x) =>
              x.medicationId == r.medicationId && x.dateKey == r.dateKey));
      final dates = records
          .where((x) => x.medicationId == r.medicationId)
          .map((x) => x.dateKey)
          .toList()
        ..sort();
      expect(index.firstDateFor(r.medicationId), dates.first);
    }
    expect(
        index.recordFor(99, '2026-11-02', '02:30',
            occurrenceUtc: first.occurrenceUtc),
        same(first));
    expect(index.firstDateFor(-1), isNull);
    expect(index.recordsOn(-1, '2026-01-01'), isEmpty);
    records.clear();
    expect(index.recordFor(99, legacy.dateKey, legacy.scheduledTime),
        same(legacy));
    expect(
        DoseHistoryIndex(records)
            .recordFor(99, legacy.dateKey, legacy.scheduledTime),
        isNull);
  });
}
