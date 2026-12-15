part of '../main.dart';

final notifications = FlutterLocalNotificationsPlugin();
const _notificationSettingsChannel =
    MethodChannel('miau_remedios/notification_settings');
const _widgetChannel = MethodChannel('miau_remedios/widget');

Future<void> _refreshMedicationWidget() async {
  try {
    await _widgetChannel.invokeMethod<void>('updateWidget');
  } catch (_) {
    debugPrint('Não foi possível atualizar o widget.');
  }
}

/// Every reminder shares these details. `private` keeps the content off the
/// lock screen when Android is set to hide sensitive content: only the app
/// name is shown there. The title and ticker never name the medication.
String _reminderChannel(ReminderMode mode) => mode == ReminderMode.miau
    ? NotificationService.channelId
    : 'medication_reminders_${mode.name}_${mode == ReminderMode.silent ? 'v2' : 'v1'}';

String? _reminderSound(ReminderMode mode) => switch (mode) {
      ReminderMode.miau => 'miau_alerta',
      ReminderMode.alarm => 'miau_alarme',
      ReminderMode.both => 'miau_alarme_com_miau',
      ReminderMode.silent => null,
    };

AndroidNotificationDetails _alarmDetails({
  bool withActions = true,
  bool isTest = false,
  ReminderMode mode = ReminderMode.miau,
}) {
  final sound = _reminderSound(mode);
  return AndroidNotificationDetails(
    _reminderChannel(mode),
    mode == ReminderMode.miau ? 'Alarmes de medicamentos' : mode.label,
    channelDescription: 'Lembretes de medicamentos',
    importance: Importance.max,
    priority: Priority.high,
    fullScreenIntent: mode.isLoud && (withActions || isTest),
    autoCancel: !mode.isLoud,
    playSound: sound != null,
    sound: sound == null ? null : RawResourceAndroidNotificationSound(sound),
    enableVibration: mode != ReminderMode.silent,
    vibrationPattern: mode == ReminderMode.silent
        ? null
        : Int64List.fromList([0, 260, 140, 260]),
    audioAttributesUsage: mode.isLoud
        ? AudioAttributesUsage.alarm
        : AudioAttributesUsage.notification,
    category: mode.isLoud
        ? AndroidNotificationCategory.alarm
        : AndroidNotificationCategory.reminder,
    // FLAG_INSISTENT: Android repeats the sound until the notification
    // is cancelled or the notification shade is opened.
    additionalFlags: mode.isLoud ? Int32List.fromList([4]) : null,
    visibility: NotificationVisibility.private,
    ticker: 'Miau Remédios · Lembrete',
    icon: 'ic_stat_miau',
    actions: withActions
        ? NotificationService._doseActions
        : (isTest && mode.isLoud
            ? const [
                AndroidNotificationAction('miau_test_stop', 'Desligar teste',
                    cancelNotification: true)
              ]
            : null),
  );
}

/// Payload for a dose notification. It carries identifiers only: the name
/// and amount are looked up locally when needed.
String _dosePayload(int medicationId, String time, String dateKey,
        {String kind = 'snooze',
        ReminderMode mode = ReminderMode.miau,
        DateTime? snoozeAt,
        int? occurrenceUtc}) =>
    jsonEncode({
      'medicationId': medicationId,
      'scheduledTime': time,
      'dateKey': dateKey,
      if (occurrenceUtc != null) 'occurrenceUtc': occurrenceUtc,
      'kind': kind,
      'reminderMode': mode.name,
      'alarmUi': 2,
      if (snoozeAt != null) 'snoozeAt': snoozeAt.toUtc().toIso8601String(),
    });

String _inferDoseDateKey(String scheduledTime, DateTime now) {
  final parts = scheduledTime.split(':');
  final scheduledMinutes = int.parse(parts[0]) * 60 + int.parse(parts[1]);
  final currentMinutes = now.hour * 60 + now.minute;
  final doseDate = currentMinutes < scheduledMinutes
      ? now.subtract(const Duration(days: 1))
      : now;
  return civilDateKey(doseDate);
}

/// Reads the medication label saved by the app, for notifications created
/// while the app is closed. Returns null when it is not available.
Future<String?> _savedMedicationLabel(int medicationId) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(MedicationStore.medicationsKey);
    if (raw == null) return null;
    for (final entry in jsonDecode(raw) as List) {
      final data = entry as Map<String, dynamic>;
      if (data['id'] == medicationId) {
        return '${data['name']} · ${data['amount']}';
      }
    }
  } catch (_) {
    debugPrint('Não foi possível ler o medicamento salvo.');
  }
  return null;
}

@pragma('vm:entry-point')
void notificationBackgroundResponse(NotificationResponse response) async {
  if (response.actionId != NotificationService._actionSnooze) return;
  final raw = response.payload;
  if (raw == null || raw.isEmpty) return;

  try {
    WidgetsFlutterBinding.ensureInitialized();
    DartPluginRegistrant.ensureInitialized();
    final data = jsonDecode(raw) as Map<String, dynamic>;
    final medicationId = (data['medicationId'] as num?)?.toInt();
    final scheduledTime = data['scheduledTime'] as String?;
    if (medicationId == null || scheduledTime == null) return;
    final dateKey = data['dateKey'] as String? ??
        _inferDoseDateKey(scheduledTime, DateTime.now());
    final occurrenceUtc = data['occurrenceUtc'] as int?;

    await configureLocalTimezone();
    final plugin = FlutterLocalNotificationsPlugin();
    await plugin.initialize(const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    ));
    final label = await _savedMedicationLabel(medicationId);
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final saved =
        (jsonDecode(prefs.getString(MedicationStore.medicationsKey) ?? '[]')
                as List)
            .map((entry) =>
                Medication.fromJson(Map<String, dynamic>.from(entry as Map)))
            .where((m) => m.id == medicationId)
            .firstOrNull;
    if (saved == null ||
        !saved.hasOccurrence(dateKey, scheduledTime, occurrenceUtc)) {
      return;
    }
    final records =
        jsonDecode(prefs.getString(MedicationStore._historyKey) ?? '[]')
            as List;
    if (records.any((r) =>
        DoseRecord.fromJson(Map<String, dynamic>.from(r as Map)).identity ==
        doseIdentity(medicationId, dateKey, scheduledTime, occurrenceUtc))) {
      return;
    }
    final mode = saved.reminderMode;
    final at = tz.TZDateTime.now(tz.local).add(const Duration(minutes: 15));
    final id = snoozeAlarmId(medicationId, scheduledTime, dateKey,
        occurrenceUtc: occurrenceUtc);
    await NotificationService.ensurePendingCapacity(plugin, id,
        expectedDoseIdentity:
            doseIdentity(medicationId, dateKey, scheduledTime, occurrenceUtc));
    await plugin.zonedSchedule(
      id,
      'Miau Remédios · Lembrete adiado',
      label == null
          ? 'Dose prevista para $scheduledTime'
          : '$label · horário previsto $scheduledTime',
      at,
      NotificationDetails(android: _alarmDetails(mode: mode)),
      payload: _dosePayload(medicationId, scheduledTime, dateKey,
          mode: mode, snoozeAt: at, occurrenceUtc: occurrenceUtc),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
    );
  } catch (_) {
    debugPrint('Falha ao adiar dose pela notificação.');
    try {
      await FlutterLocalNotificationsPlugin().show(
          900000002,
          'Miau Remédios · Adiamento não confirmado',
          'Abra o app para conferir o lembrete. Utilize um aviso alternativo.',
          NotificationDetails(android: _alarmDetails(withActions: false)));
    } catch (_) {
      debugPrint('Não foi possível exibir o aviso de falha.');
    }
  }
}

class NotificationAccess {
  static Future<bool> notificationsEnabled() async {
    final plugin = notifications.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    return await plugin?.areNotificationsEnabled() ?? false;
  }

  static Future<bool> exactAlarmsEnabled() async {
    final plugin = notifications.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    return await plugin?.canScheduleExactNotifications() ?? false;
  }

  static Future<void> openSettings() async {
    await _notificationSettingsChannel
        .invokeMethod<void>('openNotificationSettings');
  }
}

class NotificationService {
  static Future<void>? _initializing;
  static Future<AlarmPlan?>? _reconciling;
  static bool _reconcileAgain = false;
  static final _pendingResponses = <NotificationResponse>[];
  static bool _processingResponses = false;
  static String? _activeResponseKey;
  static final _pendingAlarms = <NotificationResponse>[];
  static bool _presentingAlarms = false;
  static String? _activeAlarmKey;

  static String _responseKey(NotificationResponse response) =>
      '${response.id}:${response.payload}:${response.actionId}';
  static const channelId = 'medication_reminders_v6';
  static const _actionTaken = 'miau_dose_taken';
  static const _actionSkipped = 'miau_dose_skipped';
  static const _actionSnooze = 'miau_dose_snooze';

  /// Result of the last reconciliation, for the warning on the home screen.
  static final lastPlan = ValueNotifier<AlarmPlan?>(null);

  /// Zone name used for the last plan.
  static String timezoneName = 'UTC';

  static void handleNotificationResponse(NotificationResponse response) {
    final key = _responseKey(response);
    if (_activeResponseKey == key ||
        _activeAlarmKey == key ||
        _pendingResponses.any((r) => _responseKey(r) == key) ||
        _pendingAlarms.any((r) => _responseKey(r) == key)) {
      return;
    }
    if (response.notificationResponseType ==
        NotificationResponseType.selectedNotification) {
      _pendingAlarms.add(response);
    } else {
      _pendingResponses.add(response);
    }
    processPendingResponse().catchError((Object error) {
      debugPrint('Falha ao processar ação da notificação.');
    });
  }

  static Future<void> processPendingResponse() async {
    if (!store.isLoaded) return;
    // Route lifetimes must not block mutations for other notifications.
    _presentPendingAlarms().catchError((Object error) {
      debugPrint('Falha ao apresentar despertador.');
    });
    if (_processingResponses) return;
    _processingResponses = true;
    try {
      while (_pendingResponses.isNotEmpty) {
        final response = _pendingResponses.removeAt(0);
        _activeResponseKey = _responseKey(response);
        try {
          await store.handleNotificationAction(response);
        } catch (_) {
          debugPrint('Não foi possível processar esta ação de lembrete.');
        }
      }
    } finally {
      _activeResponseKey = null;
      _processingResponses = false;
    }
  }

  static Future<void> _presentPendingAlarms() async {
    if (_presentingAlarms || _alarmNavigatorKey.currentState == null) return;
    _presentingAlarms = true;
    try {
      while (_pendingAlarms.isNotEmpty) {
        final response = _pendingAlarms.removeAt(0);
        _activeAlarmKey = _responseKey(response);
        try {
          await _openAlarmScreen(response);
        } catch (_) {
          debugPrint('Não foi possível apresentar este despertador.');
        }
      }
    } finally {
      _activeAlarmKey = null;
      _presentingAlarms = false;
    }
  }

  static Future<void> _openAlarmScreen(NotificationResponse response) async {
    final data = jsonDecode(response.payload ?? '{}') as Map<String, dynamic>;
    if (!ReminderMode.fromStorage(data['reminderMode']).isLoud) return;
    final id = response.id;
    if (data['kind'] == 'test') {
      final test = ReminderTestRequest.tryParse(id, data);
      if (test == null || id == null || !test.mode.isLoud) return;
      await _alarmNavigatorKey.currentState?.push<void>(PageRouteBuilder<void>(
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (_, animation, secondaryAnimation) =>
            _AlarmScreen.test(id: id, mode: test.mode),
      ));
      return;
    }
    final medicationId = data['medicationId'] as int?;
    final time = data['scheduledTime'] as String?;
    if (id == null || medicationId == null || time == null) return;
    final date =
        data['dateKey'] as String? ?? _inferDoseDateKey(time, DateTime.now());
    final occurrenceUtc = data['occurrenceUtc'] as int?;
    final medication =
        store.items.where((m) => m.id == medicationId).firstOrNull;
    if (medication == null ||
        !medication.reminderMode.isLoud ||
        !medication.hasOccurrence(date, time, occurrenceUtc) ||
        store.recordFor(medication, DateTime.parse(date), time,
                occurrenceUtc: occurrenceUtc) !=
            null) {
      await _alarmUiChannel.invokeMethod<void>('dismissDisplayed', id);
      return;
    }
    await _alarmNavigatorKey.currentState?.push<void>(PageRouteBuilder<void>(
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (_, animation, secondaryAnimation) => _AlarmScreen(
          id: id,
          medicationId: medicationId,
          time: time,
          dateKey: date,
          occurrenceUtc: occurrenceUtc),
    ));
  }

  static List<AndroidNotificationAction> get _doseActions => [
        const AndroidNotificationAction(
          _actionTaken,
          'Tomei',
          showsUserInterface: true,
          cancelNotification: true,
        ),
        const AndroidNotificationAction(
          _actionSkipped,
          'Pulei',
          showsUserInterface: true,
          cancelNotification: true,
        ),
        const AndroidNotificationAction(
          _actionSnooze,
          'Adiar',
          showsUserInterface: false,
          cancelNotification: true,
        ),
      ];

  static Future<void> scheduleSnooze(
      Medication medication, String time, String dateKey, int minutes,
      {int? occurrenceUtc}) async {
    try {
      await initialize();
      if (!await NotificationAccess.notificationsEnabled() ||
          !await NotificationAccess.exactAlarmsEnabled()) {
        throw const SnoozeFailure(SnoozeFailureKind.permission);
      }
      await _scheduleSnoozeAt(medication, time, dateKey,
          tz.TZDateTime.now(tz.local).add(Duration(minutes: minutes)),
          occurrenceUtc: occurrenceUtc);
    } on SnoozeFailure {
      rethrow;
    } catch (_) {
      throw const SnoozeFailure(SnoozeFailureKind.scheduling);
    }
  }

  static Future<void> _scheduleSnoozeAt(
      Medication medication, String time, String dateKey, tz.TZDateTime at,
      {int? occurrenceUtc}) async {
    final id = snoozeAlarmId(medication.id, time, dateKey,
        occurrenceUtc: occurrenceUtc);
    await ensurePendingCapacity(notifications, id,
        expectedDoseIdentity:
            doseIdentity(medication.id, dateKey, time, occurrenceUtc));
    await notifications.zonedSchedule(
      id,
      'Miau Remédios · Lembrete adiado',
      '${medication.name} · ${medication.amount} · horário previsto $time',
      at,
      NotificationDetails(
          android: _alarmDetails(mode: medication.reminderMode)),
      payload: _dosePayload(medication.id, time, dateKey,
          mode: medication.reminderMode,
          snoozeAt: at,
          occurrenceUtc: occurrenceUtc),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
    );
  }

  /// Count all plugin alarms, not only the ones in the current plan.
  /// The remaining 100 slots below the commonly observed Android limit are
  /// reserved for native widget/maintenance work and platform variance.
  static Future<void> ensurePendingCapacity(
      FlutterLocalNotificationsPlugin plugin, int id,
      {String? expectedDoseIdentity}) async {
    final pending = await plugin.pendingNotificationRequests();
    if (expectedDoseIdentity != null) {
      for (final request in pending.where((p) => p.id == id)) {
        final data =
            jsonDecode(request.payload ?? '{}') as Map<String, dynamic>;
        final existing = doseIdentity(
            data['medicationId'] as int,
            data['dateKey'] as String,
            data['scheduledTime'] as String,
            data['occurrenceUtc'] as int?);
        if (existing != expectedDoseIdentity) {
          throw StateError(
              'Já existe outro adiamento com este identificador. Nenhum lembrete foi substituído.');
        }
      }
    }
    if (!pending.any((p) => p.id == id) &&
        pending.length >= defaultAlarmBudget) {
      throw StateError(
          'Limite global de lembretes atingido; nenhum novo alarme foi confirmado.');
    }
  }

  static Future<int> reservedPendingCount() async {
    await initialize();
    final pending = await notifications.pendingNotificationRequests();
    return pending.where((p) => !isManagedAlarmId(p.id)).length;
  }

  /// Makes the scheduled alarms match [medications] and [history]:
  /// schedules what is missing or changed, then cancels what became
  /// obsolete. Nothing is cancelled before the new alarms are in place, and
  /// valid alarms are kept if scheduling fails. Concurrent calls are merged.
  static Future<AlarmPlan?> reconcile(
      List<Medication> medications, List<DoseRecord> history) async {
    if (_reconciling != null) {
      _reconcileAgain = true;
      return _reconciling;
    }
    final run = () async {
      AlarmPlan? plan;
      do {
        _reconcileAgain = false;
        plan = await _reconcileOnce(medications, history);
      } while (_reconcileAgain);
      return plan;
    }();
    _reconciling = run;
    try {
      return await run;
    } finally {
      _reconciling = null;
    }
  }

  static Future<AlarmPlan> _reconcileOnce(
      List<Medication> medications, List<DoseRecord> history) async {
    await initialize();
    final androidPlugin = notifications.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (await androidPlugin?.canScheduleExactNotifications() != true) {
      throw StateError(
        'O Android ainda não autorizou alarmes exatos. Abra Configurações > Aplicativos > Miau Remédios > Alarmes e lembretes, habilite o acesso e tente novamente.',
      );
    }
    final handled = {for (final record in history) record.identity};
    final pending = await notifications.pendingNotificationRequests();
    final plan = planAlarms(
      medications: [
        for (final m in medications) m.toAlarmMedication(DateTime.now())
      ],
      handled: handled,
      now: tz.TZDateTime.now(tz.local),
      reservedPending:
          pending.where((p) => !isManagedAlarmId(p.id)).length + snoozeHeadroom,
    );
    final desired = {for (final alarm in plan.alarms) alarm.id: alarm};
    final pendingPayload = {for (final p in pending) p.id: p.payload};

    final modes = {for (final m in medications) m.id: m.reminderMode};
    var failures = 0;
    // At capacity, reclaim only obsolete managed IDs before adding new ones.
    // Prioritize main alarms; never evict a retained snooze or a wanted alarm.
    final reclaimable = pending
        .where((p) => isManagedAlarmId(p.id) && !desired.containsKey(p.id))
        .toList()
      ..sort((a, b) => (b.id >= followUpIdStart ? 1 : 0)
          .compareTo(a.id >= followUpIdStart ? 1 : 0));
    final reclaimed = <int>{};
    for (final alarm in plan.alarms) {
      final selected =
          modes[alarm.payload['medicationId']] ?? ReminderMode.miau;
      // Follow-ups stay brief (or silent) instead of repeatedly sounding
      // the alarm for an old dose. The window notice keeps its own sound.
      final mode = alarm.kind == AlarmKind.followUp && selected.isLoud
          ? ReminderMode.miau
          : selected;
      final payload = jsonEncode(
          {...alarm.payload, 'reminderMode': mode.name, 'alarmUi': 2});
      if (pendingPayload[alarm.id] == payload) continue;
      try {
        final current = await notifications.pendingNotificationRequests();
        if (!current.any((p) => p.id == alarm.id) &&
            current.length >= defaultAlarmBudget &&
            reclaimable.isNotEmpty) {
          final stale = reclaimable.removeAt(0);
          await notifications.cancel(stale.id);
          reclaimed.add(stale.id);
        }
        await ensurePendingCapacity(notifications, alarm.id);
        await notifications.zonedSchedule(
          alarm.id,
          alarm.title,
          alarm.body,
          alarm.at,
          NotificationDetails(
              android: _alarmDetails(
                  withActions: alarm.kind != AlarmKind.windowEnd, mode: mode)),
          payload: payload,
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
          matchDateTimeComponents:
              alarm.kind == AlarmKind.daily ? DateTimeComponents.time : null,
        );
      } catch (_) {
        failures++;
      }
    }
    if (failures > 0) {
      // Keep whatever is still scheduled; a later reconciliation retries.
      lastPlan.value = AlarmPlan(
          alarms: plan.alarms,
          windowDays: plan.windowDays,
          droppedMain: plan.droppedMain + failures,
          droppedFollowUps: plan.droppedFollowUps,
          coveredUntil: null);
      throw StateError('Não foi possível agendar $failures lembrete(s).');
    }

    final activeIds = {for (final m in medications) m.id};
    bool obsolete(int id, String? payload) {
      if (desired.containsKey(id)) return false;
      Map<String, dynamic>? data;
      try {
        if (payload != null && payload.isNotEmpty) {
          data = jsonDecode(payload) as Map<String, dynamic>;
        }
      } catch (_) {
        data = null;
      }
      final medicationId = (data?['medicationId'] as num?)?.toInt();
      if (isSnoozeAlarmId(id)) {
        // A snooze stays until its dose is handled or its medication removed.
        if (medicationId == null) return false;
        final utc = data?['occurrenceUtc'] as int?;
        final key = doseIdentity(
            medicationId,
            data?['dateKey'] as String? ?? '',
            data?['scheduledTime'] as String? ?? '',
            utc);
        final medication =
            medications.where((m) => m.id == medicationId).firstOrNull;
        final date = DateTime.tryParse(data?['dateKey'] as String? ?? '');
        return medication == null ||
            date == null ||
            !medication.hasOccurrence(data?['dateKey'] as String,
                data?['scheduledTime'] as String? ?? '', utc) ||
            handled.contains(key);
      }
      // Managed ranges, plus alarms of older versions identified by payload.
      return isManagedAlarmId(id) || medicationId != null;
    }

    for (final request in pending) {
      if (reclaimed.contains(request.id)) continue;
      if (obsolete(request.id, request.payload)) {
        await notifications.cancel(request.id);
      } else if (isSnoozeAlarmId(request.id)) {
        try {
          final data =
              jsonDecode(request.payload ?? '{}') as Map<String, dynamic>;
          final med = medications
              .where((m) => m.id == data['medicationId'])
              .firstOrNull;
          final at = DateTime.tryParse(data['snoozeAt'] as String? ?? '');
          if (med != null &&
              at != null &&
              at.isAfter(DateTime.now()) &&
              data['reminderMode'] != med.reminderMode.name) {
            await _scheduleSnoozeAt(med, data['scheduledTime'] as String,
                data['dateKey'] as String, tz.TZDateTime.from(at, tz.local),
                occurrenceUtc: data['occurrenceUtc'] as int?);
          }
        } catch (_) {
          debugPrint(
              'Não foi possível atualizar um adiamento; será tentado novamente.');
        }
      }
    }
    // Versions up to 1.0.13 used the medication ID itself for the alarm, and
    // later ones a hash over the whole int range. Those may lack a payload.
    for (final m in medications) {
      final legacyIds = {
        m.id,
        for (final time in m.times) legacyMedicationAlarmId(m.id, time),
      };
      for (final id in legacyIds) {
        if (pendingPayload.containsKey(id) && !desired.containsKey(id)) {
          await notifications.cancel(id);
        }
      }
    }
    // Notifications already in the tray leave it only when their dose was
    // handled or their medication removed; a pending dose stays visible.
    try {
      final shown = await notifications.getActiveNotifications();
      for (final notification in shown) {
        final id = notification.id;
        if (id == null || (!isManagedAlarmId(id) && !isSnoozeAlarmId(id))) {
          continue;
        }
        Map<String, dynamic> data;
        try {
          data = jsonDecode(notification.payload ?? '') as Map<String, dynamic>;
        } catch (_) {
          continue;
        }
        final medicationId = (data['medicationId'] as num?)?.toInt();
        final time = data['scheduledTime'] as String?;
        if (medicationId == null || time == null) continue;
        final dateKey = data['dateKey'] as String? ??
            _inferDoseDateKey(time, DateTime.now());
        if (!activeIds.contains(medicationId) ||
            handled.contains(doseIdentity(
                medicationId, dateKey, time, data['occurrenceUtc'] as int?))) {
          // Cancel only the displayed notification if its ID is scheduled again.
          if (desired.containsKey(id)) {
            try {
              await _alarmUiChannel.invokeMethod<void>('dismissDisplayed', id);
            } catch (_) {
              // Headless reconciliation has no Activity; keep the future alarm.
            }
          } else {
            await notifications.cancel(id);
          }
        }
      }
    } catch (_) {
      debugPrint('Não foi possível verificar notificações já exibidas.');
    }
    lastPlan.value = plan;
    return plan;
  }

  static Future<void> initialize() async {
    try {
      await (_initializing ??= _initialize());
    } catch (_) {
      // Não mantém uma Future com falha em cache: permite tentar novamente
      // quando o usuário reabrir a tela ou solicitar a permissão outra vez.
      _initializing = null;
      rethrow;
    }
  }

  static Future<void> _initialize() async {
    timezoneName = await configureLocalTimezone();
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const settings = InitializationSettings(android: android);
    await notifications.initialize(
      settings,
      onDidReceiveNotificationResponse: handleNotificationResponse,
      onDidReceiveBackgroundNotificationResponse:
          notificationBackgroundResponse,
    );
    final androidPlugin = notifications.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    // Um ID novo cria um canal novo no Android, permitindo aplicar o som Miau
    // mesmo quando canais anteriores já haviam sido criados sem som próprio.
    final channel = AndroidNotificationChannel(
      channelId,
      'Alarmes de medicamentos',
      description: 'Lembretes diários com som Miau e vibração',
      importance: Importance.max,
      playSound: true,
      sound: const RawResourceAndroidNotificationSound('miau_alerta'),
      enableVibration: true,
      vibrationPattern: Int64List.fromList([0, 260, 140, 260]),
      audioAttributesUsage: AudioAttributesUsage.notification,
    );
    await androidPlugin?.createNotificationChannel(channel);
    for (final mode
        in ReminderMode.values.where((m) => m != ReminderMode.miau)) {
      final sound = _reminderSound(mode);
      await androidPlugin?.createNotificationChannel(AndroidNotificationChannel(
        _reminderChannel(mode),
        mode.label,
        importance: Importance.max,
        playSound: sound != null,
        sound:
            sound == null ? null : RawResourceAndroidNotificationSound(sound),
        enableVibration: mode != ReminderMode.silent,
        audioAttributesUsage: mode.isLoud
            ? AudioAttributesUsage.alarm
            : AudioAttributesUsage.notification,
      ));
    }
    // A permissão é solicitada pela interface após a primeira tela carregar.
  }

  /// Re-reads the device zone. Returns true when it changed since the last
  /// plan, so callers know alarms must be replanned.
  static Future<bool> refreshTimezone() async {
    final previous = timezoneName;
    timezoneName = await configureLocalTimezone();
    return previous != timezoneName;
  }

  static Future<void> showTestNotification({required ReminderMode mode}) async {
    await initialize();
    if (!await NotificationAccess.notificationsEnabled() ||
        !await NotificationAccess.exactAlarmsEnabled()) {
      throw StateError('Permita notificações e alarmes exatos.');
    }
    // ID zero is reserved for tests, outside all medication alarm ranges.
    final request = ReminderTestRequest(mode);
    await notifications.cancel(ReminderTestRequest.notificationId);
    await ensurePendingCapacity(
        notifications, ReminderTestRequest.notificationId);
    await notifications.zonedSchedule(
      ReminderTestRequest.notificationId,
      'Miau Remédios · Teste',
      'Teste: ${mode.label}',
      tz.TZDateTime.now(tz.local).add(const Duration(seconds: 10)),
      NotificationDetails(
          android: _alarmDetails(withActions: false, isTest: true, mode: mode)),
      payload: jsonEncode(request.toJson()),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
    );
  }

  static Future<void> cancel(int id) => notifications.cancel(id);
}
