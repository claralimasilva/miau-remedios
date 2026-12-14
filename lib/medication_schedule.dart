/// Calendar rules are user-entered, never inferred from medication type.
/// Date arithmetic uses civil dates rather than elapsed hours across DST.
enum MedicationFrequency { daily, weekdays, interval, cycle, monthly, asNeeded }

class MedicationSchedule {
  MedicationSchedule({
    required this.frequency,
    required DateTime start,
    Iterable<int> weekdays = const [],
    this.intervalDays = 1,
    this.activeDays = 1,
    this.pauseDays = 0,
  })  : start = _civil(start),
        weekdays = Set.unmodifiable(weekdays) {
    if (this.weekdays.any((day) => day < 1 || day > 7) ||
        (frequency == MedicationFrequency.weekdays && this.weekdays.isEmpty) ||
        intervalDays < 1 ||
        activeDays < 1 ||
        pauseDays < 0) {
      throw ArgumentError('Frequência inválida.');
    }
  }

  final MedicationFrequency frequency;
  final DateTime start;
  final Set<int> weekdays;
  final int intervalDays;
  final int activeDays;
  final int pauseDays;

  static DateTime _civil(DateTime day) =>
      DateTime.utc(day.year, day.month, day.day);

  bool occursOn(DateTime day) {
    final date = _civil(day);
    final elapsed = date.difference(start).inDays;
    if (elapsed < 0) return false;
    switch (frequency) {
      case MedicationFrequency.daily:
        return true;
      case MedicationFrequency.weekdays:
        return weekdays.contains(date.weekday);
      case MedicationFrequency.interval:
        return elapsed % intervalDays == 0;
      case MedicationFrequency.cycle:
        return elapsed % (activeDays + pauseDays) < activeDays;
      case MedicationFrequency.monthly:
        final lastDay = DateTime.utc(date.year, date.month + 1, 0).day;
        final target = start.day > lastDay ? lastDay : start.day;
        return date.day == target;
      case MedicationFrequency.asNeeded:
        return false;
    }
  }

  /// Counts scheduled occurrences only; as-needed usage is never inferred.
  int scheduledDays(DateTime from, DateTime through) {
    final end = _civil(through);
    var total = 0;
    for (var day = _civil(from);
        !day.isAfter(end);
        day = day.add(const Duration(days: 1))) {
      if (occursOn(day)) total++;
    }
    return total;
  }

  Map<String, dynamic> toJson() => {
        'frequency': frequency.name,
        'start': start.toIso8601String(),
        'weekdays': weekdays.toList()..sort(),
        'intervalDays': intervalDays,
        'activeDays': activeDays,
        'pauseDays': pauseDays,
      };

  factory MedicationSchedule.fromJson(Map<String, dynamic> json) =>
      MedicationSchedule(
        frequency:
            MedicationFrequency.values.byName(json['frequency'] as String),
        start: DateTime.parse(json['start'] as String),
        weekdays: (json['weekdays'] as List).cast<int>(),
        intervalDays: json['intervalDays'] as int,
        activeDays: json['activeDays'] as int,
        pauseDays: json['pauseDays'] as int,
      );
}
