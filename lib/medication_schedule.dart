/// Calendar rules are user-entered, never inferred from medication type.
/// Date arithmetic uses civil dates rather than elapsed hours across DST.
library;

import 'package:timezone/timezone.dart' as tz;

enum MedicationFrequency { daily, weekdays, interval, cycle, monthly, asNeeded }

/// What a civil day means for a schedule.
enum ScheduleDay {
  /// Outside start/end, or not a day of this schedule.
  none,

  /// A prescribed day: reminders and adherence.
  active,

  /// Cycle pause with pills (e.g. placebo): reminders, no adherence.
  pauseWithPills,

  /// Cycle pause without pills: nothing.
  pause,
}

DateTime civilDay(DateTime day) => DateTime.utc(day.year, day.month, day.day);

/// Days between two civil dates, immune to DST and local offsets.
int civilDaysBetween(DateTime from, DateTime to) =>
    civilDay(to).difference(civilDay(from)).inDays;

class MedicationSchedule {
  MedicationSchedule({
    required this.frequency,
    required DateTime start,
    DateTime? end,
    Iterable<int> weekdays = const [],
    this.intervalDays = 1,
    this.activeDays = 1,
    this.pauseDays = 0,
    this.pillsDuringPause = false,
  })  : start = civilDay(start),
        end = end == null ? null : civilDay(end),
        weekdays = Set.unmodifiable(weekdays) {
    if (this.weekdays.any((day) => day < 1 || day > 7) ||
        (frequency == MedicationFrequency.weekdays && this.weekdays.isEmpty) ||
        intervalDays < 1 ||
        activeDays < 1 ||
        pauseDays < 0 ||
        (this.end != null && this.end!.isBefore(this.start))) {
      throw ArgumentError('Frequência inválida.');
    }
  }

  /// Every day from [start], as all medications were before frequencies.
  factory MedicationSchedule.daily(DateTime start) =>
      MedicationSchedule(frequency: MedicationFrequency.daily, start: start);

  final MedicationFrequency frequency;
  final DateTime start;

  /// Last day included, when the treatment has an end date.
  final DateTime? end;
  final Set<int> weekdays;
  final int intervalDays;
  final int activeDays;
  final int pauseDays;
  final bool pillsDuringPause;

  bool get isAsNeeded => frequency == MedicationFrequency.asNeeded;
  bool get isDaily => frequency == MedicationFrequency.daily;
  int get cycleLength => activeDays + pauseDays;

  ScheduleDay dayKind(DateTime day) {
    final date = civilDay(day);
    final elapsed = date.difference(start).inDays;
    if (elapsed < 0 || (end != null && date.isAfter(end!))) {
      return ScheduleDay.none;
    }
    switch (frequency) {
      case MedicationFrequency.daily:
        return ScheduleDay.active;
      case MedicationFrequency.weekdays:
        return weekdays.contains(date.weekday)
            ? ScheduleDay.active
            : ScheduleDay.none;
      case MedicationFrequency.interval:
        return elapsed % intervalDays == 0
            ? ScheduleDay.active
            : ScheduleDay.none;
      case MedicationFrequency.cycle:
        if (elapsed % cycleLength < activeDays) return ScheduleDay.active;
        return pillsDuringPause
            ? ScheduleDay.pauseWithPills
            : ScheduleDay.pause;
      case MedicationFrequency.monthly:
        final lastDay = DateTime.utc(date.year, date.month + 1, 0).day;
        final target = start.day > lastDay ? lastDay : start.day;
        return date.day == target ? ScheduleDay.active : ScheduleDay.none;
      case MedicationFrequency.asNeeded:
        return ScheduleDay.none;
    }
  }

  /// Days with a reminder (active days and pause days with pills).
  bool occursOn(DateTime day) {
    final kind = dayKind(day);
    return kind == ScheduleDay.active || kind == ScheduleDay.pauseWithPills;
  }

  /// Days that count for adherence and missed doses. Pauses never do.
  bool countsOn(DateTime day) => dayKind(day) == ScheduleDay.active;

  /// 1-based day within the cycle, or null outside a cycle schedule.
  int? cycleDay(DateTime day) {
    if (frequency != MedicationFrequency.cycle) return null;
    final elapsed = civilDaysBetween(start, day);
    if (elapsed < 0) return null;
    return elapsed % cycleLength + 1;
  }

  /// Start of the next cycle strictly after [day], within the end date.
  DateTime? nextCycleStart(DateTime day) {
    if (frequency != MedicationFrequency.cycle) return null;
    final elapsed = civilDaysBetween(start, day);
    final next = elapsed < 0
        ? start
        : start.add(Duration(days: (elapsed ~/ cycleLength + 1) * cycleLength));
    if (end != null && next.isAfter(end!)) return null;
    return next;
  }

  /// Counts scheduled occurrences only; as-needed usage is never inferred.
  int scheduledDays(DateTime from, DateTime through) {
    final end = civilDay(through);
    var total = 0;
    for (var day = civilDay(from);
        !day.isAfter(end);
        day = day.add(const Duration(days: 1))) {
      if (countsOn(day)) total++;
    }
    return total;
  }

  /// Next days with reminders, from [from] inclusive, up to [limit] days or
  /// [maxDays] of search (a sparse schedule may have few in that range).
  List<DateTime> nextDays(DateTime from, {int limit = 5, int maxDays = 400}) {
    final result = <DateTime>[];
    var day = civilDay(from);
    for (var i = 0; i < maxDays && result.length < limit; i++) {
      if (end != null && day.isAfter(end!)) break;
      if (occursOn(day)) result.add(day);
      day = day.add(const Duration(days: 1));
    }
    return result;
  }

  /// Average reminder days per day over one full period, for stock duration.
  double get averageDaysPerDay {
    switch (frequency) {
      case MedicationFrequency.daily:
        return 1;
      case MedicationFrequency.weekdays:
        return weekdays.length / 7;
      case MedicationFrequency.interval:
        return 1 / intervalDays;
      case MedicationFrequency.cycle:
        return (pillsDuringPause ? cycleLength : activeDays) / cycleLength;
      case MedicationFrequency.monthly:
        return 12 / 365.25;
      case MedicationFrequency.asNeeded:
        return 0;
    }
  }

  bool sameRulesAs(MedicationSchedule other) =>
      frequency == other.frequency &&
      start == other.start &&
      end == other.end &&
      weekdays.length == other.weekdays.length &&
      weekdays.containsAll(other.weekdays) &&
      intervalDays == other.intervalDays &&
      activeDays == other.activeDays &&
      pauseDays == other.pauseDays &&
      pillsDuringPause == other.pillsDuringPause;

  MedicationSchedule copyWith({DateTime? start, DateTime? end}) =>
      MedicationSchedule(
        frequency: frequency,
        start: start ?? this.start,
        end: end ?? this.end,
        weekdays: weekdays,
        intervalDays: intervalDays,
        activeDays: activeDays,
        pauseDays: pauseDays,
        pillsDuringPause: pillsDuringPause,
      );

  Map<String, dynamic> toJson() => {
        'frequency': frequency.name,
        'start': start.toIso8601String(),
        if (end != null) 'end': end!.toIso8601String(),
        'weekdays': weekdays.toList()..sort(),
        'intervalDays': intervalDays,
        'activeDays': activeDays,
        'pauseDays': pauseDays,
        'pillsDuringPause': pillsDuringPause,
      };

  factory MedicationSchedule.fromJson(Map<String, dynamic> json) =>
      MedicationSchedule(
        frequency:
            MedicationFrequency.values.byName(json['frequency'] as String),
        start: DateTime.parse(json['start'] as String),
        end: json['end'] == null ? null : DateTime.parse(json['end'] as String),
        weekdays: ((json['weekdays'] as List?) ?? const []).cast<int>(),
        intervalDays: json['intervalDays'] as int? ?? 1,
        activeDays: json['activeDays'] as int? ?? 1,
        pauseDays: json['pauseDays'] as int? ?? 0,
        pillsDuringPause: json['pillsDuringPause'] as bool? ?? false,
      );
}

/// Schedule in force from [effectiveFrom] until the next version. Editing a
/// schedule appends a version, so past days keep the rules they had.
class ScheduleVersion {
  ScheduleVersion({
    required DateTime effectiveFrom,
    required this.schedule,
    required List<String> times,
    this.intervalMinutes,
    DateTime? intervalAnchor,
  })  : intervalAnchor = intervalAnchor?.toUtc(),
        effectiveFrom = civilDay(effectiveFrom),
        times = List.unmodifiable(times) {
    if ((intervalMinutes == null) != (this.intervalAnchor == null) ||
        (intervalMinutes != null &&
            (intervalMinutes! < 1 ||
                intervalMinutes! > 10080 ||
                !schedule.isDaily))) {
      throw ArgumentError('Intervalo contínuo inválido.');
    }
  }

  /// Medications saved before frequencies existed were daily since always.
  static final legacyStart = DateTime.utc(2000);

  final DateTime effectiveFrom;
  final MedicationSchedule schedule;
  final List<String> times;
  final int? intervalMinutes;
  final DateTime? intervalAnchor;

  bool get isContinuous => intervalMinutes != null;

  /// The anchor is an instant, not a daily clock slot. The next dose never
  /// resets at midnight, and the prescribed duration is preserved.
  List<DateTime> occurrencesOn(DateTime day, {tz.Location? location}) {
    if (!isContinuous || !schedule.occursOn(day)) return const [];
    final start = (location == null
            ? DateTime(day.year, day.month, day.day)
            : tz.TZDateTime(location, day.year, day.month, day.day))
        .toUtc();
    final end = (location == null
            ? DateTime(day.year, day.month, day.day + 1)
            : tz.TZDateTime(location, day.year, day.month, day.day + 1))
        .toUtc();
    final anchor = intervalAnchor!;
    final interval = Duration(minutes: intervalMinutes!);
    final elapsed = start.difference(anchor).inMicroseconds;
    final step = interval.inMicroseconds;
    final index = elapsed <= 0 ? 0 : (elapsed + step - 1) ~/ step;
    final result = <DateTime>[];
    for (var at = anchor.add(interval * index);
        at.isBefore(end);
        at = at.add(interval)) {
      result.add(
          location == null ? at.toLocal() : tz.TZDateTime.from(at, location));
    }
    return result;
  }

  List<String> timesOn(DateTime day) => isContinuous
      ? occurrencesOn(day)
          .map((at) =>
              '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}')
          .toSet()
          .toList()
      : times;

  Map<String, dynamic> toJson() => {
        'effectiveFrom': effectiveFrom.toIso8601String(),
        'schedule': schedule.toJson(),
        'times': times,
        if (isContinuous) 'intervalMinutes': intervalMinutes,
        if (isContinuous) 'intervalAnchor': intervalAnchor!.toIso8601String(),
      };

  factory ScheduleVersion.fromJson(Map<String, dynamic> json) =>
      ScheduleVersion(
        effectiveFrom: DateTime.parse(json['effectiveFrom'] as String),
        schedule: MedicationSchedule.fromJson(
            Map<String, dynamic>.from(json['schedule'] as Map)),
        times: (json['times'] as List).map((v) => v.toString()).toList(),
        intervalMinutes: json['intervalMinutes'] as int?,
        intervalAnchor: json['intervalAnchor'] == null
            ? null
            : DateTime.parse(json['intervalAnchor'] as String),
      );
}

/// Ordered versions; resolves which one applies to a civil day.
class ScheduleHistory {
  ScheduleHistory(Iterable<ScheduleVersion> versions)
      : versions = List.unmodifiable(versions.toList()
          ..sort((a, b) => a.effectiveFrom.compareTo(b.effectiveFrom))) {
    if (this.versions.isEmpty) throw ArgumentError('Agenda vazia.');
  }

  final List<ScheduleVersion> versions;

  /// The version in force on [day]; before the first one, none applies.
  ScheduleVersion? versionOn(DateTime day) {
    final date = civilDay(day);
    // Upper bound: select the last version effective on or before this day.
    var low = 0;
    var high = versions.length;
    while (low < high) {
      final mid = low + ((high - low) ~/ 2);
      if (versions[mid].effectiveFrom.isAfter(date)) {
        high = mid;
      } else {
        low = mid + 1;
      }
    }
    return low == 0 ? null : versions[low - 1];
  }

  /// Version shown and edited now: in force today, or the first future one.
  ScheduleVersion current(DateTime today) => versionOn(today) ?? versions.first;

  List<String> timesOn(DateTime day) {
    final version = versionOn(day);
    if (version == null || !version.schedule.occursOn(day)) return const [];
    return version.timesOn(day);
  }

  bool countsOn(DateTime day) =>
      versionOn(day)?.schedule.countsOn(day) ?? false;

  ScheduleDay dayKind(DateTime day) =>
      versionOn(day)?.schedule.dayKind(day) ?? ScheduleDay.none;

  /// True when no change is scheduled after [today] and the version in force
  /// is daily without end: one repeating alarm per time is enough.
  bool repeatsDailyFrom(DateTime today) {
    final version = versionOn(today);
    if (version == null) return false;
    final last = versions.last;
    return identical(version, last) &&
        !version.isContinuous &&
        version.schedule.isDaily &&
        version.schedule.end == null;
  }

  /// Appends [next] from [effectiveFrom]: versions starting on or after it
  /// are replaced, earlier ones are kept untouched.
  ScheduleHistory withVersion(ScheduleVersion next) => ScheduleHistory([
        ...versions.where((v) => v.effectiveFrom.isBefore(next.effectiveFrom)),
        next,
      ]);

  List<Map<String, dynamic>> toJson() =>
      versions.map((version) => version.toJson()).toList();
}
