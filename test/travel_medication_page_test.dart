import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remedios_da_clara/medication_schedule.dart';
import 'package:remedios_da_clara/miau_travel_handoff.dart';
import 'package:remedios_da_clara/screens/travel_medication_page.dart';
import 'package:remedios_da_clara/travel_medication_plan.dart';

String _payload({
  String start = '2027-07-15',
  String end = '2027-07-19',
}) =>
    TravelHandoff(
      action: TravelHandoffAction.remedios,
      start: start,
      end: end,
    ).encode();

final _from = DateTime.utc(2027, 7, 15);
final _through = DateTime.utc(2027, 7, 19);

ScheduleVersion _version(MedicationSchedule schedule,
        {DateTime? effective, List<String> times = const ['08:00']}) =>
    ScheduleVersion(
      effectiveFrom: effective ?? schedule.start,
      schedule: schedule,
      times: times,
    );

PackingTreatment _treatment(int id, List<ScheduleVersion> versions) =>
    PackingTreatment(
      id: id,
      name: 'Tratamento de teste $id',
      schedules: ScheduleHistory(versions),
    );

class _Changes extends ChangeNotifier {
  void signal() => notifyListeners();
}

void main() {
  test('canonical period refuses other target, extra health and traveler data',
      () {
    final raw = _payload();
    expect(MedicationPackingPeriod.decode(raw).days, 5);
    expect(
      () => MedicationPackingPeriod.decode(
        raw.replaceFirst('miau-remedios', 'miau-carro'),
      ),
      throwsFormatException,
    );
    expect(
      () => MedicationPackingPeriod.decode(
        raw.replaceFirst('"start":', '"travelers":"2","start":'),
      ),
      throwsFormatException,
    );
    expect(
      () => MedicationPackingPeriod.decode(
        raw.replaceFirst('"start":', '"medication":"example","start":'),
      ),
      throwsFormatException,
    );
    expect(
      () => MedicationPackingPeriod.decode(
        raw.replaceFirst('2027-07-19', '2028-07-20'),
      ),
      throwsFormatException,
    );
  });

  test('counts actual version changes and inclusive days, not dosage', () {
    final original = MedicationSchedule.daily(_from);
    final revised = MedicationSchedule(
      frequency: MedicationFrequency.interval,
      start: DateTime.utc(2027, 7, 17),
      end: _through,
      intervalDays: 2,
    );
    final treatment = _treatment(1, [
      _version(original, times: ['07:00', '19:00']),
      _version(revised),
    ]);
    final items = TravelMedicationPlan.build(
      MedicationPackingPeriod.decode(_payload()),
      [treatment],
    );
    expect(items.single.activeDays, 4);
    expect(items.single.wallClockSlots, 6);
    expect(treatment.schedules.versions.length, 2);
  });

  test('cycle pauses, eventual and continuous differ; ended omitted', () {
    final items = TravelMedicationPlan.build(
      MedicationPackingPeriod.decode(_payload()),
      [
        _treatment(1, [
          _version(MedicationSchedule(
            frequency: MedicationFrequency.cycle,
            start: _from,
            activeDays: 2,
            pauseDays: 1,
            pillsDuringPause: true,
          )),
        ]),
        _treatment(2, [
          _version(MedicationSchedule(
            frequency: MedicationFrequency.asNeeded,
            start: _from,
          )),
        ]),
        _treatment(3, [
          ScheduleVersion(
            effectiveFrom: _from,
            schedule: MedicationSchedule.daily(_from),
            times: ['07:00'],
            intervalMinutes: 90,
            intervalAnchor: _from,
          ),
        ]),
        _treatment(4, [
          _version(MedicationSchedule(
            frequency: MedicationFrequency.daily,
            start: DateTime.utc(2027, 7, 1),
            end: DateTime.utc(2027, 7, 14),
          )),
        ]),
      ],
    );
    expect(items.map((item) => item.id), [1, 2, 3]);
    expect(items[0].activeDays, 4);
    expect(items[0].pauseDaysWithPills, 1);
    expect(items[0].wallClockSlots, 5);
    expect(items[1].hasAsNeeded, isTrue);
    expect(items[1].wallClockSlots, isNull);
    expect(items[2].hasContinuousInterval, isTrue);
    expect(items[2].wallClockSlots, isNull);
  });

  test('no partial counts for malformed or duplicate source schedules', () {
    final bad = _treatment(1, [
      _version(MedicationSchedule.daily(_from), times: ['abc', '07:00']),
    ]);
    final result = TravelMedicationPlan.build(
      MedicationPackingPeriod.decode(_payload()),
      [bad],
    );
    expect(result.single.invalidTimes, isTrue);
    expect(result.single.wallClockSlots, isNull);
    expect(
      () => TravelMedicationPlan.build(
        MedicationPackingPeriod.decode(_payload()),
        [bad, bad],
      ),
      throwsFormatException,
    );
  });

  testWidgets(
      '320dp 2x: no automatic clipboard or treatment access; preview, checklist, generic copy only',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final changes = _Changes();
    addTearDown(changes.dispose);
    var reads = 0;
    var clipboardReads = 0;
    final copied = <String>[];
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData.dark(),
      home: TravelMedicationPage(
        readClipboard: () async {
          clipboardReads++;
          return _payload();
        },
        copyGeneric: (value) async => copied.add(value),
        changes: changes,
        readTreatments: () {
          reads++;
          return [
            _treatment(1, [_version(MedicationSchedule.daily(_from))]),
          ];
        },
      ),
    ));
    Future<void> press(String label) async {
      final item = find.text(label);
      if (item.evaluate().isEmpty) {
        await tester.scrollUntilVisible(item, 140);
      }
      await tester.ensureVisible(item);
      await tester.pumpAndSettle();
      if (item.hitTestable().evaluate().isEmpty) {
        await tester.scrollUntilVisible(item.hitTestable(), 140);
        await tester.pumpAndSettle();
      }
      await tester.tap(item);
      await tester.pumpAndSettle();
    }

    expect(clipboardReads, 0);
    expect(reads, 0);
    await press('Colar do Miau Viagens');
    expect(clipboardReads, 1);
    expect(reads, 0);
    final preview = find.text('Período: 15/07/2027 a 19/07/2027');
    await tester.scrollUntilVisible(preview, 140);
    await tester.pumpAndSettle();
    expect(preview, findsOneWidget);
    expect(find.text('Tratamento de teste 1'), findsNothing);
    await press('Confirmar período e gerar lista');
    expect(reads, 1);
    await press('Tratamento de teste 1');
    expect(
      tester
          .widget<CheckboxListTile>(
            find.byKey(const ValueKey('packing-1')),
          )
          .value,
      isTrue,
    );
    expect(copied, isEmpty);
    await press('Copiar item genérico para bagagem');
    expect(copied, isEmpty);
    await press('Cancelar');
    expect(copied, isEmpty);
    await press('Copiar item genérico para bagagem');
    await press('Copiar texto genérico');
    expect(copied, ['Medicamentos pessoais']);
    changes.signal();
    await tester.pumpAndSettle();
    expect(find.text('Tratamento de teste 1'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
