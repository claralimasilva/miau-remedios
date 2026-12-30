part of '../main.dart';

List<String> _normalizeMedicationTimes(List<String> values) {
  final unique = values
      .map((value) => value.trim())
      .where((value) => RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(value))
      .toSet()
      .toList()
    ..sort();
  if (unique.isEmpty) return ['07:00'];
  return unique;
}

enum MedicationForm {
  unspecified('Não informado', 'unidades', Icons.medication),
  tablet('Comprimido', 'comprimidos', Icons.medication),
  capsule('Cápsula', 'cápsulas', Icons.medication),
  contraceptive('Anticoncepcional', 'unidades', Icons.calendar_today),
  pen('Caneta injetável', 'aplicações', Icons.vaccines),
  injection('Injeção', 'aplicações', Icons.vaccines),
  drops('Gotas', 'mL', Icons.water_drop),
  liquid('Xarope ou solução', 'mL', Icons.water_drop),
  cream('Pomada ou creme', 'g', Icons.medical_services),
  patch('Adesivo', 'adesivos', Icons.healing),
  inhaler('Inalador', 'jatos', Icons.air),
  spray('Spray', 'jatos', Icons.air),
  suppository('Supositório ou óvulo', 'unidades', Icons.medication),
  other('Outro', 'unidades', Icons.medical_services);

  const MedicationForm(this.label, this.unit, this.icon);
  final String label;
  final String unit;
  final IconData icon;

  static MedicationForm fromStorage(Object? value) => values
      .firstWhere((form) => form.name == value, orElse: () => unspecified);
}

class Medication {
  Medication({
    required this.id,
    required this.name,
    required this.amount,
    required String time,
    List<String>? times,
    required this.note,
    this.taken = false,
    this.takenDate,
    this.stockRemaining,
    this.stockUnit = 'unidades',
    this.stockAlertAt = 5.0,
    this.unitsPerDose = 1.0,
    this.form = MedicationForm.unspecified,
    this.reminderMode = ReminderMode.miau,
    String? catalogPresentationId,
    ScheduleHistory? schedules,
  })  : catalogPresentationId = findCatalogSelection(catalogPresentationId,
                name: name, formName: form.name)
            ?.presentation
            .id,
        schedules = schedules ??
            ScheduleHistory([
              ScheduleVersion(
                effectiveFrom: ScheduleVersion.legacyStart,
                schedule: MedicationSchedule.daily(ScheduleVersion.legacyStart),
                times: _normalizeMedicationTimes(times ?? [time]),
              ),
            ]);

  final int id;
  final String name;
  final String amount;

  /// Every schedule version. Medications saved before frequencies existed
  /// become a single daily version with their times, so nothing is lost.
  final ScheduleHistory schedules;

  /// Version in force today (or the first one, if it starts later).
  ScheduleVersion get currentVersion => schedules.current(DateTime.now());
  MedicationSchedule get schedule => currentVersion.schedule;
  bool get isAsNeeded => schedule.isAsNeeded;
  bool get isContinuous => currentVersion.isContinuous;

  /// Time slots of the current version, stored as HH:mm. `time` preserves
  /// compatibility with older project code and saved medication records.
  List<String> get times => currentVersion.times;
  String get time => times.first;

  /// Slots with a reminder on [day] (local civil date), per the version
  /// that was in force on that day.
  List<String> timesOn(DateTime day) =>
      slotsOn(day).map((slot) => slot.time).toList();

  /// Civil schedules keep a wall-clock identity. Continuous schedules retain
  /// every instant, including two identical clock labels during a DST fold.
  List<({String time, int? occurrenceUtc})> slotsOn(DateTime day) {
    final version = schedules.versionOn(day);
    if (version == null || !version.schedule.occursOn(day)) return [];
    if (!version.isContinuous) {
      return [
        for (final time in version.times) (time: time, occurrenceUtc: null)
      ];
    }
    return [
      for (final at in version.occurrencesOn(day, location: localAlarmLocation))
        (
          time: formatTimeOfDay(TimeOfDay.fromDateTime(at)),
          occurrenceUtc: at.millisecondsSinceEpoch
        ),
    ];
  }

  bool hasOccurrence(String dateKey, String time, int? occurrenceUtc) {
    final day = DateTime.tryParse(dateKey);
    if (day == null) return false;
    if (occurrenceUtc == null) {
      return slotsOn(day).any((s) => s.time == time && s.occurrenceUtc == null);
    }
    final local = tz.TZDateTime.fromMillisecondsSinceEpoch(
        localAlarmLocation, occurrenceUtc);
    return slotsOn(local).any((s) => s.occurrenceUtc == occurrenceUtc);
  }

  /// Slots of [day] that count for adherence; pauses and as-needed never do.
  List<String> countedTimesOn(DateTime day) =>
      schedules.countsOn(day) ? timesOn(day) : const [];
  final String note;
  bool taken;
  String? takenDate;
  double? stockRemaining;
  final String stockUnit;
  final double stockAlertAt;
  final double unitsPerDose;
  final MedicationForm form;
  final ReminderMode reminderMode;
  final String? catalogPresentationId;
  CatalogSelection? get catalogSelection =>
      findCatalogSelection(catalogPresentationId,
          name: name, formName: form.name);

  bool get needsRestock =>
      stockRemaining != null && stockRemaining! <= stockAlertAt;

  String get stockLabel => stockRemaining == null
      ? 'Estoque não cadastrado'
      : '${formatQuantity(stockRemaining!)} $stockUnit';

  double? get estimatedStockDays {
    if (stockRemaining == null || isAsNeeded) return null;
    final dailyUse = unitsPerDose *
        (isContinuous
            ? 1440 / currentVersion.intervalMinutes!
            : times.length * schedule.averageDaysPerDay);
    if (dailyUse <= 0) return null;
    return stockRemaining! / dailyUse;
  }

  String get stockForecastLabel {
    final days = estimatedStockDays;
    if (days == null) return '';
    if (days < 1) return 'menos de 1 dia';
    return 'aprox. ${days.floor()} dia(s)';
  }

  /// What the alarm planner needs. The planner never computes schedules.
  AlarmMedication toAlarmMedication(DateTime today) {
    return AlarmMedication(
      id: id,
      name: name,
      amount: amount,
      timesOn: timesOn,
      continuousOn: (day, location) {
        final version = schedules.versionOn(day);
        if (version == null || !version.isContinuous) return null;
        return version.occurrencesOn(day, location: location);
      },
      dailyTimes: schedules.repeatsDailyFrom(today)
          ? schedules.versionOn(today)!.times
          : const [],
    );
  }

  /// Same medication with another schedule history (edits keep the rest).
  Medication withSchedules(ScheduleHistory next) => Medication(
        id: id,
        name: name,
        amount: amount,
        time: next.current(DateTime.now()).times.first,
        note: note,
        taken: taken,
        takenDate: takenDate,
        stockRemaining: stockRemaining,
        stockUnit: stockUnit,
        stockAlertAt: stockAlertAt,
        unitsPerDose: unitsPerDose,
        form: form,
        reminderMode: reminderMode,
        catalogPresentationId: catalogPresentationId,
        schedules: next,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'amount': amount,
        'time': time,
        'times': times,
        'note': note,
        'taken': taken,
        'takenDate': takenDate,
        'stockRemaining': stockRemaining,
        'stockUnit': stockUnit,
        'stockAlertAt': stockAlertAt,
        'unitsPerDose': unitsPerDose,
        'form': form.name,
        'reminderMode': reminderMode.name,
        if (catalogPresentationId != null)
          'catalogPresentationId': catalogPresentationId,
        'schedules': schedules.toJson(),
      };

  factory Medication.fromJson(Map<String, dynamic> json,
          {bool strictSchedules = false}) =>
      Medication(
        id: json['id'],
        name: json['name'],
        amount: json['amount'],
        time:
            json['time'] ?? ((json['times'] as List?)?.firstOrNull ?? '07:00'),
        times:
            (json['times'] as List?)?.map((value) => value.toString()).toList(),
        note: json['note'] ?? '',
        taken: json['taken'] ?? false,
        takenDate: json['takenDate'] as String?,
        stockRemaining: (json['stockRemaining'] as num?)?.toDouble(),
        stockUnit: json['stockUnit'] ?? 'unidades',
        stockAlertAt: (json['stockAlertAt'] as num?)?.toDouble() ?? 5.0,
        unitsPerDose: (json['unitsPerDose'] as num?)?.toDouble() ?? 1.0,
        form: MedicationForm.fromStorage(json['form']),
        reminderMode: ReminderMode.fromStorage(json['reminderMode']),
        catalogPresentationId: json['catalogPresentationId'] is String
            ? json['catalogPresentationId'] as String
            : null,
        schedules: _schedulesFromJson(json['schedules'],
            strict: strictSchedules && json.containsKey('schedules')),
      );

  /// Invalid or missing schedules fall back to the legacy daily schedule
  /// built from `times`, so an unexpected file never hides a medication.
  static ScheduleHistory? _schedulesFromJson(Object? raw,
      {bool strict = false}) {
    if (raw is! List || raw.isEmpty) {
      if (strict) throw const FormatException('Agenda inválida no backup.');
      return null;
    }
    try {
      return ScheduleHistory(raw.map((entry) =>
          ScheduleVersion.fromJson(Map<String, dynamic>.from(entry as Map))));
    } catch (_) {
      if (strict) throw const FormatException('Agenda inválida no backup.');
      debugPrint('Agenda salva inválida; usando horários diários.');
      return null;
    }
  }
}

class DoseRecord {
  DoseRecord({
    required this.medicationId,
    required this.medicationName,
    required this.amount,
    required this.scheduledTime,
    required this.dateKey,
    this.takenAt,
    this.occurrenceUtc,
    this.coinsAwarded = false,
    this.stockConsumed = 0,
    this.status = 'taken',
    this.isAdHoc = false,
    this.adHocId,
    this.reason,
    this.note,
    this.doseValue,
    this.doseUnit,
  });

  final int medicationId;
  final String medicationName;
  final String amount;
  final String scheduledTime;
  final String dateKey;
  final DateTime? takenAt;
  final int? occurrenceUtc;
  final bool isAdHoc;
  final String? adHocId;
  final String? reason;
  final String? note;
  final double? doseValue;
  final String? doseUnit;
  String get identity =>
      isAdHoc && adHocId != null && adHocId!.trim().isNotEmpty
          ? 'adhoc:${adHocId!.trim()}'
          : doseIdentity(medicationId, dateKey, scheduledTime, occurrenceUtc);
  final bool coinsAwarded;
  final double stockConsumed;
  final String status;

  Map<String, dynamic> toJson() => {
        'medicationId': medicationId,
        'medicationName': medicationName,
        'amount': amount,
        'scheduledTime': scheduledTime,
        'dateKey': dateKey,
        'takenAt': takenAt?.toIso8601String(),
        if (occurrenceUtc != null) 'occurrenceUtc': occurrenceUtc,
        'coinsAwarded': coinsAwarded,
        'stockConsumed': stockConsumed,
        'status': status,
        if (isAdHoc) 'isAdHoc': true,
        if (adHocId != null && adHocId!.trim().isNotEmpty)
          'adHocId': adHocId!.trim(),
        if (reason != null && reason!.trim().isNotEmpty)
          'reason': reason!.trim(),
        if (note != null && note!.trim().isNotEmpty) 'note': note!.trim(),
        if (doseValue != null) 'doseValue': doseValue,
        if (doseUnit != null && doseUnit!.trim().isNotEmpty)
          'doseUnit': doseUnit!.trim(),
      };

  factory DoseRecord.fromJson(Map<String, dynamic> json) => DoseRecord(
        medicationId: json['medicationId'] as int,
        medicationName: json['medicationName'] as String? ?? 'Medicamento',
        amount: json['amount'] as String? ?? '',
        scheduledTime: json['scheduledTime'] as String? ?? '--:--',
        dateKey: json['dateKey'] as String,
        takenAt: json['takenAt'] == null
            ? null
            : DateTime.tryParse(json['takenAt'] as String),
        occurrenceUtc: json['occurrenceUtc'] as int?,
        coinsAwarded: json['coinsAwarded'] as bool? ?? false,
        stockConsumed: (json['stockConsumed'] as num?)?.toDouble() ?? 0,
        status: json['status'] as String? ?? 'taken',
        isAdHoc: json['isAdHoc'] as bool? ?? false,
        adHocId: json['adHocId'] as String?,
        reason: json['reason'] as String?,
        note: json['note'] as String?,
        doseValue: (json['doseValue'] as num?)?.toDouble(),
        doseUnit: json['doseUnit'] as String?,
      );
}

/// Read-only, operation-scoped index. Rebuild after any history mutation.
class DoseHistoryIndex {
  DoseHistoryIndex(Iterable<DoseRecord> records) {
    for (final record in records) {
      _byIdentity.putIfAbsent(record.identity, () => record);
      if (record.isAdHoc) continue;
      if (record.status == 'taken') _taken.add(record.identity);
      _byMedicationDay.putIfAbsent(
          (record.medicationId, record.dateKey), () => []).add(record);
      final first = _firstDate[record.medicationId];
      if (first == null || record.dateKey.compareTo(first) < 0) {
        _firstDate[record.medicationId] = record.dateKey;
      }
    }
  }

  final _byIdentity = <String, DoseRecord>{};
  final _taken = <String>{};
  final _byMedicationDay = <(int, String), List<DoseRecord>>{};
  final _firstDate = <int, String>{};

  DoseRecord? recordFor(int id, String day, String time,
          {int? occurrenceUtc}) =>
      _byIdentity[doseIdentity(id, day, time, occurrenceUtc)];

  bool isTaken(int id, String day, String time, {int? occurrenceUtc}) =>
      _taken.contains(doseIdentity(id, day, time, occurrenceUtc));

  Iterable<DoseRecord> recordsOn(int id, String day) =>
      (_byMedicationDay[(id, day)] ?? const <DoseRecord>[]).map((r) => r);

  String? firstDateFor(int id) => _firstDate[id];
}

/// Indica quando o histórico de um dia usa um horário que não pertence
/// mais à agenda atual. Nesse caso, não é seguro inferir doses "sem registro"
/// aplicando retroativamente os horários novos.
bool hasHistoricalScheduleMismatchForDay({
  required Medication medication,
  required Iterable<DoseRecord> records,
  required String dateKey,
}) {
  final relevant = records.where((record) =>
      !record.isAdHoc &&
      record.medicationId == medication.id &&
      record.dateKey == dateKey);
  if (relevant.isEmpty) return false;
  final day = DateTime.parse(dateKey);
  final times = medication.timesOn(day).toSet();
  final continuous = medication.schedules.versionOn(day)?.isContinuous == true;
  return relevant.any((record) =>
      !times.contains(record.scheduledTime) ||
      (continuous && record.occurrenceUtc == null));
}

/// Mantém um único registro por dose programada. Em caso de conflito, uma
/// tomada confirmada prevalece sobre estados pendentes; entre tomadas, mantém
/// o horário real mais recente, evitando duplicar métricas nos relatórios.
List<DoseRecord> deduplicateDoseRecords(Iterable<DoseRecord> records) {
  final byDose = <String, DoseRecord>{};
  for (final record in records) {
    final key = record.identity;
    final existing = byDose[key];
    if (existing == null) {
      byDose[key] = record;
      continue;
    }

    final candidateTaken = record.status == 'taken';
    final existingTaken = existing.status == 'taken';
    if (candidateTaken && !existingTaken) {
      byDose[key] = record;
    } else if (candidateTaken == existingTaken) {
      if (!candidateTaken) {
        byDose[key] = record;
      } else if (record.takenAt != null &&
          (existing.takenAt == null ||
              record.takenAt!.isAfter(existing.takenAt!))) {
        byDose[key] = record;
      }
    }
  }

  final result = byDose.values.toList()
    ..sort((a, b) {
      final dateOrder = b.dateKey.compareTo(a.dateKey);
      if (dateOrder != 0) return dateOrder;
      return (b.takenAt ?? DateTime(1970))
          .compareTo(a.takenAt ?? DateTime(1970));
    });
  return result;
}

/// Operation-local lookup for reports with many records on the same day.
/// Deleted medications keep counting, as in MedicationStore.
/// Ad-hoc doses never count toward scheduled adherence.
class DoseAdherenceLookup {
  DoseAdherenceLookup(Iterable<Medication> medications) {
    for (final medication in medications) {
      _medications.putIfAbsent(medication.id, () => medication);
    }
  }

  final _medications = <int, Medication>{};
  final _counts = <(int, String), bool>{};

  bool counts(DoseRecord record) {
    if (record.isAdHoc) return false;
    final medication = _medications[record.medicationId];
    if (medication == null) return true;
    return _counts.putIfAbsent((record.medicationId, record.dateKey),
        () => medication.schedules.countsOn(DateTime.parse(record.dateKey)));
  }
}

class DoseTimeSuggestion {
  const DoseTimeSuggestion({
    required this.medication,
    required this.scheduledTime,
    required this.averageTakenTime,
    required this.sampleCount,
    required this.differenceMinutes,
    required this.conflictsWithExistingTime,
  });

  final Medication medication;
  final String scheduledTime;
  final String averageTakenTime;
  final int sampleCount;
  final int differenceMinutes;
  final bool conflictsWithExistingTime;
}

/// Calcula a média circular dos horários reais (relógio de 24h), evitando
/// médias incorretas quando as tomadas acontecem perto da meia-noite.
List<DoseTimeSuggestion> buildDoseTimeSuggestions({
  required List<Medication> medications,
  required Iterable<DoseRecord> records,
  int minimumObservations = 3,
}) {
  final suggestions = <DoseTimeSuggestion>[];
  final bySlot = <(int, String), List<DoseRecord>>{};
  for (final record in records) {
    if (record.isAdHoc || record.status != 'taken' || record.takenAt == null) {
      continue;
    }
    bySlot.putIfAbsent(
        (record.medicationId, record.scheduledTime), () => []).add(record);
  }
  for (final medication in medications) {
    if (medication.isAsNeeded || medication.isContinuous) continue;
    for (final scheduledTime in medication.times) {
      final parts = scheduledTime.split(':');
      if (parts.length != 2) continue;
      final scheduledHour = int.tryParse(parts[0]);
      final scheduledMinute = int.tryParse(parts[1]);
      if (scheduledHour == null ||
          scheduledMinute == null ||
          scheduledHour < 0 ||
          scheduledHour > 23 ||
          scheduledMinute < 0 ||
          scheduledMinute > 59) {
        continue;
      }
      final observations =
          bySlot[(medication.id, scheduledTime)] ?? const <DoseRecord>[];
      if (observations.length < minimumObservations) continue;

      var sinTotal = 0.0;
      var cosTotal = 0.0;
      for (final record in observations) {
        final minuteOfDay = record.takenAt!.hour * 60 + record.takenAt!.minute;
        final angle = minuteOfDay / 1440 * 2 * math.pi;
        sinTotal += math.sin(angle);
        cosTotal += math.cos(angle);
      }
      if (math.sqrt(sinTotal * sinTotal + cosTotal * cosTotal) < 1e-6) {
        continue; // Não existe um horário médio representativo.
      }
      var meanAngle = math.atan2(sinTotal, cosTotal);
      if (meanAngle < 0) meanAngle += 2 * math.pi;
      final averageMinute = ((meanAngle / (2 * math.pi)) * 1440).round() % 1440;
      final difference =
          (averageMinute - (scheduledHour * 60 + scheduledMinute)).abs();
      final circularDifference =
          math.min(difference, 1440 - difference).toInt();
      if (circularDifference <= 60) continue;

      final averageTime = '${(averageMinute ~/ 60).toString().padLeft(2, '0')}:'
          '${(averageMinute % 60).toString().padLeft(2, '0')}';
      suggestions.add(DoseTimeSuggestion(
        medication: medication,
        scheduledTime: scheduledTime,
        averageTakenTime: averageTime,
        sampleCount: observations.length,
        differenceMinutes: circularDifference,
        conflictsWithExistingTime: medication.times
            .any((time) => time != scheduledTime && time == averageTime),
      ));
    }
  }
  return suggestions;
}

String doseDateKey(DateTime date) => DateFormat('yyyy-MM-dd').format(date);

DateTime scheduledInstant(DateTime day, String time, int? occurrenceUtc) {
  if (occurrenceUtc != null) {
    return DateTime.fromMillisecondsSinceEpoch(occurrenceUtc, isUtc: true);
  }
  final parts = time.split(':');
  return tz.TZDateTime(localAlarmLocation, day.year, day.month, day.day,
      int.parse(parts[0]), int.parse(parts[1]));
}

/// Stable ID for each medication + daily time slot, so every alarm can coexist.
int medicationAlarmId(int medicationId, String time) =>
    dailyAlarmId(medicationId, time);

// IDs usados por versões anteriores, que ocupavam toda a faixa positiva
// de int e podiam colidir com notificações de acompanhamento/adiamento.
int legacyMedicationAlarmId(int medicationId, String time) {
  final value = '$medicationId:$time';
  var hash = 0x811C9DC5;
  for (final codeUnit in value.codeUnits) {
    hash ^= codeUnit;
    hash = (hash * 0x01000193) & 0x7fffffff;
  }
  return hash == 0 ? 1 : hash;
}

String formatTimeOfDay(TimeOfDay time) =>
    '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

String formatQuantity(double value) => value == value.roundToDouble()
    ? value.toInt().toString()
    : value.toString().replaceAll('.', ',');

extension FirstOrNull<E> on Iterable<E> {
  E? get firstOrNull => isEmpty ? null : first;
}
