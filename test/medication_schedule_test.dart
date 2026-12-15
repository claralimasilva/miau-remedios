import 'package:flutter_test/flutter_test.dart';
import 'package:remedios_da_clara/medication_schedule.dart';

void main() {
  test('version lookup matches linear reference over a long history', () {
    final versions = [
      for (var i = 0; i < 1500; i++)
        ScheduleVersion(
          effectiveFrom: DateTime.utc(2020, 1, 1 + i * 2),
          schedule: MedicationSchedule.daily(DateTime.utc(2020, 1, 1)),
          times: const ['08:00'],
        ),
    ];
    final history = ScheduleHistory(versions);
    for (var i = -1; i <= 3001; i++) {
      final day = DateTime.utc(2020, 1, 1 + i);
      final eligible = versions.where((v) =>
          !v.effectiveFrom.isAfter(civilDay(day)));
      final expected = eligible.isEmpty ? null : eligible.last;
      expect(history.versionOn(day), same(expected));
    }
  });

  final start = DateTime(2026, 12, 14);

  test('weekly interval uses the selected start date', () {
    final schedule = MedicationSchedule(
      frequency: MedicationFrequency.interval,
      start: start,
      intervalDays: 7,
    );
    expect(schedule.occursOn(DateTime(2026, 12, 13)), isFalse);
    expect(schedule.occursOn(start), isTrue);
    expect(schedule.occursOn(DateTime(2026, 12, 15)), isFalse);
    expect(schedule.occursOn(DateTime(2026, 12, 21)), isTrue);
  });

  test('cycles respect active and pause days', () {
    final schedule = MedicationSchedule(
      frequency: MedicationFrequency.cycle,
      start: start,
      activeDays: 21,
      pauseDays: 7,
    );
    expect(
        schedule.scheduledDays(start, start.add(const Duration(days: 27))), 21);
    expect(schedule.occursOn(start.add(const Duration(days: 21))), isFalse);
    expect(schedule.occursOn(start.add(const Duration(days: 28))), isTrue);
  });

  test('monthly schedule preserves original day across short months', () {
    final schedule = MedicationSchedule(
      frequency: MedicationFrequency.monthly,
      start: DateTime(2027, 1, 31),
    );
    expect(schedule.occursOn(DateTime(2027, 2, 28)), isTrue);
    expect(schedule.occursOn(DateTime(2027, 3, 28)), isFalse);
    expect(schedule.occursOn(DateTime(2027, 3, 31)), isTrue);
  });

  test('weekdays survive serialization', () {
    final schedule = MedicationSchedule(
      frequency: MedicationFrequency.weekdays,
      start: start,
      weekdays: [1, 3, 5],
    );
    final restored = MedicationSchedule.fromJson(schedule.toJson());
    expect(restored.occursOn(start), isTrue);
    expect(restored.occursOn(DateTime(2026, 12, 15)), isFalse);
    expect(restored.occursOn(DateTime(2026, 12, 16)), isTrue);
  });

  test('as-needed medication never generates expected doses', () {
    final schedule = MedicationSchedule(
      frequency: MedicationFrequency.asNeeded,
      start: start,
    );
    expect(schedule.scheduledDays(start, DateTime(2027, 1, 14)), 0);
  });

  test('invalid intervals and empty weekday sets are rejected', () {
    expect(
        () => MedicationSchedule(
            frequency: MedicationFrequency.interval,
            start: start,
            intervalDays: 0),
        throwsArgumentError);
    expect(
        () => MedicationSchedule(
            frequency: MedicationFrequency.weekdays, start: start),
        throwsArgumentError);
  });
}
