/// Reminder preferences and exact daily interval suggestions.
library;

enum ReminderMode {
  miau('Som Miau'),
  alarm('Alarme'),
  both('Miau + alarme'),
  silent('Apenas notificação');

  const ReminderMode(this.label);
  final String label;

  bool get isLoud => this == alarm || this == both;

  static ReminderMode fromStorage(Object? value) => values.firstWhere(
        (mode) => mode.name == value,
        orElse: () => miau,
      );
}

/// Isolated notification payload. It contains no medication or occurrence IDs.
class ReminderTestRequest {
  const ReminderTestRequest(this.mode);
  static const notificationId = 0;
  final ReminderMode mode;

  Map<String, Object> toJson() => {
        'kind': 'test',
        'reminderMode': mode.name,
      };

  static ReminderTestRequest? tryParse(int? id, Map<String, dynamic> data) {
    if (id != notificationId ||
        data['kind'] != 'test' ||
        data.containsKey('medicationId') ||
        data.containsKey('scheduledTime') ||
        data.containsKey('dateKey')) {
      return null;
    }
    for (final mode in ReminderMode.values) {
      if (mode.name == data['reminderMode']) return ReminderTestRequest(mode);
    }
    return null;
  }
}

enum SnoozeFailureKind { notPending, permission, scheduling }

class SnoozeFailure implements Exception {
  const SnoozeFailure(this.kind);

  final SnoozeFailureKind kind;

  String get message => switch (kind) {
        SnoozeFailureKind.notPending =>
          'Esta dose não está mais pendente. Desligue o alarme.',
        SnoozeFailureKind.permission =>
          'Autorize notificações e alarmes exatos nos ajustes ou desligue o alarme.',
        SnoozeFailureKind.scheduling =>
          'O lembrete não foi reagendado. Tente novamente ou desligue o alarme.',
      };

  @override
  String toString() => message;
}

class IntervalSuggestion {
  const IntervalSuggestion(this.minutes, this.duringSleep);
  final List<int> minutes;
  final int duringSleep;
}

/// The current agenda repeats civil-time slots every day. Only intervals
/// dividing 24 hours can be represented without silently changing spacing.
/// No prescription or medication-specific assumptions are made.
IntervalSuggestion? suggestDailyInterval({
  required int intervalMinutes,
  required int wakeMinute,
  required int sleepMinute,
}) {
  const day = 1440;
  if (intervalMinutes < 1 ||
      intervalMinutes > day ||
      day % intervalMinutes != 0 ||
      wakeMinute < 0 ||
      wakeMinute >= day ||
      sleepMinute < 0 ||
      sleepMinute >= day ||
      wakeMinute == sleepMinute) {
    return null;
  }
  bool awake(int minute) => wakeMinute < sleepMinute
      ? minute >= wakeMinute && minute < sleepMinute
      : minute >= wakeMinute || minute < sleepMinute;
  IntervalSuggestion? best;
  for (var offset = 0; offset < intervalMinutes; offset++) {
    final times = [
      for (var i = 0; i < day ~/ intervalMinutes; i++)
        (wakeMinute + offset + i * intervalMinutes) % day,
    ]..sort();
    final count = times.where((minute) => !awake(minute)).length;
    if (best == null || count < best.duringSleep) {
      best = IntervalSuggestion(List.unmodifiable(times), count);
      if (count == 0) break;
    }
  }
  return best;
}

class ContinuousIntervalSuggestion {
  const ContinuousIntervalSuggestion(
      this.intervalMinutes, this.anchor, this.preview, this.duringSleep);
  final int intervalMinutes;
  final DateTime anchor;
  final List<DateTime> preview;
  final int duringSleep;
}

/// Score possible first doses over seven days, never shift later doses.
ContinuousIntervalSuggestion? suggestContinuousInterval({
  required int intervalMinutes,
  required int wakeMinute,
  required int sleepMinute,
  required DateTime notBefore,
  DateTime? treatmentEndExclusive,
}) {
  if (intervalMinutes < 1 ||
      intervalMinutes > 10080 ||
      wakeMinute < 0 ||
      wakeMinute >= 1440 ||
      sleepMinute < 0 ||
      sleepMinute >= 1440 ||
      wakeMinute == sleepMinute) {
    return null;
  }
  // Round up, never backwards; a future midnight is a valid first dose.
  final remainder = notBefore.millisecondsSinceEpoch % 60000;
  final start = remainder == 0 && notBefore.microsecond == 0
      ? notBefore
      : notBefore.add(Duration(
          microseconds: 60000000 - remainder * 1000 - notBefore.microsecond));
  final horizon = start.add(const Duration(days: 7));
  final end =
      treatmentEndExclusive != null && treatmentEndExclusive.isBefore(horizon)
          ? treatmentEndExclusive
          : horizon;
  if (!start.isBefore(end)) return null;
  final step = Duration(minutes: intervalMinutes);
  bool awake(DateTime at) {
    final minute = at.hour * 60 + at.minute;
    return wakeMinute < sleepMinute
        ? minute >= wakeMinute && minute < sleepMinute
        : minute >= wakeMinute || minute < sleepMinute;
  }

  ContinuousIntervalSuggestion? best;
  // Compare only candidates with the same number of valid occurrences.
  // Delaying the first dose must not win by silently omitting a dose.
  final elapsed = end.difference(start).inMicroseconds;
  final count = (elapsed + step.inMicroseconds - 1) ~/ step.inMicroseconds;
  final offsets = intervalMinutes < 1440 ? intervalMinutes : 1440;
  for (var offset = 0; offset < offsets; offset++) {
    final anchor = start.add(Duration(minutes: offset));
    if (!anchor.add(step * (count - 1)).isBefore(end)) break;
    final preview = [for (var i = 0; i < count; i++) anchor.add(step * i)];
    final sleeping = preview.where((at) => !awake(at)).length;
    if (best == null || sleeping < best.duringSleep) {
      best = ContinuousIntervalSuggestion(
          intervalMinutes, anchor, preview, sleeping);
      if (sleeping == 0) break;
    }
  }
  return best;
}
