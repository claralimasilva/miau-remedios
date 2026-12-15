import 'package:flutter_test/flutter_test.dart';
import 'package:remedios_da_clara/medication_schedule.dart';
import 'package:remedios_da_clara/reminder_preferences.dart';

void main() {
  test('divisor of 24 hours is also anchored and never repeats by civil time',
      () {
    final first = DateTime(2026, 12, 15, 8);
    final version = ScheduleVersion(
      effectiveFrom: first,
      schedule: MedicationSchedule.daily(first),
      times: ['08:00'],
      intervalMinutes: 480,
      intervalAnchor: first,
    );
    final history =
        ScheduleHistory([ScheduleVersion.fromJson(version.toJson())]);
    expect(history.repeatsDailyFrom(first), isFalse);
    final all = [
      ...version.occurrencesOn(first),
      ...version.occurrencesOn(DateTime(2026, 12, 16))
    ];
    for (var i = 1; i < all.length; i++) {
      expect(all[i].difference(all[i - 1]), const Duration(hours: 8));
    }
  });

  test('7h interval advances through midnight and survives JSON', () {
    final first = DateTime(2026, 12, 15, 8);
    final v = ScheduleVersion(
      effectiveFrom: first,
      schedule: MedicationSchedule.daily(first),
      times: ['08:00'],
      intervalMinutes: 420,
      intervalAnchor: first,
    );
    final restored = ScheduleVersion.fromJson(v.toJson());
    final history = ScheduleHistory([restored]);
    expect(history.repeatsDailyFrom(first), isFalse);
    expect(history.timesOn(first), ['08:00', '15:00', '22:00']);
    expect(
        history.timesOn(DateTime(2026, 12, 16)), ['05:00', '12:00', '19:00']);
    expect(history.timesOn(DateTime(2026, 12, 17)),
        ['02:00', '09:00', '16:00', '23:00']);
    expect(history.timesOn(DateTime(2026, 12, 14)), isEmpty);
  });

  test('continuous suggestion keeps duration for every pair', () {
    final s = suggestContinuousInterval(
        intervalMinutes: 300,
        wakeMinute: 360,
        sleepMinute: 1380,
        notBefore: DateTime(2026, 12, 15, 6))!;
    expect(s.preview.length, greaterThan(1));
    for (var i = 1; i < s.preview.length; i++) {
      expect(
          s.preview[i].difference(s.preview[i - 1]), const Duration(hours: 5));
    }
  });
  test('continuous schedule respects previous versions and treatment end', () {
    final old = ScheduleVersion(
      effectiveFrom: DateTime(2026, 12, 1),
      schedule: MedicationSchedule.daily(DateTime(2026, 12, 1)),
      times: ['09:00'],
    );
    final first = DateTime(2026, 12, 15, 8);
    final next = ScheduleVersion(
      effectiveFrom: first,
      schedule: MedicationSchedule(
        frequency: MedicationFrequency.daily,
        start: first,
        end: DateTime(2026, 12, 16),
      ),
      times: ['08:00'],
      intervalMinutes: 420,
      intervalAnchor: first,
    );
    final history = ScheduleHistory([old]).withVersion(next);
    expect(history.timesOn(DateTime(2026, 12, 14)), ['09:00']);
    expect(
        history.timesOn(DateTime(2026, 12, 16)), ['05:00', '12:00', '19:00']);
    expect(history.timesOn(DateTime(2026, 12, 17)), isEmpty);
  });
}
