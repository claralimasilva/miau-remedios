import 'medication_schedule.dart';
import 'miau_travel_handoff.dart';

/// Read-only period from the untrusted local transfer. The envelope contains
/// only civil dates, not IDs, destination, number of travelers or health data.
final class MedicationPackingPeriod {
  MedicationPackingPeriod._(this.start, this.end);
  factory MedicationPackingPeriod.decode(String raw) {
    final handoff = TravelHandoff.decode(raw, TravelHandoffAction.remedios);
    return MedicationPackingPeriod._(
      TravelHandoff.date(handoff.fields['start']!)!,
      TravelHandoff.date(handoff.fields['end']!)!,
    );
  }

  final DateTime start;
  final DateTime end;
  int get days => end.difference(start).inDays + 1;
}

/// Minimal view of one existing local treatment. This cannot create or
/// mutate a medication, stock, alarm, prescription or dose occurrence.
final class PackingTreatment {
  const PackingTreatment({
    required this.id,
    required this.name,
    required this.schedules,
  });

  final int id;
  final String name;
  final ScheduleHistory schedules;
}

final class TravelMedicationItem {
  const TravelMedicationItem({
    required this.id,
    required this.name,
    required this.activeDays,
    required this.pauseDaysWithPills,
    required this.wallClockSlots,
    required this.hasContinuousInterval,
    required this.hasAsNeeded,
    required this.invalidTimes,
  });

  final int id;
  final String name;
  final int activeDays;
  final int pauseDaysWithPills;

  /// Number of existing wall-clock schedule slots, not tablets, milliliters
  /// or an instruction to take anything. Null whenever the calculation
  /// would imply a time zone or an incomplete schedule.
  final int? wallClockSlots;
  final bool hasContinuousInterval;
  final bool hasAsNeeded;
  final bool invalidTimes;
}

final class TravelMedicationPlan {
  static const maxTreatments = 1000;
  static final _time = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');

  /// Projects the source treatment's already-recorded versions for each
  /// civil date. No historical doses (including as-needed consumption),
  /// medication amount, stock, traveler count or automatic recommendations.
  static List<TravelMedicationItem> build(
    MedicationPackingPeriod period,
    Iterable<PackingTreatment> treatments,
  ) {
    final result = <TravelMedicationItem>[];
    final identities = <int>{};
    for (final treatment in treatments) {
      if (identities.length >= maxTreatments || !identities.add(treatment.id)) {
        throw const FormatException(
          'Lista de tratamentos inválida ou extensa.',
        );
      }
      var activeDays = 0;
      var pauseDays = 0;
      var slots = 0;
      var continuous = false;
      var asNeeded = false;
      var invalidTimes = false;
      for (var day = period.start;
          !day.isAfter(period.end);
          day = day.add(const Duration(days: 1))) {
        final version = treatment.schedules.versionOn(day);
        if (version == null) continue;
        final schedule = version.schedule;
        if (day.isBefore(schedule.start) ||
            (schedule.end != null && day.isAfter(schedule.end!))) {
          continue;
        }
        if (schedule.isAsNeeded) {
          asNeeded = true;
          continue;
        }
        final kind = schedule.dayKind(day);
        if (kind == ScheduleDay.active) {
          activeDays++;
        } else if (kind == ScheduleDay.pauseWithPills) {
          pauseDays++;
        } else {
          continue;
        }
        if (version.isContinuous) {
          // The travel payload has no destination/fuso. Do not infer instants,
          // call the alarm planner, or produce an approximate dosage.
          continuous = true;
          continue;
        }
        final times = version.times;
        if (times.isEmpty ||
            times.length > 1440 ||
            times.any((value) => !_time.hasMatch(value)) ||
            times.toSet().length != times.length) {
          invalidTimes = true;
          continue;
        }
        slots += times.length;
      }
      if (activeDays == 0 && pauseDays == 0 && !asNeeded) continue;
      result.add(
        TravelMedicationItem(
          id: treatment.id,
          name: treatment.name,
          activeDays: activeDays,
          pauseDaysWithPills: pauseDays,
          wallClockSlots: continuous || invalidTimes || asNeeded ? null : slots,
          hasContinuousInterval: continuous,
          hasAsNeeded: asNeeded,
          invalidTimes: invalidTimes,
        ),
      );
    }
    return List.unmodifiable(result);
  }
}
