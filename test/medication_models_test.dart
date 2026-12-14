import 'package:flutter_test/flutter_test.dart';
import 'package:remedios_da_clara/main.dart';

void main() {
  group('Medication forms', () {
    test('all presentations survive JSON round trips', () {
      for (final form in MedicationForm.values) {
        final medication = Medication(
          id: 1,
          name: 'Teste',
          amount: 'Dose prescrita',
          time: '08:00',
          note: '',
          form: form,
        );
        expect(Medication.fromJson(medication.toJson()).form, form);
      }
    });

    test('legacy and unknown presentations remain unspecified', () {
      final json = <String, dynamic>{
        'id': 1,
        'name': 'Teste',
        'amount': 'Dose prescrita',
        'time': '08:00',
      };
      expect(Medication.fromJson(json).form, MedicationForm.unspecified);
      json['form'] = 'futureForm';
      expect(Medication.fromJson(json).form, MedicationForm.unspecified);
    });
  });

  group('Medication schedule', () {
    test('normalizes, sorts and removes duplicate or invalid times', () {
      final medication = Medication(
        id: 1,
        name: 'Vitamina',
        amount: '1 cápsula',
        time: '20:00',
        times: ['20:00', '07:00', '20:00', ' 12:30 ', '99:99', '8:00'],
        note: '',
      );

      expect(medication.times, ['07:00', '12:30', '20:00']);
      expect(medication.time, '07:00');
    });

    test('uses 07:00 when no valid time is supplied', () {
      final medication = Medication(
        id: 1,
        name: 'Vitamina',
        amount: '1 cápsula',
        time: 'invalid',
        times: ['25:00', '8:30'],
        note: '',
      );

      expect(medication.times, ['07:00']);
    });
  });

  group('Medication stock', () {
    Medication makeMedication({
      double? remaining = 24,
      double alertAt = 5,
      double unitsPerDose = 2,
      List<String> times = const ['08:00', '20:00'],
    }) =>
        Medication(
          id: 2,
          name: 'Medicamento',
          amount: '1 comprimido',
          time: times.first,
          times: times,
          note: '',
          stockRemaining: remaining,
          stockAlertAt: alertAt,
          unitsPerDose: unitsPerDose,
          stockUnit: 'comprimidos',
        );

    test('estimates days using daily doses and units per dose', () {
      final medication = makeMedication(times: ['08:00', '14:00', '20:00']);

      expect(medication.estimatedStockDays, 4);
      expect(medication.stockForecastLabel, 'aprox. 4 dia(s)');
    });

    test('flags stock at or below the alert threshold', () {
      expect(makeMedication(remaining: 6).needsRestock, isFalse);
      expect(makeMedication(remaining: 5).needsRestock, isTrue);
      expect(makeMedication(remaining: 0).needsRestock, isTrue);
    });

    test('handles unregistered stock and less than one day', () {
      expect(makeMedication(remaining: null).estimatedStockDays, isNull);
      expect(
          makeMedication(remaining: null).stockLabel, 'Estoque não cadastrado');
      expect(
        makeMedication(remaining: 1, unitsPerDose: 2).stockForecastLabel,
        'menos de 1 dia',
      );
    });

    test('does not estimate when daily consumption is zero', () {
      expect(
        makeMedication(remaining: 10, unitsPerDose: 0).estimatedStockDays,
        isNull,
      );
    });
  });

  group('Medication serialization', () {
    test('round-trips schedule, stock and optional fields', () {
      final medication = Medication(
        id: 7,
        name: 'Antialérgico',
        amount: '10 mg',
        time: '07:00',
        times: ['07:00', '19:00'],
        note: 'Após alimentação',
        stockRemaining: 13.5,
        stockUnit: 'ml',
        stockAlertAt: 3,
        unitsPerDose: 1.5,
        taken: true,
        takenDate: '2026-12-06',
      );

      final restored = Medication.fromJson(medication.toJson());

      expect(restored.id, medication.id);
      expect(restored.name, medication.name);
      expect(restored.times, medication.times);
      expect(restored.note, medication.note);
      expect(restored.stockRemaining, medication.stockRemaining);
      expect(restored.stockUnit, medication.stockUnit);
      expect(restored.stockAlertAt, medication.stockAlertAt);
      expect(restored.unitsPerDose, medication.unitsPerDose);
      expect(restored.taken, isTrue);
      expect(restored.takenDate, medication.takenDate);
    });

    test('reads older medication data that only has a single time', () {
      final restored = Medication.fromJson({
        'id': 8,
        'name': 'Remédio antigo',
        'amount': '1 dose',
        'time': '09:30',
        'note': '',
      });

      expect(restored.times, ['09:30']);
      expect(restored.stockRemaining, isNull);
      expect(restored.stockAlertAt, 5);
      expect(restored.unitsPerDose, 1);
    });
  });

  group('DoseRecord serialization', () {
    test('round-trips dose status, timestamp and stock consumption', () {
      final record = DoseRecord(
        medicationId: 9,
        medicationName: 'Vitamina',
        amount: '2 cápsulas',
        scheduledTime: '08:00',
        dateKey: '2026-12-06',
        takenAt: DateTime(2026, 12, 6, 8, 5),
        coinsAwarded: true,
        stockConsumed: 2,
        status: 'taken',
      );

      final restored = DoseRecord.fromJson(record.toJson());

      expect(restored.medicationId, record.medicationId);
      expect(restored.medicationName, record.medicationName);
      expect(restored.scheduledTime, record.scheduledTime);
      expect(restored.dateKey, record.dateKey);
      expect(restored.takenAt, record.takenAt);
      expect(restored.coinsAwarded, isTrue);
      expect(restored.stockConsumed, 2);
      expect(restored.status, 'taken');
    });

    test('applies safe defaults to optional legacy fields', () {
      final restored = DoseRecord.fromJson({
        'medicationId': 10,
        'dateKey': '2026-12-06',
      });

      expect(restored.medicationName, 'Medicamento');
      expect(restored.amount, '');
      expect(restored.scheduledTime, '--:--');
      expect(restored.coinsAwarded, isFalse);
      expect(restored.stockConsumed, 0);
      expect(restored.status, 'taken');
    });
  });

  group('Dose history integrity', () {
    DoseRecord record({
      String time = '08:00',
      String status = 'taken',
      DateTime? takenAt,
    }) =>
        DoseRecord(
          medicationId: 31,
          medicationName: 'Medicamento',
          amount: '1 comprimido',
          scheduledTime: time,
          dateKey: '2026-12-07',
          takenAt: takenAt,
          status: status,
        );

    test('keeps one record per medication, date and scheduled time', () {
      final normalized = deduplicateDoseRecords([
        record(status: 'skipped'),
        record(takenAt: DateTime(2026, 12, 7, 8, 5)),
        record(takenAt: DateTime(2026, 12, 7, 8, 15)),
        record(time: '20:00', takenAt: DateTime(2026, 12, 7, 20, 2)),
      ]);

      expect(normalized, hasLength(2));
      final morningDose = normalized.singleWhere(
        (item) => item.scheduledTime == '08:00',
      );
      expect(morningDose.status, 'taken');
      expect(morningDose.takenAt, DateTime(2026, 12, 7, 8, 15));
      expect(normalized.map((item) => item.scheduledTime).toSet(),
          {'08:00', '20:00'});
    });
  });

  group('Historical schedule changes', () {
    final medication = Medication(
      id: 41,
      name: 'Medicamento',
      amount: '1 comprimido',
      time: '09:10',
      times: ['09:10'],
      note: '',
    );

    DoseRecord record(String dateKey, String scheduledTime) => DoseRecord(
          medicationId: 41,
          medicationName: 'Medicamento',
          amount: '1 comprimido',
          scheduledTime: scheduledTime,
          dateKey: dateKey,
          takenAt: DateTime.parse('${dateKey}T08:00:00'),
        );

    test('does not infer missed doses with the new time on an old schedule day',
        () {
      expect(
        hasHistoricalScheduleMismatchForDay(
          medication: medication,
          records: [record('2026-12-07', '07:55')],
          dateKey: '2026-12-07',
        ),
        isTrue,
      );
    });

    test('does not suppress estimates for a matching time or another day', () {
      final records = [
        record('2026-12-07', '09:10'),
        record('2026-12-06', '07:55'),
      ];
      expect(
        hasHistoricalScheduleMismatchForDay(
          medication: medication,
          records: records,
          dateKey: '2026-12-07',
        ),
        isFalse,
      );
    });
  });

  group('MedicationStore dose totals', () {
    test('counts only taken records matching today and scheduled slots', () {
      final store = MedicationStore();
      final today = doseDateKey(DateTime.now());
      store.items.add(Medication(
        id: 11,
        name: 'Medicamento',
        amount: '1 comprimido',
        time: '08:00',
        times: ['08:00', '20:00'],
        note: '',
      ));
      store.history.addAll([
        DoseRecord(
          medicationId: 11,
          medicationName: 'Medicamento',
          amount: '1 comprimido',
          scheduledTime: '08:00',
          dateKey: today,
          status: 'taken',
        ),
        DoseRecord(
          medicationId: 11,
          medicationName: 'Medicamento',
          amount: '1 comprimido',
          scheduledTime: '20:00',
          dateKey: today,
          status: 'skipped',
        ),
        DoseRecord(
          medicationId: 11,
          medicationName: 'Medicamento',
          amount: '1 comprimido',
          scheduledTime: '08:00',
          dateKey: '2000-01-01',
          status: 'taken',
        ),
      ]);

      expect(store.totalDoseCount, 2);
      expect(store.takenCount, 1);
    });
  });

  group('Dose time suggestions', () {
    Medication medication({List<String> times = const ['08:00']}) => Medication(
          id: 21,
          name: 'Medicamento',
          amount: '1 comprimido',
          time: times.first,
          times: times,
          note: '',
        );

    DoseRecord takenAt(
      String time,
      int hour,
      int minute, {
      String status = 'taken',
      DateTime? actual,
    }) =>
        DoseRecord(
          medicationId: 21,
          medicationName: 'Medicamento',
          amount: '1 comprimido',
          scheduledTime: time,
          dateKey: '2026-12-0${hour % 8 + 1}',
          takenAt: actual ?? DateTime(2026, 12, 1, hour, minute),
          status: status,
        );

    test('suggests the average only when it differs by more than one hour', () {
      final med = medication();
      final suggestions = buildDoseTimeSuggestions(
        medications: [med],
        records: [
          takenAt('08:00', 9, 30),
          takenAt('08:00', 9, 0),
          takenAt('08:00', 10, 0),
        ],
      );

      expect(suggestions, hasLength(1));
      expect(suggestions.single.averageTakenTime, '09:30');
      expect(suggestions.single.sampleCount, 3);
      expect(suggestions.single.differenceMinutes, 90);
    });

    test('does not suggest a change for a difference of exactly one hour', () {
      final suggestions = buildDoseTimeSuggestions(
        medications: [medication()],
        records: [
          takenAt('08:00', 9, 0),
          takenAt('08:00', 9, 0),
          takenAt('08:00', 9, 0),
        ],
      );

      expect(suggestions, isEmpty);
    });

    test('requires at least three valid taken records', () {
      final suggestions = buildDoseTimeSuggestions(
        medications: [medication()],
        records: [
          takenAt('08:00', 10, 0),
          takenAt('08:00', 10, 0, status: 'skipped'),
          DoseRecord(
            medicationId: 21,
            medicationName: 'Medicamento',
            amount: '1 comprimido',
            scheduledTime: '08:00',
            dateKey: '2026-12-01',
          ),
        ],
      );

      expect(suggestions, isEmpty);
    });

    test('uses circular mean for times around midnight', () {
      final suggestions = buildDoseTimeSuggestions(
        medications: [
          medication(times: ['22:00'])
        ],
        records: [
          takenAt('22:00', 23, 50),
          takenAt('22:00', 0, 10, actual: DateTime(2026, 12, 2, 0, 10)),
          takenAt('22:00', 0, 0, actual: DateTime(2026, 12, 3, 0, 0)),
        ],
      );

      expect(suggestions, hasLength(1));
      expect(suggestions.single.averageTakenTime, '00:00');
      expect(suggestions.single.differenceMinutes, 120);
    });

    test('marks a suggestion that collides with another medication time', () {
      final suggestions = buildDoseTimeSuggestions(
        medications: [
          medication(times: ['08:00', '20:00'])
        ],
        records: [
          takenAt('08:00', 20, 0),
          takenAt('08:00', 20, 0),
          takenAt('08:00', 20, 0),
        ],
      );

      expect(suggestions, hasLength(1));
      expect(suggestions.single.conflictsWithExistingTime, isTrue);
    });

    test('ignores records for another medication or scheduled slot', () {
      final suggestions = buildDoseTimeSuggestions(
        medications: [medication()],
        records: [
          takenAt('20:00', 10, 0),
          DoseRecord(
            medicationId: 999,
            medicationName: 'Outro',
            amount: '1',
            scheduledTime: '08:00',
            dateKey: '2026-12-01',
            takenAt: DateTime(2026, 12, 1, 10),
          ),
        ],
      );

      expect(suggestions, isEmpty);
    });
  });

  group('Date and quantity formatting', () {
    test('formats date keys consistently', () {
      expect(doseDateKey(DateTime(2026, 2, 3)), '2026-02-03');
    });

    test('formats whole and fractional quantities in Portuguese', () {
      expect(formatQuantity(4), '4');
      expect(formatQuantity(2.5), '2,5');
    });
  });
}
