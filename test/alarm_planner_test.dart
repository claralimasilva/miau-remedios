import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:remedios_da_clara/notifications/alarm_planner.dart';
import 'package:remedios_da_clara/notifications/timezone.dart';
import 'package:timezone/timezone.dart' as tz;

AlarmMedication daily(int id, List<String> times, {String name = 'Remédio'}) =>
    AlarmMedication(
      id: id,
      name: name,
      amount: '1 comprimido',
      timesOn: (_) => times,
      dailyTimes: times,
    );

AlarmMedication everyOtherDay(int id, List<String> times) => AlarmMedication(
      id: id,
      name: 'Alternado',
      amount: '1',
      timesOn: (day) => day.day.isEven ? times : const [],
    );

List<String> hourly(int count) => [
      for (var i = 0; i < count; i++)
        '${(i ~/ 60).toString().padLeft(2, '0')}:${(i % 60).toString().padLeft(2, '0')}'
    ];

void main() {
  late tz.Location saoPaulo;
  setUpAll(() => saoPaulo = resolveLocation('America/Sao_Paulo'));

  test('high frequency planning resolves each medication/day once', () {
    final calls = <String, int>{};
    final now = tz.TZDateTime(saoPaulo, 2026, 12, 14, 7);
    final medications = [
      for (var id = 1; id <= 4; id++)
        AlarmMedication(
          id: id,
          name: 'Sintético',
          amount: '1',
          timesOn: (_) => throw StateError('Unexpected civil slots'),
          continuousOn: (day, location) {
            final key = '$id:${civilDateKey(day)}:${location.name}';
            calls.update(key, (value) => value + 1, ifAbsent: () => 1);
            final midnight =
                tz.TZDateTime(location, day.year, day.month, day.day);
            return [
              for (var i = 0; i < 48; i++)
                midnight.add(Duration(minutes: 30 * i)),
            ];
          },
        ),
    ];
    final watch = Stopwatch()..start();
    final plan = planAlarms(medications: medications, handled: {}, now: now);
    watch.stop();
    expect(plan.windowDays, minimumWindowDays);
    expect(calls.values, everyElement(1));
    expect(calls.length, 4 * (defaultWindowDays + 1));
    final main = plan.alarms.where((a) => a.kind == AlarmKind.occurrence);
    expect(main, isNotEmpty);
    expect(
        main.every(
            (a) => a.payload['occurrenceUtc'] == a.at.millisecondsSinceEpoch),
        isTrue);
    // Timing is informational; the invocation count is the stable regression guard.
    // ignore: avoid_print
    print('Synthetic planner: ${calls.length} day resolutions; '
        '${watch.elapsedMicroseconds} us');
  });

  test('full budget counts omitted follow-ups without scheduling them', () {
    final now = tz.TZDateTime(saoPaulo, 2026, 12, 14, 7);
    final medications = [
      daily(1, ['08:00'])
    ];
    final full = planAlarms(
        medications: medications,
        handled: {},
        now: now,
        budget: 1,
        windowDays: 1);
    final ample = planAlarms(
        medications: medications,
        handled: {},
        now: now,
        budget: 30,
        windowDays: 1);
    expect(full.alarms.map((a) => a.kind), [AlarmKind.daily]);
    expect(full.droppedFollowUps, 4);
    expect(full.droppedFollowUps,
        ample.alarms.where((a) => a.kind == AlarmKind.followUp).length);
    expect(ample.droppedFollowUps, 0);
  });

  group('alarm ids', () {
    test('keep the ranges used by earlier versions', () {
      // Values computed by 1.0.35 for the same inputs.
      expect(dailyAlarmId(1, '08:00'), inInclusiveRange(1, dailyAlarmIdMax));
      expect(followUpAlarmId(1, '08:00', '2026-12-14', 1),
          inInclusiveRange(followUpIdStart, followUpIdEnd));
      expect(isSnoozeAlarmId(snoozeAlarmId(1, '08:00', '2026-12-14')), isTrue);
      final occurrence = occurrenceAlarmId(1, '2026-12-14', '08:00');
      expect(occurrence, inInclusiveRange(occurrenceIdStart, occurrenceIdEnd));
      expect(isManagedAlarmId(occurrence), isTrue);
      expect(
          isManagedAlarmId(snoozeAlarmId(1, '08:00', '2026-12-14')), isFalse);
      expect(isManagedAlarmId(0), isFalse, reason: 'test notification');
    });

    test('are stable for the same occurrence', () {
      expect(occurrenceAlarmId(7, '2026-02-28', '21:30'),
          occurrenceAlarmId(7, '2026-02-28', '21:30'));
      expect(occurrenceAlarmId(7, '2026-02-28', '21:30'),
          isNot(occurrenceAlarmId(7, '2026-03-01', '21:30')));
    });
  });

  group('planAlarms', () {
    test('daily medication gets one repeating alarm per time', () {
      final now = tz.TZDateTime(saoPaulo, 2026, 12, 14, 7);
      final plan = planAlarms(medications: [
        daily(1, ['08:00', '20:00'])
      ], handled: {}, now: now);
      final mains = plan.alarms.where((a) => a.kind == AlarmKind.daily);
      expect(mains, hasLength(2));
      expect(mains.first.at, tz.TZDateTime(saoPaulo, 2026, 12, 14, 8));
      expect(plan.complete, isTrue);
      expect(plan.coveredUntil, isNull, reason: 'no one-shot schedules');
      expect(plan.alarms.where((a) => a.kind == AlarmKind.windowEnd), isEmpty);
    });

    test('a dose already handled today starts tomorrow', () {
      final now = tz.TZDateTime(saoPaulo, 2026, 12, 14, 7);
      final plan = planAlarms(
        medications: [
          daily(1, ['08:00'])
        ],
        handled: {'1:2026-12-14:08:00'},
        now: now,
      );
      final main = plan.alarms.singleWhere((a) => a.kind == AlarmKind.daily);
      expect(main.at, tz.TZDateTime(saoPaulo, 2026, 12, 15, 8));
      expect(
          plan.alarms.where((a) =>
              a.kind == AlarmKind.followUp &&
              a.payload['dateKey'] == '2026-12-14'),
          isEmpty);
    });

    test('payload never contains the medication name', () {
      final now = tz.TZDateTime(saoPaulo, 2026, 12, 14, 7);
      final plan = planAlarms(
        medications: [
          daily(1, ['08:00'], name: 'Segredo'),
          everyOtherDay(2, ['09:00']),
        ],
        handled: {},
        now: now,
      );
      for (final alarm in plan.alarms) {
        expect(alarm.payloadJson, isNot(contains('Segredo')));
        expect(alarm.title, isNot(contains('Segredo')));
        expect(jsonDecode(alarm.payloadJson), isA<Map>());
      }
    });

    test('one-shot schedules cover the window and warn before it ends', () {
      final now = tz.TZDateTime(saoPaulo, 2026, 12, 14, 7);
      final plan = planAlarms(medications: [
        everyOtherDay(2, ['09:00'])
      ], handled: {}, now: now);
      final mains = plan.alarms.where((a) => a.kind == AlarmKind.occurrence);
      expect(mains.map((a) => a.at.day).toSet(),
          {14, 16, 18, 20, 22, 24, 26}); // even days inside 14 days
      expect(plan.windowDays, defaultWindowDays);
      final notice =
          plan.alarms.singleWhere((a) => a.kind == AlarmKind.windowEnd);
      expect(notice.at, tz.TZDateTime(saoPaulo, 2026, 12, 27, 10));
      expect(plan.coveredUntil, DateTime(2026, 12, 28));
    });

    test('more than 125 daily slots are still all scheduled', () {
      final now = tz.TZDateTime(saoPaulo, 2026, 12, 14, 0, 30);
      final plan = planAlarms(
          medications: [daily(1, hourly(200))], handled: {}, now: now);
      expect(
          plan.alarms.where((a) => a.kind == AlarmKind.daily), hasLength(200));
      expect(plan.complete, isTrue);
      expect(plan.alarms.length, lessThanOrEqualTo(defaultAlarmBudget));
      expect(plan.droppedFollowUps, greaterThan(0));
    });

    test('window shrinks to fit the budget, then reports what is left out', () {
      final now = tz.TZDateTime(saoPaulo, 2026, 12, 14, 0, 30);
      final many = AlarmMedication(
        id: 3,
        name: 'Muitos',
        amount: '1',
        timesOn: (_) => hourly(250),
      );
      final plan = planAlarms(medications: [many], handled: {}, now: now);
      expect(plan.windowDays, minimumWindowDays);
      expect(plan.droppedMain, greaterThan(0));
      expect(plan.complete, isFalse);
      expect(plan.alarms.length, lessThanOrEqualTo(defaultAlarmBudget));
      // The nearest doses are the ones kept.
      final mains = plan.alarms
          .where((a) => a.kind == AlarmKind.occurrence)
          .map((a) => a.at)
          .toList();
      expect(mains.first.day, 14);
    });

    test('window notice never exceeds global budget with repeating alarms', () {
      final now = tz.TZDateTime(saoPaulo, 2026, 12, 14, 7);
      final plan = planAlarms(
        medications: [
          daily(1, ['08:00', '09:00']),
          everyOtherDay(2, ['10:00'])
        ],
        handled: {},
        now: now,
        budget: 2,
      );
      expect(plan.alarms.length, lessThanOrEqualTo(2));
      expect(plan.complete, isFalse);
      expect(plan.alarms.where((a) => a.kind == AlarmKind.windowEnd),
          hasLength(1));
    });

    test('shared budget includes existing snoozes and test alarms', () {
      final now = tz.TZDateTime(saoPaulo, 2026, 12, 14, 7);
      final plan = planAlarms(
        medications: [
          daily(1, ['08:00']),
          daily(2, ['09:00'])
        ],
        handled: {},
        now: now,
        budget: 4,
        reservedPending: 3,
      );
      expect(plan.alarms, hasLength(1));
      expect(plan.droppedMain, 1);
      expect(plan.complete, isFalse);
    });

    test('repeated local times have distinct UTC alarms and handling', () {
      final zone = resolveLocation('America/New_York');
      final first = DateTime.utc(2026, 11, 1, 5, 30);
      final second = DateTime.utc(2026, 11, 1, 6, 30);
      final med = AlarmMedication(
        id: 7,
        name: 'Teste',
        amount: '1',
        timesOn: (_) => const [],
        continuousOn: (day, _) =>
            day.day == 1 && day.month == 11 ? [first, second] : [],
      );
      AlarmPlan plan(Set<String> handled) => planAlarms(
          medications: [med],
          handled: handled,
          now: tz.TZDateTime(zone, 2026, 11, 1, 0),
          windowDays: 2);
      final mains =
          plan({}).alarms.where((a) => a.kind == AlarmKind.occurrence).toList();
      expect(mains, hasLength(2));
      expect(mains.map((a) => a.payload['scheduledTime']), ['01:30', '01:30']);
      expect(mains.map((a) => a.id).toSet(), hasLength(2));
      final remaining = plan({
        doseIdentity(7, '2026-11-01', '01:30', first.millisecondsSinceEpoch)
      }).alarms.where((a) => a.kind == AlarmKind.occurrence);
      expect(remaining.single.payload['occurrenceUtc'],
          second.millisecondsSinceEpoch);
      expect(
          occurrenceAlarmId(7, '2026-11-01', '01:30',
              occurrenceUtc: first.millisecondsSinceEpoch),
          occurrenceAlarmId(7, '2026-10-31', '22:30',
              occurrenceUtc: first.millisecondsSinceEpoch));
    });

    test('as-needed medication never gets alarms', () {
      final now = tz.TZDateTime(saoPaulo, 2026, 12, 14, 7);
      final plan = planAlarms(
        medications: [
          AlarmMedication(
              id: 4,
              name: 'SOS',
              amount: '1',
              timesOn: (_) => const ['08:00'],
              silent: true),
        ],
        handled: {},
        now: now,
      );
      expect(plan.alarms, isEmpty);
    });

    test('yesterday\'s pending dose keeps its +24h reminder', () {
      final now = tz.TZDateTime(saoPaulo, 2026, 12, 14, 7);
      final plan = planAlarms(medications: [
        daily(1, ['08:00'])
      ], handled: {}, now: now);
      final late = plan.alarms.where((a) =>
          a.kind == AlarmKind.followUp &&
          a.payload['dateKey'] == '2026-12-13' &&
          a.payload['stage'] == 24);
      expect(late, hasLength(1));
      expect(late.single.at, tz.TZDateTime(saoPaulo, 2026, 12, 14, 8, 1));
    });

    test('uses the zone of now: same wall time in another zone', () {
      final tokyo = resolveLocation('Asia/Tokyo');
      final now = tz.TZDateTime(tokyo, 2026, 12, 14, 7);
      final plan = planAlarms(medications: [
        daily(1, ['08:00'])
      ], handled: {}, now: now);
      final main = plan.alarms.singleWhere((a) => a.kind == AlarmKind.daily);
      expect(main.at.location.name, 'Asia/Tokyo');
      expect(main.at.hour, 8);
      expect(main.payload['tz'], 'Asia/Tokyo');
    });

    test('zone change produces different payloads so alarms are replanned', () {
      final a = planAlarms(medications: [
        daily(1, ['08:00'])
      ], handled: {}, now: tz.TZDateTime(saoPaulo, 2026, 12, 14, 7));
      final b = planAlarms(
          medications: [
            daily(1, ['08:00'])
          ],
          handled: {},
          now:
              tz.TZDateTime(resolveLocation('Europe/Lisbon'), 2026, 12, 14, 7));
      expect(a.alarms.first.id, b.alarms.first.id);
      expect(a.alarms.first.payloadJson, isNot(b.alarms.first.payloadJson));
    });

    test('same inputs produce identical payloads (no needless rescheduling)',
        () {
      final now = tz.TZDateTime(saoPaulo, 2026, 12, 14, 7);
      final meds = [
        daily(1, ['08:00']),
        everyOtherDay(2, ['09:00'])
      ];
      final a = planAlarms(medications: meds, handled: {}, now: now);
      final b = planAlarms(
          medications: meds,
          handled: {},
          now: now.add(const Duration(minutes: 20)));
      expect(a.alarms.map((x) => '${x.id}${x.payloadJson}').toList(),
          b.alarms.map((x) => '${x.id}${x.payloadJson}').toList());
    });

    test('daylight saving gap moves the alarm forward, not to the day before',
        () {
      // New York springs forward on 2026-03-08: 02:30 does not exist.
      final ny = resolveLocation('America/New_York');
      final now = tz.TZDateTime(ny, 2026, 3, 7, 12);
      final plan = planAlarms(
        medications: [
          AlarmMedication(
              id: 5,
              name: 'Noite',
              amount: '1',
              timesOn: (_) => const ['02:30']),
        ],
        handled: {},
        now: now,
      );
      final march8 = plan.alarms.firstWhere((a) =>
          a.kind == AlarmKind.occurrence &&
          a.payload['dateKey'] == '2026-03-08');
      expect(march8.at.day, 8);
      expect(march8.at.hour, 3);
    });
  });

  test('timezone signature changes with zone or offset', () {
    final winter = DateTime(2026, 1, 1);
    expect(timezoneSignature('America/Sao_Paulo', winter),
        isNot(timezoneSignature('Europe/Lisbon', winter)));
  });
}
