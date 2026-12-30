import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:remedios_da_clara/main.dart';
import 'package:remedios_da_clara/medication_schedule.dart';
import 'package:remedios_da_clara/miau_account.dart';
import 'package:remedios_da_clara/miau_account_panel.dart';
import 'package:remedios_da_clara/miau_http.dart';
import 'package:remedios_da_clara/pens/pen_store.dart';
import 'package:remedios_da_clara/reminder_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import 'support/fake_cloud.dart';

class _FailingPrefsStore extends SharedPreferencesStorePlatform {
  _FailingPrefsStore(this.delegate);
  final SharedPreferencesStorePlatform delegate;
  bool failWrites = false;

  @override
  Future<bool> clear() => delegate.clear();

  @override
  Future<Map<String, Object>> getAll() => delegate.getAll();

  @override
  Future<bool> remove(String key) => delegate.remove(key);

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (failWrites) return false;
    return delegate.setValue(valueType, key, value);
  }
}

Future<void> _flushAsync(
  WidgetTester tester, {
  bool Function()? done,
}) async {
  for (var i = 0; i < 400; i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
    await tester.pump(const Duration(milliseconds: 20));
    final finished = (done == null || done()) &&
        find.byType(CircularProgressIndicator).evaluate().isEmpty &&
        find.text('Registrando...').evaluate().isEmpty;
    if (finished && i >= 3) break;
  }
  await tester.pumpAndSettle();
}

void _resetStore() {
  store.resetPersistenceForTest();
  store.items.clear();
  store.history.clear();
  store.profileName = 'Clara';
  store.themePreference = 'light';
  store.coins = 20;
  store.ownedItems = {'default'};
  store.equippedItem = 'default';
  store.ownedSkins = {'default'};
  store.equippedSkin = 'default';
  store.defaultReminderMode = ReminderMode.miau;
  store.isLoaded = true;
}

Map<String, Object> _prefsFromStore() => {
      'profile_name_v1': store.profileName,
      'theme_preference_v1': store.themePreference,
      'miau_coins_v1': store.coins,
      MedicationStore.medicationsKey:
          jsonEncode(store.items.map((e) => e.toJson()).toList()),
      'dose_history_v1':
          jsonEncode(store.history.map((e) => e.toJson()).toList()),
    };

Widget _wrapApp(
  Widget child, {
  double textScale = 1.0,
  Brightness brightness = Brightness.light,
}) {
  return MaterialApp(
    locale: const Locale('pt', 'BR'),
    supportedLocales: const [Locale('pt', 'BR')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: ThemeData(useMaterial3: true, brightness: brightness),
    builder: (context, widget) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(textScale),
      ),
      child: widget!,
    ),
    home: child,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferencesStorePlatform originalPrefs;
  late _FailingPrefsStore failingPrefs;

  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    originalPrefs = SharedPreferencesStorePlatform.instance;
    failingPrefs = _FailingPrefsStore(originalPrefs);
    SharedPreferencesStorePlatform.instance = failingPrefs;
    _resetStore();
    NotificationService.lastPlan.value = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('miau_remedios/widget'),
      (_) async => null,
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('flutter_timezone'),
      (_) async => 'UTC',
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('dexterous.com/flutter/local_notifications'),
      (call) async {
        if (call.method == 'initialize') return true;
        if (call.method == 'canScheduleExactNotifications') return false;
        if (call.method == 'areNotificationsEnabled') return false;
        if (call.method == 'pendingNotificationRequests') return <Object>[];
        return null;
      },
    );
  });

  tearDown(() {
    failingPrefs.failWrites = false;
    SharedPreferencesStorePlatform.instance = originalPrefs;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('miau_remedios/alarm_ui'),
      null,
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('miau_remedios/notification_settings'),
      null,
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('miau_remedios/widget'),
      null,
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('flutter_timezone'),
      null,
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('dexterous.com/flutter/local_notifications'),
      null,
    );
  });

  group('store safety and write failures', () {
    test('native transaction rejection preserves persisted dose state',
        () async {
      const channel = MethodChannel('miau_remedios/dose_storage');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      store.useNativeDoseStorageForTest = true;
      final med = Medication(
        id: 100,
        name: 'Sintético transação',
        amount: '1 comprimido',
        time: '08:00',
        note: '',
        stockRemaining: 10,
        stockUnit: 'comprimidos',
      );
      store.items.add(med);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
          MedicationStore.medicationsKey, jsonEncode([med.toJson()]));
      await prefs.setString('dose_history_v1', '[]');
      await prefs.setInt('miau_coins_v1', 20);
      final originalMedications =
          prefs.getString(MedicationStore.medicationsKey);
      var calls = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls++;
        expect(call.method, 'commit');
        final args = call.arguments as Map;
        final expected = args['expected'] as Map;
        final candidate = args['candidate'] as Map;
        expect(expected['miau_coins_v1'], 20);
        expect(candidate['miau_coins_v1'], 25);
        expect(
            jsonDecode(candidate['dose_history_v1'] as String), hasLength(1));
        // The sync/UI view must still be the old state during the write.
        expect(store.history, isEmpty);
        expect(store.coins, 20);
        expect(med.stockRemaining, 10);
        return false;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(channel, null);
        store.useNativeDoseStorageForTest = false;
      });
      await expectLater(
        store.recordDose(med, DateTime.now(), scheduledTime: '08:00'),
        throwsStateError,
      );
      expect(calls, 1);
      await prefs.reload();
      expect(
          prefs.getString(MedicationStore.medicationsKey), originalMedications);
      expect(prefs.getString('dose_history_v1'), '[]');
      expect(prefs.getInt('miau_coins_v1'), 20);
      expect(store.history, isEmpty);
      expect(med.stockRemaining, 10);
    });

    test('write failure rolls back recordDose, setDoseStatus, and undo',
        () async {
      final today = DateTime.now();
      final med = Medication(
        id: 101,
        name: 'Sintético A',
        amount: '1 comprimido',
        time: '08:00',
        note: '',
        stockRemaining: 10,
        stockUnit: 'comprimidos',
        unitsPerDose: 1,
      );
      store.items.add(med);
      failingPrefs.failWrites = true;

      await expectLater(
        () => store.recordDose(med, today,
            scheduledTime: '08:00', scheduledDateKey: doseDateKey(today)),
        throwsA(isA<StateError>()),
      );
      expect(store.history, isEmpty);
      expect(store.coins, 20);
      expect(med.stockRemaining, 10);
      expect(med.taken, isFalse);

      await expectLater(
        () => store.setDoseStatus(med, '08:00', doseDateKey(today), 'skipped'),
        throwsA(isA<StateError>()),
      );
      expect(store.history, isEmpty);

      // Now persist successfully, then fail undo.
      failingPrefs.failWrites = false;
      expect(
        await store.recordDose(med, today,
            scheduledTime: '08:00', scheduledDateKey: doseDateKey(today)),
        isTrue,
      );
      expect(store.history, hasLength(1));
      expect(store.coins, 25);
      expect(med.stockRemaining, 9);

      // Duplicate tap returns false without duplicating or rewarding twice.
      expect(
        await store.recordDose(med, today,
            scheduledTime: '08:00', scheduledDateKey: doseDateKey(today)),
        isFalse,
      );
      expect(store.history, hasLength(1));
      expect(store.coins, 25);
      expect(med.stockRemaining, 9);

      failingPrefs.failWrites = true;
      await expectLater(
        () => store.removeDoseRecord(store.history.single),
        throwsA(isA<StateError>()),
      );
      expect(store.history, hasLength(1));
      expect(store.coins, 25);
      expect(med.stockRemaining, 9);
      expect(med.taken, isTrue);
    });

    test('early and late doses keep real timestamp and deleting preserves log',
        () async {
      final now = DateTime.now();
      final med = Medication(
        id: 102,
        name: 'Sintético B',
        amount: '1 cápsula',
        time: '12:00',
        note: '',
      );
      store.items.add(med);
      final earlyAt = DateTime(now.year, now.month, now.day, 10, 15);
      expect(
        await store.recordDose(
          med,
          earlyAt,
          scheduledTime: '12:00',
          scheduledDateKey: doseDateKey(now),
        ),
        isTrue,
      );
      expect(store.history.single.scheduledTime, '12:00');
      expect(store.history.single.takenAt, earlyAt);

      await store.delete(med);
      expect(store.items, isEmpty);
      expect(store.history, hasLength(1));
      expect(store.history.single.medicationName, 'Sintético B');
    });

    test('as-needed prevents duplicate at the same minute', () async {
      final now = DateTime.now();
      final sos = Medication(
        id: 103,
        name: 'SOS Sintético',
        amount: '1 gota',
        time: '08:00',
        note: '',
        schedules: ScheduleHistory([
          ScheduleVersion(
            effectiveFrom: DateTime(now.year, now.month, now.day),
            schedule: MedicationSchedule(
              frequency: MedicationFrequency.asNeeded,
              start: DateTime(now.year, now.month, now.day),
            ),
            times: const ['08:00'],
          ),
        ]),
      );
      store.items.add(sos);
      expect(await store.recordDose(sos, now), isTrue);
      expect(await store.recordDose(sos, now), isFalse);
      expect(store.history, hasLength(1));
      expect(store.coins, 20);
    });
  });

  group('alarm screen identity and error honesty', () {
    test(
        'verifiedAlarmMedication rejects missing med, wrong time, or missing utc',
        () {
      final today = DateTime.now();
      final dayKey = doseDateKey(today);
      final fixed = Medication(
        id: 1,
        name: 'Fixo',
        amount: '1 comp',
        time: '08:00',
        note: '',
        reminderMode: ReminderMode.alarm,
      );
      expect(
        verifiedAlarmMedication(
          items: [fixed],
          medicationId: 1,
          time: '08:00',
          dateKey: dayKey,
        ),
        isNotNull,
      );
      expect(
        verifiedAlarmMedication(
          items: [fixed],
          medicationId: 999,
          time: '08:00',
          dateKey: dayKey,
        ),
        isNull,
      );
      expect(
        verifiedAlarmMedication(
          items: [fixed],
          medicationId: 1,
          time: '09:00',
          dateKey: dayKey,
        ),
        isNull,
      );
      expect(
        verifiedAlarmMedication(
          items: [fixed],
          medicationId: 1,
          time: '08:00',
          dateKey: 'invalida',
        ),
        isNull,
      );

      final anchor = DateTime.utc(today.year, today.month, today.day, 12);
      final continuous = Medication(
        id: 2,
        name: 'Contínuo',
        amount: '5 mL',
        time: '09:00',
        note: '',
        reminderMode: ReminderMode.alarm,
        schedules: ScheduleHistory([
          ScheduleVersion(
            effectiveFrom: DateTime(today.year, today.month, today.day),
            schedule: MedicationSchedule.daily(
                DateTime(today.year, today.month, today.day)),
            times: const ['09:00'],
            intervalMinutes: 480,
            intervalAnchor: anchor,
          ),
        ]),
      );
      expect(
        verifiedAlarmMedication(
          items: [continuous],
          medicationId: 2,
          time: '09:00',
          dateKey: dayKey,
          occurrenceUtc: null,
        ),
        isNull,
      );
    });

    testWidgets('shows details only when verified and never records on dismiss',
        (tester) async {
      final today = DateTime.now();
      final dayKey = doseDateKey(today);
      final med = Medication(
        id: 10,
        name: 'Remédio Alarme Teste',
        amount: '2 comprimidos',
        time: '08:00',
        note: '',
        reminderMode: ReminderMode.alarm,
      );
      store.items.add(med);

      final calls = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('miau_remedios/alarm_ui'),
        (call) async {
          calls.add(call.method);
          return null;
        },
      );

      await tester.pumpWidget(_wrapApp(
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => buildAlarmScreenForTest(
                    id: 500,
                    medicationId: 10,
                    time: '08:00',
                    dateKey: dayKey,
                  ),
                ),
              ),
              child: const Text('abrir-alarme'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('abrir-alarme'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('alarm-verified-dose')), findsOneWidget);
      expect(find.text('Remédio Alarme Teste'), findsOneWidget);
      expect(find.text('2 comprimidos'), findsOneWidget);
      expect(find.textContaining('08:00'), findsOneWidget);
      expect(find.text('5 min'), findsOneWidget);

      await tester.tap(find.text('Desligar alarme'));
      await tester.pumpAndSettle();
      expect(calls, containsAll(['start', 'stop', 'dismissDisplayed']));
      expect(store.history, isEmpty);
      expect(find.text('abrir-alarme'), findsOneWidget);
    });

    testWidgets('unverified alarm shows honest state and disables snooze',
        (tester) async {
      final today = DateTime.now();
      final dayKey = doseDateKey(today);
      final med = Medication(
        id: 11,
        name: 'Segredo Não Confirmado',
        amount: '500 mg',
        time: '08:00',
        note: '',
        reminderMode: ReminderMode.alarm,
      );
      store.items.add(med);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('miau_remedios/alarm_ui'),
        (_) async => null,
      );

      await tester.pumpWidget(_wrapApp(
        buildAlarmScreenForTest(
          id: 501,
          medicationId: 11,
          time: '23:59',
          dateKey: dayKey,
        ),
      ));
      await tester.pumpAndSettle();

      expect(
          find.byKey(const ValueKey('alarm-unverified-dose')), findsOneWidget);
      expect(find.text('Dose não identificada'), findsOneWidget);
      expect(find.text('Segredo Não Confirmado'), findsNothing);
      expect(find.text('500 mg'), findsNothing);
      expect(find.text('5 min'), findsNothing);
      expect(find.text('Desligar alarme'), findsOneWidget);
    });

    testWidgets('surfaces active operation label and stop failure',
        (tester) async {
      final today = DateTime.now();
      final med = Medication(
        id: 12,
        name: 'Remédio Falha Som',
        amount: '1 comp',
        time: '08:00',
        note: '',
        reminderMode: ReminderMode.alarm,
      );
      store.items.add(med);
      final stopGate = Completer<void>();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('miau_remedios/alarm_ui'),
        (call) async {
          if (call.method == 'stop') {
            await stopGate.future;
            throw PlatformException(code: 'stop_failed');
          }
          return null;
        },
      );

      await tester.pumpWidget(_wrapApp(
        buildAlarmScreenForTest(
          id: 502,
          medicationId: 12,
          time: '08:00',
          dateKey: doseDateKey(today),
        ),
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Desligar alarme'));
      await tester.pump();
      expect(find.text('Interrompendo som do alarme...'), findsOneWidget);

      stopGate.complete();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('alarm-error')), findsOneWidget);
      expect(find.textContaining('Não foi possível desligar o alarme'),
          findsOneWidget);
    });
  });

  Future<void> seedPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final snapshot = _prefsFromStore();
    for (final entry in snapshot.entries) {
      final value = entry.value;
      if (value is String) {
        await prefs.setString(entry.key, value);
      } else if (value is int) {
        await prefs.setInt(entry.key, value);
      }
    }
  }

  group('home UX, undo, suggestions, settings, and accessibility', () {
    testWidgets('neutral empty day hides fake progress bar', (tester) async {
      await seedPrefs();
      await tester.pumpWidget(_wrapApp(const HomeScreen()));
      await _flushAsync(tester);

      expect(find.text('Nenhuma dose prevista para hoje'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.textContaining('moedas · Loja'), findsOneWidget);
      expect(find.byType(CatFace), findsWidgets);
    });

    testWidgets(
        'Tomado is non-destructive, undo requires confirmation, statuses differ',
        (tester) async {
      tester.view.physicalSize = const Size(420, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final med = Medication(
        id: 20,
        name: 'Vitamina D',
        amount: '1 cápsula',
        time: '08:00',
        times: const ['08:00', '14:00', '20:00'],
        note: '',
      );
      store.items.add(med);
      final dayKey = doseDateKey(DateTime.now());
      store.history.addAll([
        DoseRecord(
          medicationId: 20,
          medicationName: 'Vitamina D',
          amount: '1 cápsula',
          scheduledTime: '14:00',
          dateKey: dayKey,
          status: 'skipped',
        ),
        DoseRecord(
          medicationId: 20,
          medicationName: 'Vitamina D',
          amount: '1 cápsula',
          scheduledTime: '20:00',
          dateKey: dayKey,
          status: 'missed',
        ),
      ]);
      await seedPrefs();

      await tester.pumpWidget(_wrapApp(const HomeScreen()));
      await _flushAsync(tester);

      expect(find.text('Pulada'), findsOneWidget);
      expect(find.text('Esquecida'), findsOneWidget);

      // Quick action "Tomei agora" in next dose card.
      await tester.tap(find.widgetWithText(FilledButton, 'Tomei agora').first);
      await _flushAsync(
        tester,
        done: () => tester
            .widget<PopupMenuButton<String>>(
              find.byType(PopupMenuButton<String>).first,
            )
            .enabled,
      );
      expect(
        store.history.where((r) => r.status == 'taken'),
        hasLength(1),
      );
      expect(find.text('Tomado'), findsOneWidget);

      // Tapping the "Tomado" badge must NOT delete the record.
      await tester.tap(find.text('Tomado'));
      await tester.pumpAndSettle();
      expect(store.history.where((r) => r.status == 'taken'), hasLength(1));

      // Explicit undo via menu requires confirmation.
      final menuBtn = find.byTooltip('Mais opções para Vitamina D às 08:00');
      await tester.ensureVisible(menuBtn);
      await tester.pumpAndSettle();
      await tester.tap(menuBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Desfazer tomada'));
      await tester.pumpAndSettle();
      expect(find.text('Desfazer tomada?'), findsOneWidget);

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(store.history.where((r) => r.status == 'taken'), hasLength(1));

      await tester.ensureVisible(menuBtn);
      await tester.tap(menuBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Desfazer tomada'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Desfazer tomada'));
      await _flushAsync(tester);
      expect(store.history.where((r) => r.status == 'taken'), isEmpty);
    });

    testWidgets(
        'time suggestion requires explicit review before changing times',
        (tester) async {
      tester.view.physicalSize = const Size(420, 2200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final today = DateTime.now();
      final med = Medication(
        id: 30,
        name: 'Rotina Teste',
        amount: '10 mg',
        time: '08:00',
        note: '',
      );
      store.items.add(med);
      for (var d = 1; d <= 3; d++) {
        final day = today.subtract(Duration(days: d));
        store.history.add(DoseRecord(
          medicationId: 30,
          medicationName: 'Rotina Teste',
          amount: '10 mg',
          scheduledTime: '08:00',
          dateKey: doseDateKey(day),
          takenAt: DateTime(day.year, day.month, day.day, 10, 0),
          status: 'taken',
        ));
      }
      await seedPrefs();

      await tester.pumpWidget(_wrapApp(const HomeScreen()));
      await _flushAsync(tester);
      await tester.tap(find.text('Histórico'));
      await tester.pumpAndSettle();

      final reviewBtn = find.text('Revisar alteração (10:00)');
      await tester.ensureVisible(reviewBtn);
      await tester.tap(reviewBtn);
      await tester.pumpAndSettle();

      expect(find.text('Revisar alteração de horário'), findsOneWidget);
      expect(find.textContaining('de 08:00 para 10:00'), findsOneWidget);
      expect(find.textContaining('não será alterada'), findsOneWidget);

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(store.items.single.times, ['08:00']);

      await tester.tap(reviewBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmar novo horário'));
      await _flushAsync(tester);
      expect(store.items.single.times, ['10:00']);
      expect(store.items.single.amount, '10 mg');
      expect(store.items.single.schedules.versions, hasLength(2));
    });

    testWidgets(
        'empty history shows neutral adherence and settings uses Fechar',
        (tester) async {
      tester.view.physicalSize = const Size(420, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await seedPrefs();

      await tester.pumpWidget(_wrapApp(const HomeScreen()));
      await _flushAsync(tester);

      await tester.tap(find.byTooltip('Ajustes do aplicativo'));
      await tester.pumpAndSettle();
      expect(find.text('Ajustes'), findsOneWidget);
      expect(find.text('Perfil'), findsOneWidget);
      expect(find.text('Aparência'), findsOneWidget);
      expect(find.text('Lembretes e alarmes'), findsOneWidget);
      expect(find.text('Conta e backup'), findsOneWidget);
      expect(find.text('Aplicativo'), findsOneWidget);
      expect(find.text('Fechar'), findsOneWidget);
      expect(find.text('Cancelar'), findsNothing);
      await tester.tap(find.text('Fechar'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Histórico'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Sem doses previstas'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('—'), findsOneWidget);
      expect(find.text('Sem doses previstas'), findsOneWidget);
      expect(find.text('0%'), findsNothing);
    });

    testWidgets(
        'MedicationList removes duplicate add button and guards as-needed failure',
        (tester) async {
      tester.view.physicalSize = const Size(420, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final today = DateTime.now();
      final med = Medication(
        id: 40,
        name: 'Alívio Sintético',
        amount: '1 comprimido',
        time: '08:00',
        note: '',
        stockRemaining: 20,
        stockAlertAt: 5,
        schedules: ScheduleHistory([
          ScheduleVersion(
            effectiveFrom: DateTime(today.year, today.month, today.day),
            schedule: MedicationSchedule(
              frequency: MedicationFrequency.asNeeded,
              start: DateTime(today.year, today.month, today.day),
            ),
            times: const ['08:00'],
          ),
        ]),
      );
      store.items.add(med);
      await seedPrefs();

      await tester.pumpWidget(_wrapApp(const HomeScreen()));
      await _flushAsync(tester);
      await tester.tap(find.text('Remédios'));
      await _flushAsync(tester);

      // Single add button, no FAB duplicate.
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.widgetWithText(OutlinedButton, 'Adicionar'), findsOneWidget);
      // Normal stock is not highlighted as low stock.
      expect(find.textContaining('Estoque baixo'), findsNothing);

      // Mount MedicationList directly for deterministic as-needed checks.
      final diary = PenStore()..isLoaded = true;
      await tester.pumpWidget(_wrapApp(
        Scaffold(body: MedicationList(diary: diary, onAdd: () {})),
      ));
      await tester.pumpAndSettle();

      void clearSnackBars() {
        ScaffoldMessenger.of(tester.element(find.byType(Scaffold).first))
            .clearSnackBars();
      }

      // Write failure shows error instead of fake success.
      failingPrefs.failWrites = true;
      await tester.tap(find.text('Registrar uso'));
      await _flushAsync(tester);
      expect(find.textContaining('Não foi possível registrar o uso'),
          findsOneWidget);
      expect(store.history, isEmpty);

      // Duplicate shows honest message when recordDose returns false.
      clearSnackBars();
      await tester.pumpAndSettle();
      failingPrefs.failWrites = false;
      await tester.tap(find.text('Registrar uso'));
      await _flushAsync(tester);
      expect(find.text('Uso de Alívio Sintético registrado.'), findsOneWidget);
      expect(store.history, hasLength(1));

      clearSnackBars();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Registrar uso'));
      await _flushAsync(tester);
      expect(find.textContaining('Já existe um registro'), findsOneWidget);

      // Delete lives inside the overflow menu.
      expect(find.byIcon(Icons.delete_outline), findsNothing);
      await tester.tap(find.byTooltip('Mais opções para Alívio Sintético'));
      await tester.pumpAndSettle();
      expect(find.text('Excluir medicamento'), findsOneWidget);
      await tester.tap(find.text('Excluir medicamento'));
      await tester.pumpAndSettle();
      expect(find.textContaining('histórico de doses já registradas'),
          findsOneWidget);
    });

    testWidgets('home renders cleanly at 320dp and 2x text in light and dark',
        (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      store.items.add(Medication(
        id: 50,
        name: 'Comprimido Nome Comprido Teste',
        amount: '2 comprimidos',
        time: '08:00',
        note: '',
        stockRemaining: 2,
        stockAlertAt: 5,
      ));

      for (final mode in ['light', 'dark']) {
        store.themePreference = mode;
        await seedPrefs();
        await tester.pumpWidget(_wrapApp(
          const HomeScreen(),
          textScale: 2.0,
          brightness: mode == 'dark' ? Brightness.dark : Brightness.light,
        ));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'overflow in $mode');
      }
    });

    testWidgets('account panel shows operation label and keeps content visible',
        (tester) async {
      final gate = Completer<MiauHttpResponse>();
      final storage = MemoryStorage()
        ..values['miau_remedios_pending_email_v1'] =
            'pessoa.ficticia@example.invalid';
      final account = MiauAccount(
        storage: storage,
        http: (_) => gate.future,
      );
      await tester.pumpWidget(_wrapApp(
        Scaffold(
          body: SingleChildScrollView(
            child: MiauAccountPanel(account: account),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Conta e backup'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reenviar e-mail'));
      await tester.pump();

      expect(find.byKey(const Key('operacao-conta')), findsOneWidget);
      expect(find.text('Reenviando e-mail de confirmação...'), findsOneWidget);
      // Existing content remains visible and disabled during wait.
      expect(find.text('Confirme seu e-mail'), findsOneWidget);
      final signIn = find.widgetWithText(TextButton, 'Entrar');
      expect(tester.widget<TextButton>(signIn).onPressed, isNull);

      gate.complete(const MiauHttpResponse(200, '{}'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('operacao-conta')), findsNothing);
      expect(find.text('Novo e-mail de confirmação enviado.'), findsOneWidget);
    });

    testWidgets('openNotificationSettings failure shows snackbar',
        (tester) async {
      await seedPrefs();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('miau_remedios/notification_settings'),
        (_) async => throw PlatformException(code: 'unavailable'),
      );
      await tester.pumpWidget(_wrapApp(const HomeScreen()));
      await tester.pumpAndSettle();
      // Without notifications enabled in mock host, warning banner appears.
      final openBtn = find.text('Abrir configurações');
      if (openBtn.evaluate().isNotEmpty) {
        await tester.tap(openBtn);
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Não foi possível abrir as configurações'),
          findsOneWidget,
        );
      }
    });
  });

  testWidgets('MedicationList smoke keeps Pens section hidden when empty',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final diary = PenStore();
    await tester.pumpWidget(_wrapApp(
      Scaffold(body: MedicationList(diary: diary, onAdd: () {})),
    ));
    await tester.pumpAndSettle();
    expect(
        find.byKey(const ValueKey('medications-pens-section')), findsNothing);
  });
}
