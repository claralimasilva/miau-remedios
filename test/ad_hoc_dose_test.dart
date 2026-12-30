import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:remedios_da_clara/health_snapshot.dart';
import 'package:remedios_da_clara/main.dart';
import 'package:remedios_da_clara/medication_schedule.dart';
import 'package:remedios_da_clara/pens/pen_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('miau_remedios/dose_storage');
  var rejectWrite = false;
  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    rejectWrite = false;
    store.resetPersistenceForTest();
    store.useNativeDoseStorageForTest = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'commit');
      final args = Map<String, dynamic>.from(call.arguments as Map);
      final prefs = await SharedPreferences.getInstance();
      final expected = args['expected'] as Map;
      final candidate = args['candidate'] as Map;
      expect(expected['medications_v1'], prefs.getString('medications_v1'));
      expect(expected['dose_history_v1'], prefs.getString('dose_history_v1'));
      expect(expected['miau_coins_v1'], prefs.getInt('miau_coins_v1'));
      if (rejectWrite) return false;
      await prefs.setString(
          'medications_v1', candidate['medications_v1'] as String);
      await prefs.setString(
          'dose_history_v1', candidate['dose_history_v1'] as String);
      await prefs.setInt('miau_coins_v1', candidate['miau_coins_v1'] as int);
      await prefs.setString('widget_occurrences_v1',
          candidate['widget_occurrences_v1'] as String);
      return true;
    });
    store.items.clear();
    store.history.clear();
    store.coins = 0;
    store.themePreference = 'light';
    store.profileName = 'Clara';
    store.isLoaded = true;
  });

  tearDown(() {
    store.useNativeDoseStorageForTest = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  group('DoseRecord ad-hoc model & isolation', () {
    test('free-text ad-hoc dose persists across restart without alarms or meds',
        () async {
      final takenAt = DateTime(2026, 12, 28, 23, 55);
      final saved = await store.recordAdHocDose(
        medicationName: 'Dipirona sintética',
        doseValue: 0.5,
        doseUnit: 'comprimido(s)',
        takenAt: takenAt,
        reason: 'Dor de cabeça',
        note: 'Tomada com água',
        adHocId: 'adhoc-test-1',
      );

      expect(saved, isTrue);
      expect(store.items, isEmpty);
      expect(store.coins, 0);
      expect(store.history, hasLength(1));

      final record = store.history.single;
      expect(record.isAdHoc, isTrue);
      expect(record.medicationId, MedicationStore.adHocUnlinkedMedicationId);
      expect(record.medicationName, 'Dipirona sintética');
      expect(record.amount, '0,5 comprimido(s)');
      expect(record.doseValue, 0.5);
      expect(record.doseUnit, 'comprimido(s)');
      expect(record.dateKey, '2026-12-28');
      expect(record.scheduledTime, '23:55');
      expect(record.reason, 'Dor de cabeça');
      expect(record.note, 'Tomada com água');
      expect(record.coinsAwarded, isFalse);
      expect(record.stockConsumed, 0);

      // Simulate restart
      store.history.clear();
      await store.load();
      expect(store.history, hasLength(1));
      final reloaded = store.history.single;
      expect(reloaded.isAdHoc, isTrue);
      expect(reloaded.adHocId, 'adhoc-test-1');
      expect(reloaded.reason, 'Dor de cabeça');
      expect(reloaded.note, 'Tomada com água');
      expect(reloaded.doseValue, 0.5);
      expect(reloaded.doseUnit, 'comprimido(s)');
      expect(store.items, isEmpty);
    });

    test('duplicate submission with same adHocId is ignored', () async {
      final takenAt = DateTime(2026, 12, 29, 0, 5);
      final first = await store.recordAdHocDose(
        medicationName: 'Ondansetrona sintética',
        doseValue: 1,
        doseUnit: 'comprimido(s)',
        takenAt: takenAt,
        adHocId: 'same-id-123',
      );
      final second = await store.recordAdHocDose(
        medicationName: 'Ondansetrona sintética',
        doseValue: 1,
        doseUnit: 'comprimido(s)',
        takenAt: takenAt,
        adHocId: 'same-id-123',
      );
      expect(first, isTrue);
      expect(second, isFalse);
      expect(store.history, hasLength(1));
    });

    test('stock is only deducted when linked and explicitly requested',
        () async {
      final med = Medication(
        id: 42,
        name: 'Analgésico teste',
        amount: '1 comprimido',
        time: '08:00',
        note: '',
        stockRemaining: 10.0,
        stockUnit: 'comprimidos',
        unitsPerDose: 1.0,
        schedules: ScheduleHistory([
          ScheduleVersion(
            effectiveFrom: DateTime(2026, 12, 1),
            schedule: MedicationSchedule.daily(DateTime(2026, 12, 1)),
            times: const ['08:00'],
          ),
        ]),
      );
      store.items.add(med);

      // Scheduled dose at the same date & time stays completely separate
      store.history.add(DoseRecord(
        medicationId: med.id,
        medicationName: med.name,
        amount: med.amount,
        scheduledTime: '08:00',
        dateKey: '2026-12-28',
        takenAt: DateTime(2026, 12, 28, 8, 0),
        status: 'taken',
      ));

      // Ad-hoc without explicit stock deduction
      await store.recordAdHocDose(
        medicationName: med.name,
        doseValue: 1.5,
        doseUnit: 'comprimidos',
        takenAt: DateTime(2026, 12, 28, 8, 0),
        linkedMedicationId: med.id,
        deductStock: false,
        adHocId: 'adhoc-no-stock',
      );
      expect(med.stockRemaining, 10.0);
      expect(store.history, hasLength(2));

      // An incompatible stock unit must never mutate the record or stock.
      await expectLater(
        store.recordAdHocDose(
          medicationName: med.name,
          doseValue: 1,
          doseUnit: 'mg',
          takenAt: DateTime(2026, 12, 28, 14, 0),
          linkedMedicationId: med.id,
          deductStock: true,
        ),
        throwsStateError,
      );
      expect(med.stockRemaining, 10.0);
      expect(store.history, hasLength(2));

      // Ad-hoc WITH explicit stock deduction
      await store.recordAdHocDose(
        medicationName: med.name,
        doseValue: 1.5,
        doseUnit: 'comprimidos',
        takenAt: DateTime(2026, 12, 28, 14, 0),
        linkedMedicationId: med.id,
        deductStock: true,
        adHocId: 'adhoc-with-stock',
      );
      expect(med.stockRemaining, 8.5);
      expect(store.history, hasLength(3));

      // A failed atomic commit leaves both persisted values and the live
      // state unchanged; reload must see the same stock and history.
      final prefs = await SharedPreferences.getInstance();
      final beforeMedications = prefs.getString('medications_v1');
      final beforeHistory = prefs.getString('dose_history_v1');
      rejectWrite = true;
      await expectLater(
        store.recordAdHocDose(
          medicationName: med.name,
          doseValue: 1,
          doseUnit: 'comprimidos',
          takenAt: DateTime(2026, 12, 28, 14, 0),
          linkedMedicationId: med.id,
          deductStock: true,
        ),
        throwsStateError,
      );
      expect(med.stockRemaining, 8.5);
      expect(store.history, hasLength(3));
      expect(prefs.getString('medications_v1'), beforeMedications);
      expect(prefs.getString('dose_history_v1'), beforeHistory);
      final rejectedDelete = store.history
          .firstWhere((record) => record.adHocId == 'adhoc-with-stock');
      await expectLater(
          store.removeDoseRecord(rejectedDelete), throwsStateError);
      expect(med.stockRemaining, 8.5);
      expect(store.history, hasLength(3));
      expect(prefs.getString('medications_v1'), beforeMedications);
      expect(prefs.getString('dose_history_v1'), beforeHistory);
      await expectLater(
        store.updateAdHocDose(
          original: rejectedDelete,
          medicationName: med.name,
          doseValue: 2,
          doseUnit: 'comprimidos',
          takenAt: DateTime(2026, 12, 28, 15, 0),
          linkedMedicationId: med.id,
          deductStock: true,
        ),
        throwsStateError,
      );
      expect(med.stockRemaining, 8.5);
      expect(store.history, contains(rejectedDelete));
      expect(prefs.getString('medications_v1'), beforeMedications);
      expect(prefs.getString('dose_history_v1'), beforeHistory);
      rejectWrite = false;

      // Edit ad-hoc dose to change quantity (restores old 1.5, deducts new 0.5)
      final withStock = store.history
          .firstWhere((record) => record.adHocId == 'adhoc-with-stock');
      await expectLater(
        store.updateAdHocDose(
          original: withStock,
          medicationName: med.name,
          doseValue: 1,
          doseUnit: 'mg',
          takenAt: DateTime(2026, 12, 28, 15, 30),
          linkedMedicationId: med.id,
          deductStock: true,
        ),
        throwsStateError,
      );
      expect(med.stockRemaining, 8.5);
      expect(store.history, contains(withStock));

      await store.updateAdHocDose(
        original: withStock,
        medicationName: med.name,
        doseValue: 0.5,
        doseUnit: 'comprimidos',
        takenAt: DateTime(2026, 12, 28, 15, 30),
        linkedMedicationId: med.id,
        reason: 'Enxaqueca',
        deductStock: true,
      );
      expect(med.stockRemaining, 9.5);

      // Delete ad-hoc restores stock and leaves scheduled dose untouched
      final edited = store.history
          .firstWhere((record) => record.adHocId == 'adhoc-with-stock');
      await store.removeDoseRecord(edited);
      expect(med.stockRemaining, 10.0);
      expect(
        store.history.where((r) => !r.isAdHoc && r.medicationId == med.id),
        hasLength(1),
      );
    });

    test('ad-hoc doses do not affect adherence, mismatch, or suggestions', () {
      final med = Medication(
        id: 7,
        name: 'Contínuo teste',
        amount: '1 comprimido',
        time: '08:00',
        note: '',
        schedules: ScheduleHistory([
          ScheduleVersion(
            effectiveFrom: DateTime(2026, 12, 1),
            schedule: MedicationSchedule.daily(DateTime(2026, 12, 1)),
            times: const ['08:00'],
          ),
        ]),
      );
      final adHoc = DoseRecord(
        medicationId: med.id,
        medicationName: med.name,
        amount: '0,5 comprimido',
        scheduledTime: '22:15',
        dateKey: '2026-12-27',
        takenAt: DateTime(2026, 12, 27, 22, 15),
        isAdHoc: true,
        adHocId: 'adhoc-iso-1',
      );
      final lookup = DoseAdherenceLookup([med]);
      expect(lookup.counts(adHoc), isFalse);
      expect(store.countsForAdherence(adHoc), isFalse);

      final index = DoseHistoryIndex([adHoc]);
      expect(index.firstDateFor(med.id), isNull);
      expect(index.recordsOn(med.id, '2026-12-27'), isEmpty);

      expect(
        hasHistoricalScheduleMismatchForDay(
          medication: med,
          records: [adHoc],
          dateKey: '2026-12-27',
        ),
        isFalse,
      );
      expect(
        buildDoseTimeSuggestions(
          medications: [med],
          records: [adHoc, adHoc, adHoc],
        ),
        isEmpty,
      );
    });
  });

  group('Backup, sync snapshot & reports', () {
    test('backup and HealthSnapshot round-trip preserve ad-hoc dose fields',
        () async {
      await store.recordAdHocDose(
        medicationName: 'Med livre',
        doseValue: 2.5,
        doseUnit: 'mL',
        takenAt: DateTime(2026, 12, 28, 23, 59),
        reason: 'Enjoo',
        note: 'Após jantar',
        adHocId: 'adhoc-backup-1',
      );
      final backup = store.createBackupData();
      final staged = HealthSnapshot.stageLegacy(backup);
      final candidate = HealthSnapshot.restoreCandidate(staged);

      store.history.clear();
      await store.restoreBackupData(candidate);
      expect(store.history, hasLength(1));
      final restored = store.history.single;
      expect(restored.isAdHoc, isTrue);
      expect(restored.adHocId, 'adhoc-backup-1');
      expect(restored.medicationName, 'Med livre');
      expect(restored.amount, '2,5 mL');
      expect(restored.reason, 'Enjoo');
      expect(restored.note, 'Após jantar');
    });

    test('CSV and PDF include ad-hoc record labeled as Avulsa', () async {
      final adHoc = DoseRecord(
        medicationId: MedicationStore.adHocUnlinkedMedicationId,
        medicationName: 'Sintético avulso',
        amount: '0,5 comprimido(s)',
        scheduledTime: '21:10',
        dateKey: '2026-12-28',
        takenAt: DateTime(2026, 12, 28, 21, 10),
        isAdHoc: true,
        adHocId: 'adhoc-report-1',
        reason: 'Dor',
      );
      final csv = utf8.decode(buildHistoryCsv([adHoc]));
      expect(
        csv,
        '"Data";"Medicamento";"Dose";"Horário previsto";"Horário real";"Status"\r\n'
        '"2026-12-28";"Sintético avulso";"0,5 comprimido(s)";"Avulsa";"21:10";"Avulsa"',
      );

      final pdfBytes = await buildHistoryPdf(
        history: [adHoc],
        medications: const [],
        now: DateTime(2026, 12, 29, 10, 0),
        reportDays: 7,
      );
      expect(String.fromCharCodes(pdfBytes.take(5)), '%PDF-');
      expect(pdfBytes.length, greaterThan(1000));
    });
  });

  group('AdHocDoseDialog UI & responsive QA', () {
    Future<void> pumpHost(
      WidgetTester tester, {
      required Widget child,
      Size size = const Size(320, 740),
      double textScale = 1.0,
      Brightness brightness = Brightness.light,
    }) async {
      store.themePreference = brightness == Brightness.dark ? 'dark' : 'light';
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('pt', 'BR'),
          supportedLocales: const [Locale('pt', 'BR')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: ThemeData(
            useMaterial3: true,
            brightness: brightness,
          ),
          builder: (context, widget) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
            ),
            child: widget!,
          ),
          home: Scaffold(body: child),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
        'Remédios shows Registrar dose avulsa alongside Adicionar on 320dp 2x',
        (tester) async {
      final diary = PenStore();
      await pumpHost(
        tester,
        size: const Size(320, 740),
        textScale: 2.0,
        brightness: Brightness.dark,
        child: MedicationList(onAdd: () {}, diary: diary),
      );

      final adHocButton =
          find.byKey(const ValueKey('medications-record-adhoc'));
      await tester.scrollUntilVisible(
        adHocButton,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(adHocButton, findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Adicionar'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('validates invalid inputs inline and preserves form on failure',
        (tester) async {
      var attempts = 0;
      Map<String, Object?>? savedPayload;
      await pumpHost(
        tester,
        size: const Size(320, 740),
        textScale: 1.0,
        brightness: Brightness.light,
        child: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () => openAdHocDoseDialog(
                context,
                onCreate: ({
                  required medicationName,
                  required doseValue,
                  required doseUnit,
                  required takenAt,
                  linkedMedicationId,
                  reason,
                  note,
                  deductStock = false,
                  adHocId,
                }) async {
                  attempts++;
                  if (attempts == 1) {
                    throw StateError('Falha simulada');
                  }
                  if (attempts == 2) return false;
                  savedPayload = {
                    'name': medicationName,
                    'dose': doseValue,
                    'unit': doseUnit,
                    'reason': reason,
                    'deductStock': deductStock,
                    'adHocId': adHocId,
                  };
                  return true;
                },
              ),
              child: const Text('Abrir'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();

      // Submit empty name + invalid dose
      await tester.enterText(find.byKey(const ValueKey('adhoc-dose')), '0');
      await tester.enterText(find.byKey(const ValueKey('adhoc-unit')), '');
      await tester.ensureVisible(find.byKey(const ValueKey('adhoc-save')));
      await tester.tap(find.byKey(const ValueKey('adhoc-save')));
      await tester.pumpAndSettle();

      expect(find.text('Informe o nome do medicamento.'), findsOneWidget);
      expect(find.text('Informe uma dose maior que zero.'), findsOneWidget);
      expect(find.text('Informe a unidade.'), findsOneWidget);

      // Fill valid fractional dose and trigger simulated save failure
      await tester.enterText(
          find.byKey(const ValueKey('adhoc-name')), 'Ibuprofeno teste');
      await tester.enterText(find.byKey(const ValueKey('adhoc-dose')), '0,5');
      await tester.enterText(
          find.byKey(const ValueKey('adhoc-unit')), 'comprimido(s)');
      await tester.enterText(
          find.byKey(const ValueKey('adhoc-reason')), 'Dor muscular');
      await tester.ensureVisible(find.byKey(const ValueKey('adhoc-save')));
      await tester.tap(find.byKey(const ValueKey('adhoc-save')));
      await tester.pumpAndSettle();

      // Dialog stays open with inline error and input preserved
      expect(find.byKey(const ValueKey('adhoc-save-error')), findsOneWidget);
      expect(find.text('Ibuprofeno teste'), findsOneWidget);
      expect(find.text('0,5'), findsOneWidget);
      expect(find.text('Dor muscular'), findsOneWidget);

      // A false return is not a success either.
      await tester.ensureVisible(find.byKey(const ValueKey('adhoc-save')));
      await tester.tap(find.byKey(const ValueKey('adhoc-save')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('adhoc-save-error')), findsOneWidget);
      expect(find.text('Ibuprofeno teste'), findsOneWidget);

      // Retry succeeds and closes dialog
      await tester.ensureVisible(find.byKey(const ValueKey('adhoc-save')));
      await tester.tap(find.byKey(const ValueKey('adhoc-save')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('adhoc-save')), findsNothing);
      expect(savedPayload?['name'], 'Ibuprofeno teste');
      expect(savedPayload?['dose'], 0.5);
      expect(savedPayload?['unit'], 'comprimido(s)');
      expect(savedPayload?['reason'], 'Dor muscular');
      expect(savedPayload?['deductStock'], isFalse);
      expect(savedPayload?['adHocId'], isNotNull);
    });

    testWidgets('dialog renders without overflow at 320dp 2x light and dark',
        (tester) async {
      for (final brightness in [Brightness.light, Brightness.dark]) {
        await pumpHost(
          tester,
          size: const Size(320, 740),
          textScale: 2.0,
          brightness: brightness,
          child: const AdHocDoseDialog(),
        );
        expect(find.byKey(const ValueKey('adhoc-save')), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });
  });
}
