import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:remedios_da_clara/notifications/timezone.dart';
import 'package:remedios_da_clara/medication_schedule.dart';
import 'package:remedios_da_clara/reminder_preferences.dart';

void main() {
  test('DST fold and gap keep elapsed intervals in explicit zone', () {
    final zone = resolveLocation('America/New_York');
    final first = DateTime.utc(2026, 11, 1, 4, 30);
    final version = ScheduleVersion(
        effectiveFrom: DateTime(2026, 10, 31),
        schedule: MedicationSchedule.daily(DateTime(2026, 10, 31)),
        times: ['00:30'],
        intervalMinutes: 60,
        intervalAnchor: first);
    final doses = version.occurrencesOn(DateTime(2026, 11, 1), location: zone);
    expect(doses, hasLength(25));
    expect(doses.where((d) => d.hour == 1 && d.minute == 30), hasLength(2));
    expect(doses[2].difference(doses[1]), const Duration(hours: 1));
    final spring = version.occurrencesOn(DateTime(2027, 3, 14), location: zone);
    expect(spring, hasLength(23));
    expect(spring.where((d) => d.hour == 2), isEmpty);
    expect(tz.TZDateTime.from(doses[1], zone).hour, 1);
  });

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
  test('25h interval in a short treatment has only valid doses', () {
    final start = DateTime.utc(2027, 1, 1);
    final end = DateTime.utc(2027, 1, 2);
    final s = suggestContinuousInterval(
      intervalMinutes: 1500,
      wakeMinute: 360,
      sleepMinute: 1380,
      notBefore: start,
      treatmentEndExclusive: end,
    )!;
    expect(s.preview, hasLength(1));
    expect(s.preview.single.isBefore(end), isTrue);
    expect(s.preview.single.isBefore(start), isFalse);
    expect(
        suggestContinuousInterval(
          intervalMinutes: 1500,
          wakeMinute: 360,
          sleepMinute: 1380,
          notBefore: end,
          treatmentEndExclusive: end,
        ),
        isNull);
  });

  test('short window cannot avoid sleep by dropping a dose', () {
    final start = DateTime.utc(2027, 1, 1, 23);
    final end = DateTime.utc(2027, 1, 2, 2);
    final s = suggestContinuousInterval(
      intervalMinutes: 120,
      wakeMinute: 360,
      sleepMinute: 1380,
      notBefore: start,
      treatmentEndExclusive: end,
    )!;
    expect(s.preview, hasLength(2));
    expect(s.duringSleep, 2);
    expect(
        s.preview.last.difference(s.preview.first), const Duration(hours: 2));
    expect(s.preview.last.isBefore(end), isTrue);
  });

  test('night shift and DST suggestion match saved occurrences', () {
    final zone = resolveLocation('America/New_York');
    final start = tz.TZDateTime(zone, 2027, 3, 13, 22);
    final end = tz.TZDateTime(zone, 2027, 3, 15);
    final s = suggestContinuousInterval(
      intervalMinutes: 420,
      wakeMinute: 1200,
      sleepMinute: 480,
      notBefore: start,
      treatmentEndExclusive: end,
    )!;
    final version = ScheduleVersion(
      effectiveFrom: start,
      schedule: MedicationSchedule(
        frequency: MedicationFrequency.daily,
        start: start,
        end: DateTime(2027, 3, 14),
      ),
      times: ['22:00'],
      intervalMinutes: 420,
      intervalAnchor: s.anchor,
    );
    final actual = [
      ...version.occurrencesOn(DateTime(2027, 3, 13), location: zone),
      ...version.occurrencesOn(DateTime(2027, 3, 14), location: zone),
    ];
    expect(actual.map((d) => d.millisecondsSinceEpoch),
        s.preview.map((d) => d.millisecondsSinceEpoch));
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
