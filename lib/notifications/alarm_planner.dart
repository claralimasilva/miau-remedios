/// Pure alarm planning: decides which Android alarms should exist, without
/// touching the notification plugin. `NotificationService.reconcile` applies
/// the plan by diffing it against the pending notifications.
library;

import 'dart:convert';

import 'package:timezone/timezone.dart' as tz;

// Notification ID ranges. Existing ranges are kept so alarms created by
// earlier versions are recognised and nothing needs migrating.
const dailyAlarmIdMax = 199999999; // 1..199,999,999: repeating daily alarms.
const snoozeIdStart = 200000000; // 200M..399,999,999: user snoozes.
const snoozeIdEnd = 399999999;
const occurrenceIdStart = 400000000; // 400M..899,999,999: one-shot alarms.
const occurrenceIdEnd = 899999999;
const windowEndAlarmId = 900000001; // "open the app" notice.
const followUpIdStart = 1000000000; // 1B..2,073,741,823: +1h/+6h/+24h.
const followUpIdEnd = 2073741823;

/// Android keeps at most 500 alarms per app. Snoozes, the widget refresh and
/// the daily background tick also need room.
const defaultAlarmBudget = 400;
const defaultWindowDays = 14;
const minimumWindowDays = 2;

int _fnv(String value, int mask) {
  var hash = 0x811C9DC5;
  for (final codeUnit in value.codeUnits) {
    hash ^= codeUnit;
    hash = (hash * 0x01000193) & mask;
  }
  return hash;
}

int dailyAlarmId(int medicationId, String time) =>
    (_fnv('$medicationId:$time', 0x7fffffff) % dailyAlarmIdMax) + 1;

int occurrenceAlarmId(int medicationId, String dateKey, String time) =>
    occurrenceIdStart +
    _fnv('occ:$medicationId:$dateKey:$time', 0x3fffffff) %
        (occurrenceIdEnd - occurrenceIdStart + 1);

int followUpAlarmId(int medicationId, String time, String dateKey, int stage) =>
    followUpIdStart + _fnv('$medicationId:$time:$dateKey:$stage', 0x3fffffff);

int snoozeAlarmId(int medicationId, String time, String dateKey) =>
    snoozeIdStart +
    (_fnv('snooze:$medicationId:$time:$dateKey', 0x3fffffff) %
        (snoozeIdEnd - snoozeIdStart + 1));

bool isSnoozeAlarmId(int id) => id >= snoozeIdStart && id <= snoozeIdEnd;

/// IDs that reconciliation owns. Snoozes are user actions and handled apart.
bool isManagedAlarmId(int id) =>
    (id >= 1 && id <= dailyAlarmIdMax) ||
    (id >= occurrenceIdStart && id <= occurrenceIdEnd) ||
    id == windowEndAlarmId ||
    (id >= followUpIdStart && id <= followUpIdEnd);

String civilDateKey(DateTime day) => '${day.year.toString().padLeft(4, '0')}-'
    '${day.month.toString().padLeft(2, '0')}-'
    '${day.day.toString().padLeft(2, '0')}';

/// One medication as the planner needs it. `timesOn` receives a local civil
/// date and is the single source of schedule truth (it comes from
/// `ScheduleHistory`, never reimplemented here or in Kotlin).
class AlarmMedication {
  const AlarmMedication({
    required this.id,
    required this.name,
    required this.amount,
    required this.timesOn,
    this.dailyTimes = const [],
    this.occurrenceAt,
    this.silent = false,
  });

  final int id;
  final String name;
  final String amount;
  final List<String> Function(DateTime day) timesOn;
  final DateTime? Function(DateTime day, String time)? occurrenceAt;

  /// Set when the schedule is daily with no end date and no future change:
  /// one repeating alarm per time survives even if the app is never opened.
  final List<String> dailyTimes;

  /// As-needed use: no alarms at all.
  final bool silent;

  bool get repeatsDaily => dailyTimes.isNotEmpty;
}

enum AlarmKind { daily, occurrence, followUp, windowEnd }

class PlannedAlarm {
  PlannedAlarm({
    required this.id,
    required this.kind,
    required this.at,
    required this.title,
    required this.body,
    required this.payload,
  });

  final int id;
  final AlarmKind kind;
  final tz.TZDateTime at;
  final String title;
  final String body;
  final Map<String, Object?> payload;

  /// Stored with the alarm; reconciliation compares it to skip unchanged
  /// alarms. It never contains the medication name.
  late final String payloadJson = jsonEncode(payload);
}

class AlarmPlan {
  AlarmPlan({
    required this.alarms,
    required this.windowDays,
    required this.droppedMain,
    required this.droppedFollowUps,
    required this.coveredUntil,
  });

  final List<PlannedAlarm> alarms;

  /// Days covered by one-shot alarms (non-daily schedules and follow-ups).
  final int windowDays;

  /// Main alarms that did not fit: the interface must warn about them.
  final int droppedMain;
  final int droppedFollowUps;

  /// First day not covered by one-shot alarms, when there are any.
  final DateTime? coveredUntil;

  bool get complete => droppedMain == 0;
}

class _Occurrence {
  _Occurrence(this.medication, this.time, this.dateKey, this.at);
  final AlarmMedication medication;
  final String time;
  final String dateKey;
  final tz.TZDateTime at;
}

tz.TZDateTime _at(tz.Location location, DateTime day, String time) {
  final parts = time.split(':');
  return tz.TZDateTime(location, day.year, day.month, day.day,
      int.parse(parts[0]), int.parse(parts[1]));
}

/// Plans every alarm for [now]. [handled] holds `medicationId:dateKey:time`
/// keys of doses already taken or skipped.
AlarmPlan planAlarms({
  required List<AlarmMedication> medications,
  required Set<String> handled,
  required tz.TZDateTime now,
  int budget = defaultAlarmBudget,
  int windowDays = defaultWindowDays,
}) {
  final location = now.location;
  final today = DateTime(now.year, now.month, now.day);
  DateTime dayAt(int offset) =>
      DateTime(today.year, today.month, today.day + offset);
  bool isHandled(AlarmMedication m, String dateKey, String time) =>
      handled.contains('${m.id}:$dateKey:$time');

  final active = medications.where((m) => !m.silent).toList();
  final alarms = <PlannedAlarm>[];
  var used = 0;
  var droppedMain = 0;

  // 1. Repeating daily alarms: one per time, regardless of the window.
  for (final medication in active.where((m) => m.repeatsDaily)) {
    for (final time in medication.dailyTimes) {
      var first = _at(location, today, time);
      if (!first.isAfter(now) ||
          isHandled(medication, civilDateKey(today), time)) {
        first = _at(location, dayAt(1), time);
      }
      if (used >= budget) {
        droppedMain++;
        continue;
      }
      used++;
      alarms.add(PlannedAlarm(
        id: dailyAlarmId(medication.id, time),
        kind: AlarmKind.daily,
        at: first,
        title: 'Miau Remédios · Hora do remédio',
        body: '${medication.name} · ${medication.amount}',
        payload: {
          'medicationId': medication.id,
          'scheduledTime': time,
          'kind': 'daily',
          'from': civilDateKey(first),
          'tz': location.name,
        },
      ));
    }
  }

  // 2. One-shot alarms for other schedules, shrinking the window to fit.
  final oneShot = active.where((m) => !m.repeatsDaily).toList();
  List<_Occurrence> occurrencesFor(int days, {int fromOffset = 0}) {
    final result = <_Occurrence>[];
    for (var offset = fromOffset; offset < days; offset++) {
      final day = dayAt(offset);
      final dateKey = civilDateKey(day);
      for (final medication in active) {
        for (final time in medication.timesOn(day)) {
          final instant = medication.occurrenceAt?.call(day, time);
          result.add(_Occurrence(
              medication,
              time,
              dateKey,
              instant == null
                  ? _at(location, day, time)
                  : tz.TZDateTime.from(instant, location)));
        }
      }
    }
    result.sort((a, b) => a.at.compareTo(b.at));
    return result;
  }

  bool needsMain(_Occurrence o) =>
      !o.medication.repeatsDaily &&
      o.at.isAfter(now) &&
      !isHandled(o.medication, o.dateKey, o.time);

  var window = windowDays;
  // The "open the app" notice is needed only if some one-shot schedule still
  // has doses ahead (inside or beyond the window), up to a year away.
  bool hasDosesAhead(AlarmMedication m) {
    for (var offset = 0; offset <= 366; offset++) {
      if (m.timesOn(dayAt(offset)).isNotEmpty) return true;
    }
    return false;
  }

  final needsNotice = oneShot.any(hasDosesAhead);
  final noticeCost = needsNotice ? 1 : 0;
  var mains = occurrencesFor(window).where(needsMain).toList();
  while (
      window > minimumWindowDays && used + mains.length + noticeCost > budget) {
    window--;
    mains = occurrencesFor(window).where(needsMain).toList();
  }
  final room = (budget - used - noticeCost).clamp(0, budget);
  if (mains.length > room) {
    droppedMain += mains.length - room;
    mains = mains.take(room).toList();
  }
  for (final o in mains) {
    used++;
    alarms.add(PlannedAlarm(
      id: occurrenceAlarmId(o.medication.id, o.dateKey, o.time),
      kind: AlarmKind.occurrence,
      at: o.at,
      title: 'Miau Remédios · Hora do remédio',
      body: '${o.medication.name} · ${o.medication.amount}',
      payload: {
        'medicationId': o.medication.id,
        'scheduledTime': o.time,
        'dateKey': o.dateKey,
        'kind': 'occurrence',
        'tz': location.name,
      },
    ));
  }

  DateTime? coveredUntil;
  if (needsNotice) {
    coveredUntil = dayAt(window);
    final noticeDay = dayAt(window - 1);
    var at = tz.TZDateTime(
        location, noticeDay.year, noticeDay.month, noticeDay.day, 10);
    if (!at.isAfter(now)) at = now.add(const Duration(minutes: 1));
    used++;
    alarms.add(PlannedAlarm(
      id: windowEndAlarmId,
      kind: AlarmKind.windowEnd,
      at: at,
      title: 'Miau Remédios · Lembretes',
      body: 'Abra o Miau Remédios para manter os próximos lembretes agendados.',
      payload: {
        'kind': 'windowEnd',
        'until': civilDateKey(coveredUntil),
        'tz': location.name,
      },
    ));
  }

  // 3. Follow-ups (+1h, +6h, +24h) for the nearest pending doses first,
  // including yesterday's doses whose +24h reminder is still ahead.
  const stages = <({int stage, Duration delay, String title})>[
    (stage: 1, delay: Duration(hours: 1), title: 'Miau Remédios · Lembrete'),
    (
      stage: 6,
      delay: Duration(hours: 6),
      title: 'Miau Remédios · Dose pendente'
    ),
    (
      stage: 24,
      delay: Duration(hours: 24, minutes: 1),
      title: 'Miau Remédios · Você esqueceu?'
    ),
  ];
  String followUpBody(int stage, AlarmMedication m, String time) =>
      switch (stage) {
        1 =>
          'Você ainda não registrou ${m.name} (${m.amount}), previsto para $time.',
        6 =>
          'Já se passaram 6 horas do horário de ${m.name}. Você tomou essa dose?',
        _ => 'Você esqueceu de tomar ${m.name} no horário $time?',
      };
  final followUps = <PlannedAlarm>[];
  for (final o in occurrencesFor(window, fromOffset: -1)) {
    if (isHandled(o.medication, o.dateKey, o.time)) continue;
    for (final s in stages) {
      final at = o.at.add(s.delay);
      if (!at.isAfter(now)) continue;
      followUps.add(PlannedAlarm(
        id: followUpAlarmId(o.medication.id, o.time, o.dateKey, s.stage),
        kind: AlarmKind.followUp,
        at: at,
        title: s.title,
        body: followUpBody(s.stage, o.medication, o.time),
        payload: {
          'medicationId': o.medication.id,
          'scheduledTime': o.time,
          'dateKey': o.dateKey,
          'kind': 'followUp',
          'stage': s.stage,
          'tz': location.name,
        },
      ));
    }
  }
  followUps.sort((a, b) => a.at.compareTo(b.at));
  final followRoom = (budget - used).clamp(0, budget);
  final droppedFollowUps =
      followUps.length > followRoom ? followUps.length - followRoom : 0;
  alarms.addAll(followUps.take(followRoom));

  return AlarmPlan(
    alarms: alarms,
    windowDays: window,
    droppedMain: droppedMain,
    droppedFollowUps: droppedFollowUps,
    coveredUntil: coveredUntil,
  );
}
