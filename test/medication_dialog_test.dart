import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:remedios_da_clara/main.dart';
import 'package:remedios_da_clara/medication_schedule.dart';

Future<Medication?> openDialog(WidgetTester tester,
    {Medication? medication,
    Future<void> Function(WidgetTester tester)? edit,
    Future<int> Function()? readReservedAlarms}) async {
  Medication? result;
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () async {
              result = await showDialog<Medication>(
                context: context,
                builder: (_) => MedicationDialog(
                  medication: medication,
                  readReservedAlarms: readReservedAlarms ?? () async => 0,
                ),
              );
            },
            child: const Text('abrir'),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
  if (medication == null) {
    await tester.enterText(
        find.widgetWithText(TextField, 'Nome do medicamento'), 'Vitamina');
    await tester.enterText(
        find.widgetWithText(TextField, 'Dose prescrita'), '1 cápsula');
  }
  if (edit != null) await edit(tester);
  await tester.ensureVisible(find.text('Salvar'));
  await tester.tap(find.text('Salvar'));
  await tester.pumpAndSettle();
  return result;
}

Future<void> chooseFrequency(WidgetTester tester, String label) async {
  await tester.ensureVisible(find.text('Todos os dias').first);
  await tester.tap(find.text('Todos os dias').first);
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));

  testWidgets('new medication defaults to daily and previews next doses',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    addTearDown(tester.view.resetPhysicalSize);
    final saved = await openDialog(tester, edit: (tester) async {
      expect(find.text('Próximas doses'), findsOneWidget);
    });
    expect(saved, isNotNull);
    expect(saved!.schedule.frequency, MedicationFrequency.daily);
    expect(saved.schedules.versions, hasLength(1));
  });

  testWidgets('weekly interval is saved from the form', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    addTearDown(tester.view.resetPhysicalSize);
    final saved = await openDialog(tester, edit: (tester) async {
      await chooseFrequency(tester, 'A cada N dias');
      await tester.ensureVisible(find.text('Semanal (7 dias)'));
      await tester.tap(find.text('Semanal (7 dias)'));
      await tester.pumpAndSettle();
    });
    expect(saved!.schedule.frequency, MedicationFrequency.interval);
    expect(saved.schedule.intervalDays, 7);
  });

  testWidgets('cycle with pause and pills during pause', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    addTearDown(tester.view.resetPhysicalSize);
    final saved = await openDialog(tester, edit: (tester) async {
      await chooseFrequency(tester, 'Cartela (ciclo com pausa)');
      await tester.ensureVisible(find.text('Tomo comprimido na pausa'));
      await tester.tap(find.text('Tomo comprimido na pausa'));
      await tester.pumpAndSettle();
      expect(find.textContaining('da cartela'), findsWidgets);
    });
    expect(saved!.schedule.frequency, MedicationFrequency.cycle);
    expect(saved.schedule.activeDays, 21);
    expect(saved.schedule.pauseDays, 7);
    expect(saved.schedule.pillsDuringPause, isTrue);
  });

  testWidgets('as-needed hides the time slots', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    addTearDown(tester.view.resetPhysicalSize);
    final saved = await openDialog(tester, edit: (tester) async {
      await chooseFrequency(tester, 'Uso eventual (sem lembretes)');
      expect(find.text('Adicionar horário'), findsNothing);
    });
    expect(saved!.isAsNeeded, isTrue);
  });

  testWidgets('editing the schedule adds a version from today', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    addTearDown(tester.view.resetPhysicalSize);
    final original =
        Medication(id: 1, name: 'Antigo', amount: '1', time: '08:00', note: '');
    final saved =
        await openDialog(tester, medication: original, edit: (tester) async {
      await chooseFrequency(tester, 'A cada N dias');
    });
    expect(saved!.schedules.versions, hasLength(2));
    expect(saved.timesOn(DateTime(2020, 1, 1)), ['08:00'],
        reason: 'past days keep the daily schedule');
  });

  testWidgets('shared alarm capacity prevents saving an unsafe schedule',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    addTearDown(tester.view.resetPhysicalSize);
    final saved = await openDialog(tester, readReservedAlarms: () async => 384);
    expect(saved, isNull);
    expect(find.textContaining('O limite de lembretes do Android'),
        findsOneWidget);
    expect(find.text('Salvar'), findsOneWidget);
  });

  testWidgets('unavailable alarm count prevents an unverified save',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    addTearDown(tester.view.resetPhysicalSize);
    final saved = await openDialog(tester, readReservedAlarms: () async {
      throw StateError('Native alarm service unavailable');
    });
    expect(saved, isNull);
    expect(find.textContaining('Não foi possível verificar os lembretes'),
        findsOneWidget);
    expect(find.text('Salvar'), findsOneWidget);
  });

  testWidgets('continuous dates and anchor survive mode round trip',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    addTearDown(tester.view.resetPhysicalSize);
    final today = DateTime.now();
    final start = DateTime(today.year, today.month, today.day - 1);
    final anchor = DateTime.utc(start.year, start.month, start.day, 8);
    final version = ScheduleVersion(
      effectiveFrom: start,
      schedule: MedicationSchedule(
        frequency: MedicationFrequency.daily,
        start: start,
        end: DateTime(today.year, today.month, today.day + 1),
      ),
      times: ['08:00'],
      intervalMinutes: 480,
      intervalAnchor: anchor,
    );
    final original = Medication(
        id: 7,
        name: 'Teste',
        amount: '1',
        time: '08:00',
        note: '',
        schedules: ScheduleHistory([version]));
    final saved =
        await openDialog(tester, medication: original, edit: (tester) async {
      final remove = find.byTooltip('Remover término');
      await tester.ensureVisible(remove);
      await tester.tap(remove);
      await tester.pumpAndSettle();
      final fixed = find.text('Voltar a horários fixos');
      await tester.ensureVisible(fixed);
      await tester.tap(fixed);
      await tester.pumpAndSettle();
      final resume = find.text('Retomar intervalo contínuo');
      await tester.ensureVisible(resume);
      await tester.tap(resume);
      await tester.pumpAndSettle();
      expect(find.text('Sem data de término'), findsOneWidget);
      expect(find.text('Próximas doses'), findsOneWidget);
    });
    expect(saved, isNotNull);
    expect(saved!.schedule.end, isNull);
    expect(saved.currentVersion.intervalAnchor, anchor);
    expect(saved.currentVersion.intervalMinutes, 480);
    expect(saved.schedules.versions.first.schedule.end, version.schedule.end);
    expect(saved.schedules.versions, hasLength(2));
  });

  testWidgets('saving without changes keeps the same versions', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    addTearDown(tester.view.resetPhysicalSize);
    final original =
        Medication(id: 1, name: 'Antigo', amount: '1', time: '08:00', note: '');
    final saved = await openDialog(tester, medication: original);
    expect(saved!.schedules.versions, hasLength(1));
  });
}
