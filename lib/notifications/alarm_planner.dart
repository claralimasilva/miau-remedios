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
// Keep free capacity for user-initiated snoozes and test alarms.
const snoozeHeadroom = 16;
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

/// Continuous occurrences use their absolute epoch milliseconds; civil slots
/// retain the existing IDs for compatibility with repeating schedules.
String doseIdentity(int medicationId, String dateKey, String time,
        [int? occurrenceUtc]) =>
    occurrenceUtc == null
        ? '$medicationId:$dateKey:$time'
        : '$medicationId:utc:$occurrenceUtc';

int occurrenceAlarmId(int medicationId, String dateKey, String time,
        {int? occurrenceUtc}) =>
    occurrenceIdStart +
    _fnv('occ:${doseIdentity(medicationId, dateKey, time, occurrenceUtc)}',
            0x3fffffff) %
        (occurrenceIdEnd - occurrenceIdStart + 1);

int followUpAlarmId(int medicationId, String time, String dateKey, int stage,
        {int? occurrenceUtc}) =>
    followUpIdStart +
    _fnv(
        occurrenceUtc == null
            ? '$medicationId:$time:$dateKey:$stage'
            : '$medicationId:utc:$occurrenceUtc:$stage',
        0x3fffffff);

int snoozeAlarmId(int medicationId, String time, String dateKey,
        {int? occurrenceUtc}) =>
    snoozeIdStart +
    (_fnv(
            occurrenceUtc == null
                ? 'snooze:$medicationId:$time:$dateKey'
                : 'snooze:$medicationId:utc:$occurrenceUtc',
            0x3fffffff) %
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
    this.continuousOn,
    this.silent = false,
  });

  final int id;
  final String name;
  final String amount;
  final List<String> Function(DateTime day) timesOn;
  final DateTime? Function(DateTime day, String time)? occurrenceAt;
  final List<DateTime>? Function(DateTime day, tz.Location location)?
      continuousOn;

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
    this.deferFirstDaily = false,
  });

  final int id;
  final AlarmKind kind;
  final tz.TZDateTime at;
  final String title;
  final String body;
  final Map<String, Object?> payload;

  /// Today still has a matching time but the dose is already resolved.
  final bool deferFirstDaily;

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
  _Occurrence(this.medication, this.time, this.dateKey, this.at,
      {this.occurrenceUtc});
  final int? occurrenceUtc;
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
  int reservedPending = 0,
}) {
  budget = (budget - reservedPending).clamp(0, defaultAlarmBudget).toInt();
  final location = now.location;
  final today = DateTime(now.year, now.month, now.day);
  DateTime dayAt(int offset) =>
      DateTime(today.year, today.month, today.day + offset);
  bool isHandled(AlarmMedication m, String dateKey, String time, [int? utc]) =>
      handled.contains(doseIdentity(m.id, dateKey, time, utc));

  final active = medications.where((m) => !m.silent).toList();
  final alarms = <PlannedAlarm>[];
  final usedIds = <int>{};
  var used = 0;
  var droppedMain = 0;

  // Per-plan cache: each medication/day is resolved once in this timezone.
  final cache = <(AlarmMedication, int), List<_Occurrence>>{};
  List<_Occurrence> dosesFor(AlarmMedication medication, int offset) =>
      cache.putIfAbsent((medication, offset), () {
        final result = <_Occurrence>[];
        final day = dayAt(offset);
        final dateKey = civilDateKey(day);
        final continuous = medication.continuousOn?.call(day, location);
        if (continuous != null) {
          for (final instant in continuous) {
            final at = tz.TZDateTime.from(instant, location);
            final time =
                '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
            result.add(_Occurrence(medication, time, dateKey, at,
                occurrenceUtc: at.millisecondsSinceEpoch));
          }
        } else {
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
        return result;
      });

  final oneShot = active.where((m) => !m.repeatsDaily).toList();
  bool hasDosesAhead(AlarmMedication m) {
    for (var offset = 0; offset <= 366; offset++) {
      if (dosesFor(m, offset).isNotEmpty) {
        return true;
      }
    }
    return false;
  }

  final needsNotice = oneShot.any(hasDosesAhead);
  final noticeCost = needsNotice && budget > 0 ? 1 : 0;

  // 1. Repeating daily alarms: one per time, regardless of the window.
  for (final medication in active.where((m) => m.repeatsDaily)) {
    for (final time in medication.dailyTimes) {
      var first = _at(location, today, time);
      final deferFirstDaily = first.isAfter(now) &&
          isHandled(medication, civilDateKey(today), time);
      if (!first.isAfter(now) || deferFirstDaily) {
        first = _at(location, dayAt(1), time);
      }
      if (used >= budget - noticeCost) {
        droppedMain++;
        continue;
      }
      final id = dailyAlarmId(medication.id, time);
      if (!usedIds.add(id)) {
        droppedMain++;
        continue;
      }
      used++;
      alarms.add(PlannedAlarm(
        id: id,
        kind: AlarmKind.daily,
        at: first,
        deferFirstDaily: deferFirstDaily,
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
  List<_Occurrence> occurrencesFor(int days, {int fromOffset = 0}) {
    final result = <_Occurrence>[];
    for (var offset = fromOffset; offset < days; offset++) {
      for (final medication in active) {
        result.addAll(dosesFor(medication, offset));
      }
    }
    result.sort((a, b) => a.at.compareTo(b.at));
    return result;
  }

  bool needsMain(_Occurrence o) =>
      !o.medication.repeatsDaily &&
      o.at.isAfter(now) &&
      !isHandled(o.medication, o.dateKey, o.time, o.occurrenceUtc);

  var window = windowDays;
  final all = occurrencesFor(window);
  final mainCounts = <String, int>{};
  final eligible = all.where(needsMain).toList();
  for (final o in eligible) {
    mainCounts.update(o.dateKey, (count) => count + 1, ifAbsent: () => 1);
  }
  var mainCount = eligible.length;
  while (window > minimumWindowDays && used + mainCount + noticeCost > budget) {
    window--;
    mainCount -= mainCounts[civilDateKey(dayAt(window))] ?? 0;
  }
  final cutoff = civilDateKey(dayAt(window));
  var mains = eligible.where((o) => o.dateKey.compareTo(cutoff) < 0).toList();
  final room = (budget - used - noticeCost).clamp(0, budget);
  tz.TZDateTime? firstUncovered = mains.length > room ? mains[room].at : null;
  if (mains.length > room) {
    droppedMain += mains.length - room;
    mains = mains.take(room).toList();
  }
  for (final o in mains) {
    final id = occurrenceAlarmId(o.medication.id, o.dateKey, o.time,
        occurrenceUtc: o.occurrenceUtc);
    if (!usedIds.add(id)) {
      droppedMain++;
      if (firstUncovered == null || o.at.isBefore(firstUncovered)) {
        firstUncovered = o.at;
      }
      continue;
    }
    used++;
    alarms.add(PlannedAlarm(
      id: id,
      kind: AlarmKind.occurrence,
      at: o.at,
      title: 'Miau Remédios · Hora do remédio',
      body: '${o.medication.name} · ${o.medication.amount}',
      payload: {
        'medicationId': o.medication.id,
        'scheduledTime': o.time,
        'dateKey': o.dateKey,
        if (o.occurrenceUtc != null) 'occurrenceUtc': o.occurrenceUtc,
        'kind': 'occurrence',
        'tz': location.name,
      },
    ));
  }

  DateTime? coveredUntil;
  if (noticeCost > 0) {
    coveredUntil = firstUncovered ?? dayAt(window);
    final noticeDay = dayAt(window - 1);
    var at = tz.TZDateTime(
        location, noticeDay.year, noticeDay.month, noticeDay.day, 10);
    if (firstUncovered != null && at.isAfter(firstUncovered)) {
      at = firstUncovered.subtract(const Duration(minutes: 5));
    }
    if (!at.isAfter(now)) at = now.add(const Duration(seconds: 1));
    used++;
    alarms.add(PlannedAlarm(
      id: windowEndAlarmId,
      kind: AlarmKind.windowEnd,
      at: at,
      title: 'Miau Remédios · Lembretes',
      body: droppedMain > 0
          ? 'Algumas doses podem ficar sem aviso. Abra o app e use um lembrete alternativo.'
          : 'Abra o Miau Remédios para manter os próximos lembretes agendados.',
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
  final followRoom = (budget - used).clamp(0, budget);
  var eligibleFollowUps = 0;
  final followUps = <PlannedAlarm>[];
  final followOccurrences = [
    ...occurrencesFor(0, fromOffset: -1),
    ...all.where((o) => o.dateKey.compareTo(cutoff) < 0),
  ];
  for (final o in followOccurrences) {
    if (isHandled(o.medication, o.dateKey, o.time, o.occurrenceUtc)) continue;
    for (final s in stages) {
      final at = o.at.add(s.delay);
      if (!at.isAfter(now)) continue;
      eligibleFollowUps++;
      if (followRoom == 0) continue;
      followUps.add(PlannedAlarm(
        id: followUpAlarmId(o.medication.id, o.time, o.dateKey, s.stage,
            occurrenceUtc: o.occurrenceUtc),
        kind: AlarmKind.followUp,
        at: at,
        title: s.title,
        body: followUpBody(s.stage, o.medication, o.time),
        payload: {
          'medicationId': o.medication.id,
          'scheduledTime': o.time,
          'dateKey': o.dateKey,
          if (o.occurrenceUtc != null) 'occurrenceUtc': o.occurrenceUtc,
          'kind': 'followUp',
          'stage': s.stage,
          'tz': location.name,
        },
      ));
    }
  }
  followUps.sort((a, b) => a.at.compareTo(b.at));
  var addedFollowUps = 0;
  for (final alarm in followUps) {
    if (addedFollowUps >= followRoom) break;
    if (!usedIds.add(alarm.id)) continue;
    alarms.add(alarm);
    addedFollowUps++;
  }
  final droppedFollowUps = eligibleFollowUps - addedFollowUps;

  return AlarmPlan(
    alarms: alarms,
    windowDays: window,
    droppedMain: droppedMain,
    droppedFollowUps: droppedFollowUps,
    coveredUntil: coveredUntil,
  );
}
