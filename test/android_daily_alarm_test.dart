import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remedios_da_clara/notifications/alarm_planner.dart';
import 'package:remedios_da_clara/notifications/android_daily_alarm.dart';
import 'package:remedios_da_clara/notifications/timezone.dart';
import 'package:timezone/timezone.dart' as tz;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'early dose replaces its daily alarm with tomorrow as the first date',
    () async {
      final location = resolveLocation('America/Fortaleza');
      final now = tz.TZDateTime(location, 2026, 12, 18, 13);
      const times = ['14:00', '20:00'];
      final medication = AlarmMedication(
        id: 7,
        name: 'Medication for test',
        amount: 'Test',
        timesOn: (_) => times,
        dailyTimes: times,
      );
      PlannedAlarm dailyAlarm(AlarmPlan plan, String time) =>
          plan.alarms.singleWhere(
            (alarm) =>
                alarm.kind == AlarmKind.daily &&
                alarm.payload['scheduledTime'] == time,
          );
      AlarmPlan planAt(tz.TZDateTime time, Set<String> handled) =>
          planAlarms(medications: [medication], handled: handled, now: time);

      final pending = dailyAlarm(planAt(now, {}), '14:00');
      expect(pending.at, tz.TZDateTime(location, 2026, 12, 18, 14));
      expect(pending.deferFirstDaily, isFalse);

      final taken = {doseIdentity(7, '2026-12-18', '14:00')};
      final plan = planAt(now, taken);
      final deferred = dailyAlarm(plan, '14:00');
      expect(
        deferred.id,
        pending.id,
        reason: 'replace, do not add a duplicate',
      );
      expect(deferred.at, tz.TZDateTime(location, 2026, 12, 19, 14));
      expect(deferred.deferFirstDaily, isTrue);
      final other = dailyAlarm(plan, '20:00');
      expect(other.at, tz.TZDateTime(location, 2026, 12, 18, 20));
      expect(other.deferFirstDaily, isFalse);
      expect(
        plan.alarms.where(
          (alarm) =>
              alarm.kind == AlarmKind.followUp &&
              alarm.payload['dateKey'] == '2026-12-18' &&
              alarm.payload['scheduledTime'] == '14:00',
        ),
        isEmpty,
      );

      const channel = MethodChannel(
        'dexterous.com/flutter/local_notifications',
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final payload = jsonEncode(deferred.payload);
      await scheduleDeferredDailyAlarm(
        deferred,
        const AndroidNotificationDetails('test', 'Test'),
        payload,
      );

      final call = calls.single;
      expect(call.method, 'zonedSchedule');
      final args = Map<Object?, Object?>.from(call.arguments as Map);
      expect(args['id'], pending.id);
      expect(args['scheduledDateTime'], '2026-12-19T14:00:00');
      expect(args['timeZoneName'], 'America/Fortaleza');
      expect(args['scheduledNotificationRepeatFrequency'], 0);
      expect(args, isNot(contains('matchDateTimeComponents')));
      expect(args['payload'], payload);

      // After today's slot has passed, normal daily scheduling again chooses
      // the correct next date, so no special start date is needed.
      final normalAgain = dailyAlarm(
        planAt(tz.TZDateTime(location, 2026, 12, 18, 15), taken),
        '14:00',
      );
      expect(normalAgain.id, deferred.id);
      expect(normalAgain.at, deferred.at);
      expect(normalAgain.deferFirstDaily, isFalse);
    },
  );
}
