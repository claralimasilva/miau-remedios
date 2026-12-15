import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:remedios_da_clara/main.dart';
import 'package:remedios_da_clara/medication_schedule.dart';
import 'package:remedios_da_clara/notifications/alarm_planner.dart';
import 'package:remedios_da_clara/notifications/timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

Medication med(
  int id,
  MedicationSchedule schedule, {
  List<String> times = const ['08:00'],
  DateTime? from,
}) =>
    Medication(
      id: id,
      name: 'Teste $id',
      amount: '1',
      time: times.first,
      note: '',
      schedules: ScheduleHistory([
        ScheduleVersion(
            effectiveFrom: from ?? schedule.start,
            schedule: schedule,
            times: times),
      ]),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('calendar rules', () {
    test('end date is inclusive and nothing happens after it', () {
      final s = MedicationSchedule(
        frequency: MedicationFrequency.daily,
        start: DateTime(2026, 12, 1),
        end: DateTime(2026, 12, 10),
      );
      expect(s.occursOn(DateTime(2026, 12, 10)), isTrue);
      expect(s.occursOn(DateTime(2026, 12, 11)), isFalse);
      expect(s.nextDays(DateTime(2026, 12, 9), limit: 10), hasLength(2));
    });

    test('end before start is rejected', () {
      expect(
          () => MedicationSchedule(
              frequency: MedicationFrequency.daily,
              start: DateTime(2026, 12, 10),
              end: DateTime(2026, 12, 1)),
          throwsArgumentError);
    });

    test('interval crosses month and year boundaries by civil days', () {
      final s = MedicationSchedule(
        frequency: MedicationFrequency.interval,
        start: DateTime(2026, 12, 30),
        intervalDays: 3,
      );
      expect(s.nextDays(DateTime(2026, 12, 30), limit: 3), [
        DateTime.utc(2026, 12, 30),
        DateTime.utc(2027, 1, 2),
        DateTime.utc(2027, 1, 5)
      ]);
    });

    test('monthly on the 31st falls on the last day of short months', () {
      final s = MedicationSchedule(
        frequency: MedicationFrequency.monthly,
        start: DateTime(2027, 12, 31),
      );
      expect(s.occursOn(DateTime(2028, 2, 29)), isTrue, reason: 'leap year');
      expect(s.occursOn(DateTime(2028, 2, 28)), isFalse);
      expect(s.occursOn(DateTime(2028, 4, 30)), isTrue);
      expect(s.occursOn(DateTime(2029, 2, 28)), isTrue);
    });

    test('monthly on 29/02 continues on 28/02 in common years', () {
      final s = MedicationSchedule(
        frequency: MedicationFrequency.monthly,
        start: DateTime(2028, 2, 29),
      );
      expect(s.occursOn(DateTime(2029, 2, 28)), isTrue);
      expect(s.occursOn(DateTime(2028, 3, 29)), isTrue);
    });

    test('weekly patch change on the same weekday', () {
      final s = MedicationSchedule(
        frequency: MedicationFrequency.interval,
        start: DateTime(2026, 12, 14), // Monday
        intervalDays: 7,
      );
      for (final day in s.nextDays(DateTime(2026, 12, 14), limit: 8)) {
        expect(day.weekday, DateTime.monday);
      }
    });

    test('cycle with pause: day in cycle, next start and pause pills', () {
      final s = MedicationSchedule(
        frequency: MedicationFrequency.cycle,
        start: DateTime(2026, 12, 1),
        activeDays: 21,
        pauseDays: 7,
        pillsDuringPause: true,
      );
      expect(s.cycleDay(DateTime(2026, 12, 1)), 1);
      expect(s.cycleDay(DateTime(2026, 12, 22)), 22);
      expect(s.dayKind(DateTime(2026, 12, 22)), ScheduleDay.pauseWithPills);
      expect(s.occursOn(DateTime(2026, 12, 22)), isTrue,
          reason: 'reminders continue during the pause');
      expect(s.countsOn(DateTime(2026, 12, 22)), isFalse,
          reason: 'pause never counts for adherence');
      expect(
          s.nextCycleStart(DateTime(2026, 12, 10)), DateTime.utc(2026, 12, 29));
      expect(
          s.scheduledDays(DateTime(2026, 12, 1), DateTime(2026, 12, 28)), 21);
    });

    test('cycle without pause pills has no reminders in the pause', () {
      final s = MedicationSchedule(
        frequency: MedicationFrequency.cycle,
        start: DateTime(2026, 12, 1),
        activeDays: 21,
        pauseDays: 7,
      );
      expect(s.occursOn(DateTime(2026, 12, 25)), isFalse);
      expect(s.dayKind(DateTime(2026, 12, 25)), ScheduleDay.pause);
    });

    test('local times near midnight use the civil date', () {
      final s = MedicationSchedule(
        frequency: MedicationFrequency.interval,
        start: DateTime(2026, 12, 14),
        intervalDays: 2,
      );
      expect(s.occursOn(DateTime(2026, 12, 16, 23, 59)), isTrue);
      expect(s.occursOn(DateTime(2026, 12, 17, 0, 1)), isFalse);
    });

    test('stock duration follows the frequency', () {
      final weekly = MedicationSchedule(
          frequency: MedicationFrequency.interval,
          start: DateTime(2026, 12, 14),
          intervalDays: 7);
      expect(weekly.averageDaysPerDay, closeTo(1 / 7, 1e-9));
      final m = med(1, weekly)..stockRemaining = 4; // four weekly doses
      expect(m.estimatedStockDays, closeTo(28, 1e-9));
    });

    test('schedule survives JSON with end date and pause pills', () {
      final s = MedicationSchedule(
        frequency: MedicationFrequency.cycle,
        start: DateTime(2026, 12, 1),
        end: DateTime(2027, 6, 1),
        activeDays: 24,
        pauseDays: 4,
        pillsDuringPause: true,
      );
      final back = MedicationSchedule.fromJson(
          jsonDecode(jsonEncode(s.toJson())) as Map<String, dynamic>);
      expect(back.sameRulesAs(s), isTrue);
    });
  });

  group('versions and migration', () {
    test('medications saved before frequencies become daily with same times',
        () {
      final legacy = Medication.fromJson({
        'id': 9,
        'name': 'Antigo',
        'amount': '1',
        'time': '08:00',
        'times': ['08:00', '20:00'],
        'note': '',
      });
      expect(legacy.schedule.frequency, MedicationFrequency.daily);
      expect(legacy.times, ['08:00', '20:00']);
      expect(legacy.timesOn(DateTime(2019, 5, 1)), ['08:00', '20:00']);
      expect(legacy.schedules.repeatsDailyFrom(DateTime(2026, 12, 14)), isTrue);
    });

    test('invalid saved schedules fall back to the daily times', () {
      final m = Medication.fromJson({
        'id': 9,
        'name': 'x',
        'amount': '1',
        'times': ['09:00'],
        'note': '',
        'schedules': [
          {'broken': true}
        ],
      });
      expect(m.times, ['09:00']);
      expect(m.schedule.isDaily, isTrue);
    });

    test('editing mid-cycle keeps past days under the old rules', () {
      final original = med(
        1,
        MedicationSchedule(
            frequency: MedicationFrequency.cycle,
            start: DateTime(2026, 12, 1),
            activeDays: 21,
            pauseDays: 7),
        times: ['08:00'],
      );
      final edited = original.withSchedules(original.schedules.withVersion(
        ScheduleVersion(
          effectiveFrom: DateTime(2026, 12, 10),
          schedule: MedicationSchedule.daily(DateTime(2026, 12, 10)),
          times: ['21:00'],
        ),
      ));
      expect(edited.timesOn(DateTime(2026, 12, 5)), ['08:00']);
      expect(edited.timesOn(DateTime(2026, 12, 10)), ['21:00']);
      expect(edited.schedules.versions, hasLength(2));
      // Round trip keeps both versions.
      final back = Medication.fromJson(
          jsonDecode(jsonEncode(edited.toJson())) as Map<String, dynamic>);
      expect(back.timesOn(DateTime(2026, 12, 5)), ['08:00']);
      expect(back.timesOn(DateTime(2026, 12, 25)), ['21:00']);
    });

    test('a later edit on the same day replaces that day\'s version', () {
      final m = med(1, MedicationSchedule.daily(DateTime(2026, 12, 1)));
      final once = m.schedules.withVersion(ScheduleVersion(
          effectiveFrom: DateTime(2026, 12, 14),
          schedule: MedicationSchedule.daily(DateTime(2026, 12, 14)),
          times: ['09:00']));
      final twice = once.withVersion(ScheduleVersion(
          effectiveFrom: DateTime(2026, 12, 14),
          schedule: MedicationSchedule.daily(DateTime(2026, 12, 14)),
          times: ['10:00']));
      expect(twice.versions, hasLength(2));
      expect(twice.timesOn(DateTime(2026, 12, 14)), ['10:00']);
    });

    test('nothing is expected before the first version', () {
      final m = med(1, MedicationSchedule.daily(DateTime(2026, 12, 20)));
      expect(m.timesOn(DateTime(2026, 12, 19)), isEmpty);
      expect(m.times, ['08:00'], reason: 'future start still shows times');
    });
  });

  group('alarms follow the schedule', () {
    late tz.Location sp;
    setUpAll(() => sp = resolveLocation('America/Sao_Paulo'));

    test('weekly medication only gets one-shot alarms on its weekday', () {
      final weekly = med(
          2,
          MedicationSchedule(
              frequency: MedicationFrequency.weekdays,
              start: DateTime(2026, 12, 1),
              weekdays: [DateTime.wednesday]));
      final plan = planAlarms(
        medications: [weekly.toAlarmMedication(DateTime(2026, 12, 14))],
        handled: {},
        now: tz.TZDateTime(sp, 2026, 12, 14, 7),
      );
      final mains = plan.alarms.where((a) => a.kind == AlarmKind.occurrence);
      expect(mains.map((a) => a.at.weekday).toSet(), {DateTime.wednesday});
      expect(plan.alarms.where((a) => a.kind == AlarmKind.daily), isEmpty);
    });

    test('daily with an end date uses one-shot alarms up to the end', () {
      final ending = med(
          3,
          MedicationSchedule(
              frequency: MedicationFrequency.daily,
              start: DateTime(2026, 12, 1),
              end: DateTime(2026, 12, 16)));
      final plan = planAlarms(
        medications: [ending.toAlarmMedication(DateTime(2026, 12, 14))],
        handled: {},
        now: tz.TZDateTime(sp, 2026, 12, 14, 7),
      );
      final mains = plan.alarms.where((a) => a.kind == AlarmKind.occurrence);
      expect(mains.map((a) => a.at.day).toList(), [14, 15, 16]);
    });

    test('as-needed medication has no alarms', () {
      final sos = med(
          4,
          MedicationSchedule(
              frequency: MedicationFrequency.asNeeded,
              start: DateTime(2026, 12, 1)));
      final plan = planAlarms(
        medications: [sos.toAlarmMedication(DateTime(2026, 12, 14))],
        handled: {},
        now: tz.TZDateTime(sp, 2026, 12, 14, 7),
      );
      expect(plan.alarms, isEmpty);
    });

    test('a zone change keeps the wall-clock time of each dose', () {
      final weekly = med(
          2,
          MedicationSchedule(
              frequency: MedicationFrequency.interval,
              start: DateTime(2026, 12, 14),
              intervalDays: 2));
      for (final zone in ['America/Sao_Paulo', 'Europe/Lisbon', 'Asia/Tokyo']) {
        final location = resolveLocation(zone);
        final plan = planAlarms(
          medications: [weekly.toAlarmMedication(DateTime(2026, 12, 14))],
          handled: {},
          now: tz.TZDateTime(location, 2026, 12, 14, 7),
        );
        final first =
            plan.alarms.firstWhere((a) => a.kind == AlarmKind.occurrence);
        expect(first.at.hour, 8);
        expect(first.at.location.name, zone);
      }
    });
  });

  group('store', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('pauses and other days are not doses of the day', () {
      final store = MedicationStore();
      final today = DateTime.now();
      final todayCivil = DateTime(today.year, today.month, today.day);
      store.items.addAll([
        med(1, MedicationSchedule.daily(todayCivil)),
        med(
            2,
            MedicationSchedule(
                frequency: MedicationFrequency.interval,
                start: todayCivil.add(const Duration(days: 1)),
                intervalDays: 2)),
      ]);
      expect(store.dosesOn(today).map((d) => d.medication.id), [1]);
      expect(store.totalDoseCount, 1);
      final next = store.nextOccurrence(
          DateTime(todayCivil.year, todayCivil.month, todayCivil.day, 23, 59));
      expect(next, isNotNull);
    });

    test('as-needed use earns no coins and does not count for adherence',
        () async {
      final store = MedicationStore();
      final sos = med(
          5,
          MedicationSchedule(
              frequency: MedicationFrequency.asNeeded,
              start: DateTime(2026, 1, 1)));
      store.items.add(sos);
      expect(await store.recordDose(sos, DateTime.now()), isTrue);
      expect(store.coins, 0);
      expect(store.history.single.coinsAwarded, isFalse);
      expect(store.countsForAdherence(store.history.single), isFalse);
    });

    test('two repeated UTC occurrences remain distinct in store and backup',
        () async {
      final store = MedicationStore();
      final planned = DateTime(2026, 11, 1);
      final first = DateTime.utc(2026, 11, 1, 5, 30);
      final second = DateTime.utc(2026, 11, 1, 6, 30);
      final daily = med(9, MedicationSchedule.daily(planned), times: ['01:30']);
      store.items.add(daily);
      for (final instant in [first, second]) {
        expect(
            await store.recordDose(daily, instant,
                scheduledTime: '01:30',
                scheduledDateKey: '2026-11-01',
                occurrenceUtc: instant.millisecondsSinceEpoch),
            isTrue);
      }
      expect(store.history, hasLength(2));
      expect(deduplicateDoseRecords(store.history), hasLength(2));
      expect(
          store.recordFor(daily, DateTime(2026, 10, 31), '22:30',
              occurrenceUtc: first.millisecondsSinceEpoch),
          isNotNull);
      final restored = MedicationStore();
      await restored.restoreBackupData(store.createBackupData());
      expect(restored.history.map((r) => r.occurrenceUtc).toSet(),
          {first.millisecondsSinceEpoch, second.millisecondsSinceEpoch});
    });

    test('late manual record keeps scheduled day and actual instant', () async {
      final store = MedicationStore();
      final planned = DateTime(2026, 1, 10);
      final taken = DateTime(2026, 1, 11, 0, 15);
      final daily = med(6, MedicationSchedule.daily(planned), times: ['23:00']);
      store.items.add(daily);
      expect(
          await store.recordDose(daily, taken,
              scheduledTime: '23:00', scheduledDateKey: '2026-01-10'),
          isTrue);
      expect(store.history.single.dateKey, '2026-01-10');
      expect(store.history.single.takenAt, taken);
      expect(
          await store.recordDose(daily, taken,
              scheduledTime: '23:00', scheduledDateKey: '2026-01-10'),
          isFalse);
      expect(store.history, hasLength(1));
    });

    test('invalid explicit schedule cannot overwrite existing backup data',
        () async {
      final store = MedicationStore();
      store.items.add(med(1, MedicationSchedule.daily(DateTime(2026, 1, 1))));
      final backup = store.createBackupData();
      final row = (backup['medications'] as List).single as Map;
      row['schedules'] = [
        {'intervalMinutes': 480, 'intervalAnchor': 'invalid'}
      ];
      await expectLater(store.restoreBackupData(backup), throwsFormatException);
      expect(store.items.single.id, 1);
      expect(store.items.single.schedule.isDaily, isTrue);
    });

    test('concurrent dose saves persist both records and matching coins',
        () async {
      final store = MedicationStore();
      final today = DateTime.now();
      final medication = med(
          1,
          MedicationSchedule.daily(
              DateTime(today.year, today.month, today.day)),
          times: ['08:00', '12:00']);
      store.items.add(medication);
      final results = await Future.wait([
        store.recordDose(medication, today, scheduledTime: '08:00'),
        store.recordDose(medication, today, scheduledTime: '12:00'),
      ]);
      expect(results, [true, true]);
      final prefs = await SharedPreferences.getInstance();
      final saved =
          (jsonDecode(prefs.getString('dose_history_v1')!) as List).cast<Map>();
      expect(
          saved.map((row) => row['scheduledTime']).toSet(), {'08:00', '12:00'});
      expect(prefs.getInt('miau_coins_v1'), 10);
      final savedMedication =
          (jsonDecode(prefs.getString(MedicationStore.medicationsKey)!) as List)
              .single as Map;
      expect(savedMedication['taken'], isTrue);
    });

    test('report adherence lookup matches the store for all record types', () {
      final store = MedicationStore();
      final start = DateTime(2026, 1, 1);
      store.items.addAll([
        med(1, MedicationSchedule.daily(start)),
        med(
            2,
            MedicationSchedule(
                frequency: MedicationFrequency.asNeeded, start: start)),
        med(
            3,
            MedicationSchedule(
                frequency: MedicationFrequency.interval,
                start: start,
                intervalDays: 2)),
      ]);
      final lookup = DoseAdherenceLookup(store.items);
      for (var id = 1; id <= 4; id++) {
        for (final date in ['2026-01-01', '2026-01-02']) {
          for (final status in ['taken', 'skipped', 'missed']) {
            final record = DoseRecord(
                medicationId: id,
                medicationName: 'Teste',
                amount: '1',
                scheduledTime: '08:00',
                dateKey: date,
                status: status,
                takenAt: null);
            expect(lookup.counts(record), store.countsForAdherence(record));
          }
        }
      }
    });

    test('regular doses still earn coins', () async {
      final store = MedicationStore();
      final now = DateTime.now();
      final daily = med(
          6, MedicationSchedule.daily(DateTime(now.year, now.month, now.day)));
      store.items.add(daily);
      await store.recordDose(daily, now, scheduledTime: '08:00');
      expect(store.coins, 5);
    });

    test('widget snapshot preserves all slots and alarm ids across days', () {
      final store = MedicationStore();
      final now = DateTime(2026, 12, 14, 7);
      store.items.add(med(1, MedicationSchedule.daily(DateTime(2026, 12, 1)),
          times: ['08:00', '12:00', '20:00']));
      final data = jsonDecode(store.widgetOccurrencesJson(now)) as Map;
      final days = data['days'] as Map;
      for (final entry in days.entries) {
        final slots = (entry.value as List).cast<Map>();
        expect(slots.map((d) => d['time']), ['08:00', '12:00', '20:00']);
        for (final slot in slots) {
          final time = slot['time'] as String;
          final day = entry.key as String;
          expect(slot['counts'], isTrue);
          expect(slot['cancelIds'], [
            for (final stage in [1, 6, 24])
              followUpAlarmId(1, time, day, stage),
            snoozeAlarmId(1, time, day),
          ]);
        }
      }
    });

    test('widget data lists computed doses and alarm ids to cancel', () {
      final store = MedicationStore();
      final now = DateTime(2026, 12, 14, 7);
      store.items.addAll([
        med(1, MedicationSchedule.daily(DateTime(2026, 12, 1))),
        med(
            2,
            MedicationSchedule(
                frequency: MedicationFrequency.weekdays,
                start: DateTime(2026, 12, 1),
                weekdays: [DateTime.tuesday])),
      ]);
      final data =
          jsonDecode(store.widgetOccurrencesJson(now)) as Map<String, dynamic>;
      final days = data['days'] as Map<String, dynamic>;
      expect(days, hasLength(MedicationStore.widgetDays));
      final monday = (days['2026-12-14'] as List).cast<Map>();
      expect(monday.map((d) => d['medicationId']), [1]);
      final tuesday = (days['2026-12-15'] as List).cast<Map>();
      expect(tuesday.map((d) => d['medicationId']).toSet(), {1, 2});
      final weekly = tuesday.firstWhere((d) => d['medicationId'] == 2);
      expect(weekly['cancelIds'],
          contains(occurrenceAlarmId(2, '2026-12-15', '08:00')));
      final daily = tuesday.firstWhere((d) => d['medicationId'] == 1);
      expect(daily['cancelIds'],
          isNot(contains(occurrenceAlarmId(1, '2026-12-15', '08:00'))),
          reason: 'daily alarms repeat and must not be cancelled');
      expect(daily['cancelIds'],
          contains(followUpAlarmId(1, '08:00', '2026-12-15', 24)));
    });

    test('backup keeps schedules and version 1 files still restore', () async {
      final store = MedicationStore();
      store.items.add(med(
          7,
          MedicationSchedule(
              frequency: MedicationFrequency.monthly,
              start: DateTime(2026, 1, 31))));
      final backup = store.createBackupData();
      expect(backup['schemaVersion'], 3);

      final other = MedicationStore();
      await other.restoreBackupData(
          jsonDecode(jsonEncode(backup)) as Map<String, dynamic>);
      expect(
          other.items.single.schedule.frequency, MedicationFrequency.monthly);

      final legacy = MedicationStore();
      await legacy.restoreBackupData({
        'format': 'miau-remedios-backup',
        'schemaVersion': 1,
        'medications': [
          {
            'id': 8,
            'name': 'Antigo',
            'amount': '1',
            'times': ['07:00'],
            'note': ''
          }
        ],
        'history': [],
      });
      expect(legacy.items.single.schedule.isDaily, isTrue);
      expect(legacy.items.single.times, ['07:00']);
    });
  });
}
