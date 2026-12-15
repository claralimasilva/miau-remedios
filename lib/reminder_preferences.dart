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
