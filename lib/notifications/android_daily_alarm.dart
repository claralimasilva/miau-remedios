import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
// Use the same encoders as the plugin's public Android zonedSchedule.
import 'package:flutter_local_notifications/src/platform_specifics/android/method_channel_mappers.dart'
    show AndroidNotificationDetailsMapper;
import 'package:flutter_local_notifications/src/tz_datetime_mapper.dart'
    show TZDateTimeMapper;

import 'alarm_planner.dart';

const _channel = MethodChannel('dexterous.com/flutter/local_notifications');

/// Android's matchDateTimeComponents.time ignores the start date and can put
/// an already-taken dose back on today's schedule. In plugin 19.5.0 its
/// native Daily frequency (ordinal 0) keeps the explicit first date and
/// repeats by local calendar day. Reuse the same ID so the pending alarm is
/// replaced. A later reconciliation with no date to skip restores the
/// ordinary time-matching schedule.
Future<void> scheduleDeferredDailyAlarm(
  PlannedAlarm alarm,
  AndroidNotificationDetails details,
  String payload,
) {
  assert(alarm.deferFirstDaily && alarm.kind == AlarmKind.daily);
  return _channel.invokeMethod<void>('zonedSchedule', <String, Object?>{
    'id': alarm.id,
    'title': alarm.title,
    'body': alarm.body,
    'platformSpecifics': <String, Object?>{
      ...details.toMap(),
      'scheduleMode': AndroidScheduleMode.exactAllowWhileIdle.name,
    },
    'payload': payload,
    ...alarm.at.toMap(),
    'scheduledNotificationRepeatFrequency': 0,
  });
}
