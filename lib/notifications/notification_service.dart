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

@pragma('vm:entry-point')
void notificationBackgroundResponse(NotificationResponse response) async {
  if (response.actionId != NotificationService._actionSnooze) return;
  final raw = response.payload;
  if (raw == null || raw.isEmpty) return;

  try {
    WidgetsFlutterBinding.ensureInitialized();
    final data = jsonDecode(raw) as Map<String, dynamic>;
    final medicationId = data['medicationId'] as int?;
    final scheduledTime = data['scheduledTime'] as String?;
    final medicationName = data['medicationName'] as String?;
    final amount = data['amount'] as String?;
    if (medicationId == null ||
        scheduledTime == null ||
        medicationName == null ||
        amount == null) {
      return;
    }

    var dateKey = data['dateKey'] as String?;
    if (dateKey == null) {
      final now = DateTime.now();
      final parts = scheduledTime.split(':');
      final scheduledMinutes = int.parse(parts[0]) * 60 + int.parse(parts[1]);
      final currentMinutes = now.hour * 60 + now.minute;
      final doseDate = currentMinutes < scheduledMinutes
          ? now.subtract(const Duration(days: 1))
          : now;
      dateKey = '${doseDate.year.toString().padLeft(4, '0')}-'
          '${doseDate.month.toString().padLeft(2, '0')}-'
          '${doseDate.day.toString().padLeft(2, '0')}';
    }

    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('America/Fortaleza'));
    final plugin = FlutterLocalNotificationsPlugin();
    await plugin.initialize(const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    ));

    final at = tz.TZDateTime.now(tz.local).add(const Duration(minutes: 15));
    final details = NotificationDetails(
        android: AndroidNotificationDetails(
      NotificationService.channelId,
      'Alarmes de medicamentos',
      channelDescription: 'Lembretes diários com som Miau e vibração',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      sound: const RawResourceAndroidNotificationSound('miau_alerta'),
      enableVibration: true,
      vibrationPattern: Int64List.fromList([0, 260, 140, 260]),
      audioAttributesUsage: AudioAttributesUsage.notification,
      category: AndroidNotificationCategory.reminder,
      icon: 'ic_stat_miau',
      actions: NotificationService._doseActions,
    ));
    await plugin.zonedSchedule(
      NotificationService._snoozeId(medicationId, scheduledTime, dateKey),
      'Miau Remédios · Lembrete adiado',
      '$medicationName · $amount · horário previsto $scheduledTime',
      at,
      details,
      payload: jsonEncode({
        'medicationId': medicationId,
        'scheduledTime': scheduledTime,
        'dateKey': dateKey,
        'medicationName': medicationName,
        'amount': amount,
      }),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
    );
  } catch (_) {
    debugPrint('Falha ao adiar dose pela notificação.');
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
  static NotificationResponse? _pendingResponse;
  static const channelId = 'medication_reminders_v6';
  static const _actionTaken = 'miau_dose_taken';
  static const _actionSkipped = 'miau_dose_skipped';
  static const _actionSnooze = 'miau_dose_snooze';

  static void handleNotificationResponse(NotificationResponse response) {
    if (response.actionId == null) return;
    _pendingResponse = response;
    processPendingResponse().catchError((Object error) {
      debugPrint('Falha ao processar ação da notificação.');
    });
  }

  static Future<void> processPendingResponse() async {
    final response = _pendingResponse;
    if (response == null || !store.isLoaded) return;
    _pendingResponse = null;
    await store.handleNotificationAction(response);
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

  static int _followUpId(
      int medicationId, String time, String dateKey, int stage) {
    final value = '$medicationId:$time:$dateKey:$stage';
    var hash = 0x811C9DC5;
    for (final codeUnit in value.codeUnits) {
      hash ^= codeUnit;
      hash = (hash * 0x01000193) & 0x3fffffff;
    }
    return 1000000000 + hash;
  }

  static Future<void> cancelFollowUps(
      int medicationId, String time, String dateKey) async {
    for (final stage in [1, 6, 24]) {
      await notifications
          .cancel(_followUpId(medicationId, time, dateKey, stage));
    }
  }

  static Future<void> cancelMedicationFollowUps(
      int medicationId, List<String> times) async {
    final now = DateTime.now();
    for (final time in times) {
      for (var offset = -1; offset <= 31; offset++) {
        final date =
            DateTime(now.year, now.month, now.day).add(Duration(days: offset));
        await cancelFollowUps(medicationId, time, doseDateKey(date));
      }
    }
  }

  /// Remove lembretes pendentes de horários excluídos ou doses já registradas.
  /// Isso também limpa alarmes órfãos deixados por versões anteriores após
  /// uma alteração de horário.
  static Future<void> cancelObsoleteFollowUps(
    List<Medication> medications,
    List<DoseRecord> history,
  ) async {
    final activeSlots = medications
        .expand((medication) =>
            medication.times.map((time) => '${medication.id}:$time'))
        .toSet();
    final handledSlots = history
        .map((record) =>
            '${record.medicationId}:${record.dateKey}:${record.scheduledTime}')
        .toSet();

    Future<void> cancelIfObsolete(int? id, String? payload) async {
      // A faixa 1.000.000.000–2.073.741.823 é reservada aos follow-ups.
      if (id == null || id < 1000000000 || id > 2073741823) return;
      if (payload == null || payload.isEmpty) return;
      try {
        final data = jsonDecode(payload) as Map<String, dynamic>;
        final medicationId = (data['medicationId'] as num?)?.toInt();
        final time = data['scheduledTime'] as String?;
        final dateKey = data['dateKey'] as String?;
        if (medicationId == null || time == null || dateKey == null) return;

        final slotKey = '$medicationId:$time';
        final handledKey = '$medicationId:$dateKey:$time';
        if (!activeSlots.contains(slotKey) ||
            handledSlots.contains(handledKey)) {
          await notifications.cancel(id);
        }
      } catch (_) {
        debugPrint('Não foi possível verificar o lembrete.');
      }
    }

    final pending = await notifications.pendingNotificationRequests();
    for (final request in pending) {
      await cancelIfObsolete(request.id, request.payload);
    }

    // Notificações que já apareceram na bandeja deixam de ser "pendentes".
    // Limpa também um alerta antigo de horário excluído quando o app reabrir.
    try {
      final active = await notifications.getActiveNotifications();
      for (final notification in active) {
        await cancelIfObsolete(notification.id, notification.payload);
      }
    } catch (_) {
      debugPrint('Não foi possível verificar notificações já exibidas.');
    }
  }

  static int _snoozeId(int medicationId, String time, String dateKey) {
    final value = 'snooze:$medicationId:$time:$dateKey';
    var hash = 0x811C9DC5;
    for (final codeUnit in value.codeUnits) {
      hash ^= codeUnit;
      hash = (hash * 0x01000193) & 0x3fffffff;
    }
    return 200000000 + (hash % 200000000);
  }

  static Future<void> scheduleSnooze(
    Medication medication,
    String time,
    String dateKey,
    int minutes,
  ) async {
    await initialize();
    final id = _snoozeId(medication.id, time, dateKey);
    final at = tz.TZDateTime.now(tz.local).add(Duration(minutes: minutes));
    final details = NotificationDetails(
        android: AndroidNotificationDetails(
      channelId,
      'Alarmes de medicamentos',
      channelDescription: 'Lembretes diários com som Miau e vibração',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      sound: const RawResourceAndroidNotificationSound('miau_alerta'),
      enableVibration: true,
      vibrationPattern: Int64List.fromList([0, 260, 140, 260]),
      audioAttributesUsage: AudioAttributesUsage.notification,
      category: AndroidNotificationCategory.reminder,
      icon: 'ic_stat_miau',
      actions: _doseActions,
    ));
    await notifications.zonedSchedule(
      id,
      'Miau Remédios · Lembrete adiado',
      '${medication.name} · ${medication.amount} · horário previsto $time',
      at,
      details,
      payload: jsonEncode({
        'medicationId': medication.id,
        'scheduledTime': time,
        'dateKey': dateKey,
        'medicationName': medication.name,
        'amount': medication.amount,
      }),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
    );
  }

  static Future<void> completeDose(
      Medication medication, String time, String dateKey) async {
    await cancelFollowUps(medication.id, time, dateKey);
    await notifications.cancel(_snoozeId(medication.id, time, dateKey));
    if (dateKey != doseDateKey(DateTime.now())) return;
    final parts = time.split(':');
    final alarmId = medicationAlarmId(medication.id, time);
    await notifications.cancel(alarmId);
    await scheduleDaily(
      id: alarmId,
      medicationId: medication.id,
      scheduledTime: time,
      name: medication.name,
      amount: medication.amount,
      time: TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1])),
      startTomorrow: true,
    );
  }

  static Future<void> refreshFollowUps(
    List<Medication> medications,
    List<DoseRecord> history,
  ) async {
    await initialize();
    await cancelObsoleteFollowUps(medications, history);
    final now = tz.TZDateTime.now(tz.local);
    final slotCount =
        medications.fold<int>(0, (sum, item) => sum + item.times.length);
    if (slotCount == 0) return;
    if (slotCount > 125) return;
    final daysToSchedule = (400 ~/ (slotCount * 3)).clamp(1, 30);
    for (final medication in medications) {
      for (final time in medication.times) {
        for (var offset = -1; offset <= 3; offset++) {
          final date = DateTime(now.year, now.month, now.day)
              .add(Duration(days: offset));
          await cancelFollowUps(medication.id, time, doseDateKey(date));
        }
        final parts = time.split(':');
        for (var offset = 0; offset < daysToSchedule; offset++) {
          final date = DateTime(now.year, now.month, now.day)
              .add(Duration(days: offset));
          final dateKey = doseDateKey(date);
          final handled = history.any((record) =>
              record.medicationId == medication.id &&
              record.dateKey == dateKey &&
              record.scheduledTime == time);
          if (handled) continue;
          final scheduled = tz.TZDateTime(
            tz.local,
            date.year,
            date.month,
            date.day,
            int.parse(parts[0]),
            int.parse(parts[1]),
          );
          final reminders =
              <({int stage, Duration delay, String title, String body})>[
            (
              stage: 1,
              delay: const Duration(hours: 1),
              title: 'Miau Remédios · Lembrete',
              body:
                  'Você ainda não registrou ${medication.name} (${medication.amount}), previsto para $time.'
            ),
            (
              stage: 6,
              delay: const Duration(hours: 6),
              title: 'Miau Remédios · Dose pendente',
              body:
                  'Já se passaram 6 horas do horário de ${medication.name}. Você tomou essa dose?'
            ),
            (
              stage: 24,
              delay: const Duration(hours: 24, minutes: 1),
              title: 'Miau Remédios · Você esqueceu?',
              body:
                  'Você esqueceu de tomar ${medication.name} no horário $time?'
            ),
          ];
          for (final reminder in reminders) {
            final at = scheduled.add(reminder.delay);
            if (!at.isAfter(now)) continue;
            final details = NotificationDetails(
                android: AndroidNotificationDetails(
              channelId,
              'Alarmes de medicamentos',
              channelDescription: 'Lembretes diários com som Miau e vibração',
              importance: Importance.max,
              priority: Priority.high,
              playSound: true,
              sound: const RawResourceAndroidNotificationSound('miau_alerta'),
              enableVibration: true,
              vibrationPattern: Int64List.fromList([0, 260, 140, 260]),
              audioAttributesUsage: AudioAttributesUsage.notification,
              category: AndroidNotificationCategory.reminder,
              visibility: NotificationVisibility.private,
              ticker: 'Miau Remédios · Dose pendente',
              icon: 'ic_stat_miau',
              actions: _doseActions,
            ));
            await notifications.zonedSchedule(
              _followUpId(medication.id, time, dateKey, reminder.stage),
              reminder.title,
              reminder.body,
              at,
              details,
              payload: jsonEncode({
                'medicationId': medication.id,
                'scheduledTime': time,
                'dateKey': dateKey,
                'medicationName': medication.name,
                'amount': medication.amount,
              }),
              androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
            );
          }
        }
      }
    }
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
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('America/Fortaleza'));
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
    // A permissão é solicitada pela interface após a primeira tela carregar.
  }

  static Future<void> scheduleDaily({
    required int id,
    required int medicationId,
    required String scheduledTime,
    required String name,
    required String amount,
    required TimeOfDay time,
    bool startTomorrow = false,
  }) async {
    await initialize();
    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      time.hour,
      time.minute,
    );
    if (startTomorrow || !scheduled.isAfter(now)) {
      scheduled = tz.TZDateTime(
          tz.local, now.year, now.month, now.day + 1, time.hour, time.minute);
    }
    final androidPlugin = notifications.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final exactAllowed = await androidPlugin?.canScheduleExactNotifications();
    if (exactAllowed != true) {
      throw StateError(
        'O Android ainda não autorizou alarmes exatos. Abra Configurações > Aplicativos > Miau Remédios > Alarmes e lembretes, habilite o acesso e tente novamente.',
      );
    }
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        'Alarmes de medicamentos',
        channelDescription: 'Lembretes diários com som Miau e vibração',
        importance: Importance.max,
        priority: Priority.high,
        playSound: true,
        sound: const RawResourceAndroidNotificationSound('miau_alerta'),
        enableVibration: true,
        vibrationPattern: Int64List.fromList([0, 260, 140, 260]),
        audioAttributesUsage: AudioAttributesUsage.notification,
        category: AndroidNotificationCategory.reminder,
        visibility: NotificationVisibility.public,
        ticker: 'Miau Remédios · Hora do medicamento',
        icon: 'ic_stat_miau',
        actions: _doseActions,
      ),
    );
    // Não usar fallback inexact: para lembretes de medicamento, um atraso
    // silencioso seria pior que informar claramente que falta permissão.
    await notifications.zonedSchedule(
      id,
      'Miau Remédios · Hora do remédio',
      '$name · $amount',
      scheduled,
      details,
      payload: jsonEncode({
        'medicationId': medicationId,
        'scheduledTime': scheduledTime,
        'medicationName': name,
        'amount': amount,
      }),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  static Future<void> showTestNotification() async {
    await initialize();
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        'Alarmes de medicamentos',
        channelDescription: 'Lembretes diários com som Miau e vibração',
        importance: Importance.max,
        priority: Priority.high,
        playSound: true,
        sound: const RawResourceAndroidNotificationSound('miau_alerta'),
        enableVibration: true,
        vibrationPattern: Int64List.fromList([0, 260, 140, 260]),
        icon: 'ic_stat_miau',
        audioAttributesUsage: AudioAttributesUsage.notification,
        category: AndroidNotificationCategory.reminder,
      ),
    );
    await notifications.show(
      0,
      'Miau Remédios · Teste',
      'As notificações estão funcionando neste aparelho.',
      details,
    );
  }

  static Future<void> cancel(int id) => notifications.cancel(id);
}
