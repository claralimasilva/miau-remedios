import 'dart:convert';
import 'miau_account_panel.dart';
import 'miau_account.dart';
import 'health_sync_service.dart';
import 'health_vault.dart';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:intl/date_symbol_data_local.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf/pdf.dart' as pdf;
import 'package:printing/printing.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_ota_update/flutter_ota_update.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

bool get _darkPalette =>
    store.themePreference == 'dark' ||
    (store.themePreference == 'system' &&
        WidgetsBinding.instance.platformDispatcher.platformBrightness ==
            Brightness.dark);
Color get blush =>
    _darkPalette ? const Color(0xFF191419) : const Color(0xFFFFF3F7);
Color get pink =>
    _darkPalette ? const Color(0xFFE58AB2) : const Color(0xFFC0447B);
Color get deepPink =>
    _darkPalette ? const Color(0xFFF0A5C5) : const Color(0xFFAD356B);
Color get ink =>
    _darkPalette ? const Color(0xFFF7EAF0) : const Color(0xFF34232D);
Color get muted =>
    _darkPalette ? const Color(0xFFBDAAB5) : const Color(0xFF927985);
Color get surfaceColor => _darkPalette ? const Color(0xFF29212A) : Colors.white;
Color get softPink =>
    _darkPalette ? const Color(0xFF49303D) : const Color(0xFFF8D7E5);
Color get progressTrack =>
    _darkPalette ? const Color(0xFF49303D) : const Color(0xFFF7DCE7);
Color get alertSurface =>
    _darkPalette ? const Color(0xFF422936) : const Color(0xFFFFE8EF);
Color get alertBorder =>
    _darkPalette ? const Color(0xFF704459) : const Color(0xFFF5C9D8);
Color get disabledSurface =>
    _darkPalette ? const Color(0xFF403640) : const Color(0xFFE9E2E6);

Future<T?> showMiauDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  Color barrierColor = Colors.black54,
  String? barrierLabel,
  bool useRootNavigator = true,
  RouteSettings? routeSettings,
  Offset? anchorPoint,
  bool? requestFocus,
}) {
  return showGeneralDialog<T>(
    context: context,
    pageBuilder: (dialogContext, animation, secondaryAnimation) =>
        builder(dialogContext),
    barrierDismissible: barrierDismissible,
    barrierLabel: barrierLabel ??
        (barrierDismissible
            ? MaterialLocalizations.of(context).modalBarrierDismissLabel
            : null),
    barrierColor: barrierColor,
    transitionDuration: const Duration(milliseconds: 230),
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final pop = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutBack,
        reverseCurve: Curves.easeInBack,
      );
      final tilt = Tween<double>(begin: -0.004, end: 0).animate(
        CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        ),
      );
      return FadeTransition(
        opacity: animation,
        child: RotationTransition(
          turns: tilt,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.78, end: 1).animate(pop),
            child: child,
          ),
        ),
      );
    },
    useRootNavigator: useRootNavigator,
    routeSettings: routeSettings,
    anchorPoint: anchorPoint,
    requestFocus: requestFocus,
  );
}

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

class AppUpdateService {
  static const _releaseApi =
      'https://api.github.com/repos/claralimasilva/miau-remedios/releases/latest';

  static Future<Map<String, String>?> check() async {
    final packageInfo = await PackageInfo.fromPlatform();
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final request = await client
          .getUrl(Uri.parse(_releaseApi))
          .timeout(const Duration(seconds: 10));
      request.headers
          .set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
      request.headers.set(HttpHeaders.userAgentHeader, 'Miau-Remedios-Android');
      final response =
          await request.close().timeout(const Duration(seconds: 10));
      if (response.statusCode != HttpStatus.ok) return null;
      final body = await utf8.decoder
          .bind(response)
          .join()
          .timeout(const Duration(seconds: 10));
      final release = jsonDecode(body) as Map<String, dynamic>;
      final tag = (release['tag_name'] as String? ?? '')
          .replaceFirst(RegExp(r'^[vV]'), '');
      if (tag.isEmpty || !_isNewer(tag, packageInfo.version)) return null;

      final assets = (release['assets'] as List<dynamic>? ?? const []);
      final apk = assets
          .cast<Map<String, dynamic>>()
          .where((asset) =>
              (asset['name'] as String? ?? '').toLowerCase().endsWith('.apk'))
          .firstOrNull;
      final downloadUrl = apk?['browser_download_url'] as String?;
      if (downloadUrl == null || downloadUrl.isEmpty) return null;

      final releaseBody = (release['body'] as String? ?? '').trim();
      final notes = await _releaseNotes(tag, releaseBody);
      return {
        'version': tag,
        'currentVersion': packageInfo.version,
        'notes': notes,
        'downloadUrl': downloadUrl,
      };
    } finally {
      client.close(force: true);
    }
  }

  static Future<String> _releaseNotes(
      String version, String fallbackBody) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      final request = await client
          .getUrl(Uri.parse(
            'https://raw.githubusercontent.com/claralimasilva/miau-remedios/main/CHANGELOG.md',
          ))
          .timeout(const Duration(seconds: 7));
      request.headers.set(HttpHeaders.userAgentHeader, 'Miau-Remedios-Android');
      final response =
          await request.close().timeout(const Duration(seconds: 7));
      if (response.statusCode == HttpStatus.ok) {
        final changelog = await utf8.decoder
            .bind(response)
            .join()
            .timeout(const Duration(seconds: 7));
        final headingPattern = '^## \\[' + RegExp.escape(version) + '\\]';
        final heading =
            RegExp(headingPattern, multiLine: true).firstMatch(changelog);
        if (heading != null) {
          final remaining = changelog.substring(heading.end);
          final nextHeading =
              RegExp(r'^## \[', multiLine: true).firstMatch(remaining);
          final section = remaining
              .substring(
                0,
                nextHeading?.start ?? remaining.length,
              )
              .trim();
          if (section.isNotEmpty) return section;
        }
      }
    } catch (_) {
      debugPrint('Não foi possível ler o CHANGELOG.md.');
    } finally {
      client.close(force: true);
    }
    return _legacyReleaseNotes(fallbackBody);
  }

  static Future<String> _legacyReleaseNotes(String body) async {
    final compare = RegExp(
      r'https://github\.com/claralimasilva/miau-remedios/compare/([^\s)]+)',
    ).firstMatch(body);
    if (compare != null) {
      final apiUrl = Uri.parse(
        'https://api.github.com/repos/claralimasilva/miau-remedios/compare/' +
            compare.group(1)!,
      );
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 6);
      try {
        final request =
            await client.getUrl(apiUrl).timeout(const Duration(seconds: 7));
        request.headers
            .set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
        request.headers
            .set(HttpHeaders.userAgentHeader, 'Miau-Remedios-Android');
        final response =
            await request.close().timeout(const Duration(seconds: 7));
        if (response.statusCode == HttpStatus.ok) {
          final data = jsonDecode(await utf8.decoder
              .bind(response)
              .join()
              .timeout(const Duration(seconds: 7))) as Map<String, dynamic>;
          final commits = (data['commits'] as List<dynamic>? ?? const []);
          final messages = commits
              .map((entry) {
                final commit = entry as Map<String, dynamic>;
                final details = commit['commit'] as Map<String, dynamic>? ?? {};
                return (details['message'] as String? ?? '')
                    .split('\n')
                    .first
                    .trim();
              })
              .where((message) => message.isNotEmpty)
              .toList();
          if (messages.isNotEmpty) {
            return messages.map((message) => '- $message').join('\n');
          }
        }
      } catch (_) {
        // Mantém a interface disponível se a API do GitHub falhar.
      } finally {
        client.close(force: true);
      }
    }
    return body;
  }

  static bool _isNewer(String latest, String installed) {
    List<int> numbers(String value) => value
        .replaceFirst(RegExp(r'^[vV]'), '')
        .split('+')
        .first
        .split('.')
        .map((part) => int.tryParse(part) ?? 0)
        .toList();
    final a = numbers(latest);
    final b = numbers(installed);
    for (var i = 0; i < (a.length > b.length ? a.length : b.length); i++) {
      final left = i < a.length ? a[i] : 0;
      final right = i < b.length ? b[i] : 0;
      if (left != right) return left > right;
    }
    return false;
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _widgetChannel.setMethodCallHandler((call) async {
    if (call.method == 'doseChanged') await store.load();
  });

  // Evita que uma exceção de construção produza apenas uma tela cinza.
  ErrorWidget.builder = (details) {
    debugPrint('Erro ao construir a interface.');
    return Material(
      color: blush,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Não foi possível carregar esta tela. Feche e abra o aplicativo novamente.',
            textAlign: TextAlign.center,
            style: TextStyle(color: ink, fontSize: 16),
          ),
        ),
      ),
    );
  };

  // DateFormat com locale pt_BR precisa que os dados locais sejam carregados.
  try {
    await initializeDateFormatting('pt_BR', null);
  } catch (_) {
    debugPrint('Não foi possível carregar os dados de data pt_BR.');
  }
  runApp(const RemediosApp());

  // As notificações são opcionais para a interface funcionar. Se o plugin
  // falhar em algum aparelho, o app continua abrindo normalmente.
  NotificationService.initialize().catchError((Object error, StackTrace stack) {
    debugPrint('Não foi possível inicializar as notificações.');
  });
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
  }) : times = _normalizeMedicationTimes(times ?? [time]);

  final int id;
  final String name;
  final String amount;

  /// Daily schedule slots, stored as HH:mm. `time` preserves compatibility
  /// with older project code and saved medication records.
  final List<String> times;
  String get time => times.first;
  final String note;
  bool taken;
  String? takenDate;
  double? stockRemaining;
  final String stockUnit;
  final double stockAlertAt;
  final double unitsPerDose;
  final MedicationForm form;

  bool get needsRestock =>
      stockRemaining != null && stockRemaining! <= stockAlertAt;

  String get stockLabel => stockRemaining == null
      ? 'Estoque não cadastrado'
      : '${formatQuantity(stockRemaining!)} $stockUnit';

  double? get estimatedStockDays {
    if (stockRemaining == null) return null;
    final dailyUse = unitsPerDose * times.length;
    if (dailyUse <= 0) return null;
    return stockRemaining! / dailyUse;
  }

  String get stockForecastLabel {
    final days = estimatedStockDays;
    if (days == null) return '';
    if (days < 1) return 'menos de 1 dia';
    return 'aprox. ${days.floor()} dia(s)';
  }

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
      };

  factory Medication.fromJson(Map<String, dynamic> json) => Medication(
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
      );
}

class DoseRecord {
  DoseRecord({
    required this.medicationId,
    required this.medicationName,
    required this.amount,
    required this.scheduledTime,
    required this.dateKey,
    this.takenAt,
    this.coinsAwarded = false,
    this.stockConsumed = 0,
    this.status = 'taken',
  });

  final int medicationId;
  final String medicationName;
  final String amount;
  final String scheduledTime;
  final String dateKey;
  final DateTime? takenAt;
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
        'coinsAwarded': coinsAwarded,
        'stockConsumed': stockConsumed,
        'status': status,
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
        coinsAwarded: json['coinsAwarded'] as bool? ?? false,
        stockConsumed: (json['stockConsumed'] as num?)?.toDouble() ?? 0,
        status: json['status'] as String? ?? 'taken',
      );
}

/// Indica quando o histórico de um dia usa um horário que não pertence
/// mais à agenda atual. Nesse caso, não é seguro inferir doses "sem registro"
/// aplicando retroativamente os horários novos.
bool hasHistoricalScheduleMismatchForDay({
  required Medication medication,
  required Iterable<DoseRecord> records,
  required String dateKey,
}) {
  return records.any((record) =>
      record.medicationId == medication.id &&
      record.dateKey == dateKey &&
      !medication.times.contains(record.scheduledTime));
}

/// Mantém um único registro por dose programada. Em caso de conflito, uma
/// tomada confirmada prevalece sobre estados pendentes; entre tomadas, mantém
/// o horário real mais recente, evitando duplicar métricas nos relatórios.
List<DoseRecord> deduplicateDoseRecords(Iterable<DoseRecord> records) {
  final byDose = <String, DoseRecord>{};
  for (final record in records) {
    final key =
        '${record.medicationId}:${record.dateKey}:${record.scheduledTime}';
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
  for (final medication in medications) {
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
      final observations = records
          .where((record) =>
              record.medicationId == medication.id &&
              record.scheduledTime == scheduledTime &&
              record.status == 'taken' &&
              record.takenAt != null)
          .toList();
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

/// Stable ID for each medication + daily time slot, so every alarm can coexist.
int medicationAlarmId(int medicationId, String time) {
  final value = '$medicationId:$time';
  var hash = 0x811C9DC5;
  for (final codeUnit in value.codeUnits) {
    hash ^= codeUnit;
    hash = (hash * 0x01000193) & 0x7fffffff;
  }
  // Mantém IDs diários abaixo da faixa reservada aos adiamentos (200M+).
  return (hash % 199999999) + 1;
}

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

class MedicationStore extends ChangeNotifier {
  static const _key = 'medications_v1';
  static const _historyKey = 'dose_history_v1';
  static const _profileKey = 'profile_name_v1';
  static const _themeKey = 'theme_preference_v1';
  static const _coinsKey = 'miau_coins_v1';
  static const _ownedKey = 'miau_owned_items_v1';
  static const _equippedKey = 'miau_equipped_item_v1';
  static const _ownedSkinsKey = 'miau_owned_skins_v1';
  static const _equippedSkinKey = 'miau_equipped_skin_v1';
  final List<Medication> items = [];
  final List<DoseRecord> history = [];
  bool isLoaded = false;
  String profileName = '';
  String themePreference = 'system'; // system, light, dark
  int coins = 0;
  Set<String> ownedItems = {'default'};
  String equippedItem = 'default';
  Set<String> ownedSkins = {'default'};
  String equippedSkin = 'default';
  bool get hasProfileName => profileName.trim().isNotEmpty;

  Future<void> setThemePreference(String value) async {
    if (!['system', 'light', 'dark'].contains(value)) return;
    themePreference = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeKey, value);
    notifyListeners();
    await _refreshMedicationWidget();
  }

  Future<void> setProfileName(String value) async {
    final cleaned = value.trim();
    if (cleaned.isEmpty) return;
    profileName = cleaned;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_profileKey, cleaned);
    notifyListeners();
    await _refreshMedicationWidget();
  }

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload(); // Lê também alterações feitas pelo widget nativo.
      profileName = prefs.getString(_profileKey) ?? '';
      themePreference = prefs.getString(_themeKey) ?? 'system';
      coins = prefs.getInt(_coinsKey) ?? 0;
      ownedItems = (prefs.getStringList(_ownedKey) ?? ['default']).toSet();
      equippedItem = prefs.getString(_equippedKey) ?? 'default';
      ownedSkins = (prefs.getStringList(_ownedSkinsKey) ?? ['default']).toSet();
      equippedSkin = prefs.getString(_equippedSkinKey) ?? 'default';
      if (!ownedSkins.contains(equippedSkin)) equippedSkin = 'default';
      var historyNeedsPersistence = false;
      final rawHistory = prefs.getString(_historyKey);
      if (rawHistory != null) {
        final decodedHistory = (jsonDecode(rawHistory) as List)
            .map((entry) => DoseRecord.fromJson(entry as Map<String, dynamic>))
            .toList();
        final normalizedHistory = deduplicateDoseRecords(decodedHistory);
        history
          ..clear()
          ..addAll(normalizedHistory);
        historyNeedsPersistence =
            normalizedHistory.length != decodedHistory.length;
      } else {
        history.clear();
      }

      final raw = prefs.getString(_key);
      if (raw != null) {
        final list = (jsonDecode(raw) as List)
            .map((e) => Medication.fromJson(e))
            .toList();
        items
          ..clear()
          ..addAll(list);

        // Migra somente o estado antigo que ainda existe. Versões anteriores
        // não guardavam histórico diário; portanto, não inventamos datas/horas.
        for (final medication in items) {
          final oldDate = medication.takenDate;
          if (medication.taken &&
              oldDate != null &&
              !history.any((record) =>
                  record.medicationId == medication.id &&
                  record.dateKey == oldDate)) {
            history.add(DoseRecord(
              medicationId: medication.id,
              medicationName: medication.name,
              amount: medication.amount,
              scheduledTime: medication.time,
              dateKey: oldDate,
              takenAt: null,
              coinsAwarded: true,
              stockConsumed: medication.stockRemaining == null
                  ? 0
                  : medication.unitsPerDose,
            ));
            historyNeedsPersistence = true;
          }
        }

        final today = doseDateKey(DateTime.now());
        for (final medication in items) {
          final hasAllToday = medication.times.every((time) => history.any(
              (record) =>
                  record.medicationId == medication.id &&
                  record.dateKey == today &&
                  record.scheduledTime == time &&
                  record.status == 'taken'));
          medication.taken = hasAllToday;
          medication.takenDate = hasAllToday ? today : null;
        }
      }
      if (historyNeedsPersistence) {
        await prefs.setString(
          _historyKey,
          jsonEncode(history.map((record) => record.toJson()).toList()),
        );
      }
    } catch (_) {
      debugPrint('Não foi possível carregar os medicamentos salvos.');
    }
    notifyListeners();
    // Recria os alarmes ao abrir o app, inclusive após reinicialização do aparelho.
    try {
      await NotificationService.initialize();
      for (final medication in items) {
        // Versions up to 1.0.13 used the medication ID for its single alarm.
        await NotificationService.cancel(medication.id);
        for (final time in medication.times) {
          try {
            final parts = time.split(':');
            // Cancela o ID antigo antes de migrar para a faixa sem colisões.
            await NotificationService.cancel(
                legacyMedicationAlarmId(medication.id, time));
            await NotificationService.scheduleDaily(
              id: medicationAlarmId(medication.id, time),
              medicationId: medication.id,
              scheduledTime: time,
              name: medication.name,
              amount: medication.amount,
              time: TimeOfDay(
                  hour: int.parse(parts[0]), minute: int.parse(parts[1])),
            );
          } catch (_) {
            debugPrint('Falha na operação de lembrete.');
          }
        }
      }
      await NotificationService.refreshFollowUps(items, history);
    } catch (_) {
      debugPrint('Falha ao restaurar alarmes.');
    }
    isLoaded = true;
    await _refreshMedicationWidget();
    await NotificationService.processPendingResponse();
  }

  Future<void> _save({bool strict = false}) async {
    final normalizedHistory = deduplicateDoseRecords(history);
    history
      ..clear()
      ..addAll(normalizedHistory);
    final prefs = await SharedPreferences.getInstance();
    Future<void> persist(Future<bool> operation) async {
      if (!await operation && strict) {
        throw StateError('Não foi possível salvar todos os dados.');
      }
    }

    await persist(prefs.setString(
        _key, jsonEncode(items.map((e) => e.toJson()).toList())));
    await persist(prefs.setString(
        _historyKey, jsonEncode(history.map((e) => e.toJson()).toList())));
    await persist(prefs.setString(_profileKey, profileName));
    await persist(prefs.setString(_themeKey, themePreference));
    await persist(prefs.setInt(_coinsKey, coins));
    await persist(prefs.setStringList(_ownedKey, ownedItems.toList()));
    await persist(prefs.setString(_equippedKey, equippedItem));
    await persist(prefs.setStringList(_ownedSkinsKey, ownedSkins.toList()));
    await persist(prefs.setString(_equippedSkinKey, equippedSkin));
    notifyListeners();
    await _refreshMedicationWidget();
  }

  Future<void> add(Medication medication) async {
    items.add(medication);
    await _save();
    for (final time in medication.times) {
      final parts = time.split(':');
      await NotificationService.scheduleDaily(
        id: medicationAlarmId(medication.id, time),
        medicationId: medication.id,
        scheduledTime: time,
        name: medication.name,
        amount: medication.amount,
        time: TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1])),
      );
    }
    await NotificationService.refreshFollowUps(items, history);
  }

  Future<bool> recordDose(
    Medication medication,
    DateTime takenAt, {
    String? scheduledTime,
    String? scheduledDateKey,
  }) async {
    final date = scheduledDateKey ?? doseDateKey(takenAt);
    final doseSlot =
        scheduledTime ?? formatTimeOfDay(TimeOfDay.fromDateTime(takenAt));
    final hasTakenRecord = history.any((record) =>
        record.medicationId == medication.id &&
        record.dateKey == date &&
        record.scheduledTime == doseSlot &&
        record.status == 'taken');
    if (hasTakenRecord) return false;
    history.removeWhere((record) =>
        record.medicationId == medication.id &&
        record.dateKey == date &&
        record.scheduledTime == doseSlot);

    // Toda tomada confirmada pelo usuário, inclusive quando registrada
    // depois da meia-noite, recebe moedas. O histórico impede duplicidade.
    const awardedCoins = true;
    final today = doseDateKey(DateTime.now());
    // Registros retroativos documentam uma tomada passada, mas não podem
    // descontar do estoque atual do aparelho.
    final consumed =
        doseDateKey(takenAt) == today && medication.stockRemaining != null
            ? medication.unitsPerDose
            : 0.0;
    if (consumed > 0 && medication.stockRemaining != null) {
      medication.stockRemaining =
          (medication.stockRemaining! - consumed).clamp(0.0, 1e12).toDouble();
    }
    if (awardedCoins) coins += 5;

    history.add(DoseRecord(
      medicationId: medication.id,
      medicationName: medication.name,
      amount: medication.amount,
      scheduledTime: doseSlot,
      dateKey: date,
      takenAt: takenAt,
      coinsAwarded: awardedCoins,
      stockConsumed: consumed,
    ));
    history.sort((a, b) {
      final dateOrder = b.dateKey.compareTo(a.dateKey);
      if (dateOrder != 0) return dateOrder;
      return (b.takenAt ?? DateTime(1970))
          .compareTo(a.takenAt ?? DateTime(1970));
    });

    if (date == today) {
      medication.taken = medication.times.every((time) => history.any(
          (record) =>
              record.medicationId == medication.id &&
              record.dateKey == today &&
              record.scheduledTime == time &&
              record.status == 'taken'));
      medication.takenDate = medication.taken ? date : null;
    }
    await _save();
    await NotificationService.completeDose(medication, doseSlot, date);
    await NotificationService.refreshFollowUps(items, history);
    return true;
  }

  Future<bool> setDoseStatus(Medication medication, String scheduledTime,
      String dateKey, String status) async {
    if (!['skipped', 'missed'].contains(status)) return false;
    final hasTakenRecord = history.any((record) =>
        record.medicationId == medication.id &&
        record.dateKey == dateKey &&
        record.scheduledTime == scheduledTime &&
        record.status == 'taken');
    if (hasTakenRecord) return false;
    history.removeWhere((record) =>
        record.medicationId == medication.id &&
        record.dateKey == dateKey &&
        record.scheduledTime == scheduledTime);
    history.add(DoseRecord(
      medicationId: medication.id,
      medicationName: medication.name,
      amount: medication.amount,
      scheduledTime: scheduledTime,
      dateKey: dateKey,
      status: status,
    ));
    history.sort((a, b) => b.dateKey.compareTo(a.dateKey));
    await _save();
    await NotificationService.completeDose(medication, scheduledTime, dateKey);
    await NotificationService.refreshFollowUps(items, history);
    return true;
  }

  Future<bool> skipDose(
          Medication medication, String scheduledTime, String dateKey) =>
      setDoseStatus(medication, scheduledTime, dateKey, 'skipped');

  Future<void> snoozeDose(Medication medication, String scheduledTime,
      String dateKey, int minutes) async {
    if (![10, 15, 30].contains(minutes)) return;
    await NotificationService.scheduleSnooze(
        medication, scheduledTime, dateKey, minutes);
  }

  Future<void> handleNotificationAction(NotificationResponse response) async {
    final raw = response.payload;
    if (raw == null || raw.isEmpty) return;
    final data = jsonDecode(raw) as Map<String, dynamic>;
    final medicationId = data['medicationId'] as int?;
    final scheduledTime = data['scheduledTime'] as String?;
    if (medicationId == null || scheduledTime == null) return;
    final medication =
        items.where((item) => item.id == medicationId).firstOrNull;
    if (medication == null) return;
    var dateKey = data['dateKey'] as String?;
    if (dateKey == null) {
      final now = DateTime.now();
      final scheduledParts = scheduledTime.split(':');
      final scheduledMinutes =
          int.parse(scheduledParts[0]) * 60 + int.parse(scheduledParts[1]);
      final currentMinutes = now.hour * 60 + now.minute;
      final doseDate = currentMinutes < scheduledMinutes
          ? now.subtract(const Duration(days: 1))
          : now;
      dateKey = doseDateKey(doseDate);
    }
    if (response.actionId == 'miau_dose_taken') {
      await recordDose(
        medication,
        DateTime.now(),
        scheduledTime: scheduledTime,
        scheduledDateKey: dateKey,
      );
    } else if (response.actionId == 'miau_dose_skipped') {
      await skipDose(medication, scheduledTime, dateKey);
    } else if (response.actionId == 'miau_dose_missed') {
      await setDoseStatus(medication, scheduledTime, dateKey, 'missed');
    } else if (response.actionId == 'miau_dose_snooze') {
      await snoozeDose(medication, scheduledTime, dateKey, 15);
    }
  }

  Future<void> removeDoseRecord(DoseRecord record) async {
    final index = history.indexWhere((item) =>
        item.medicationId == record.medicationId &&
        item.dateKey == record.dateKey &&
        item.scheduledTime == record.scheduledTime &&
        item.takenAt == record.takenAt);
    if (index < 0) return;
    final removed = history.removeAt(index);
    final medication =
        items.where((item) => item.id == removed.medicationId).firstOrNull;
    if (medication != null &&
        medication.stockRemaining != null &&
        removed.stockConsumed > 0) {
      medication.stockRemaining =
          medication.stockRemaining! + removed.stockConsumed;
    }
    if (removed.coinsAwarded) coins = (coins - 5).clamp(0, 1 << 30).toInt();

    final today = doseDateKey(DateTime.now());
    if (medication != null && removed.dateKey == today) {
      final allToday = medication.times.every((time) => history.any((item) =>
          item.medicationId == medication.id &&
          item.dateKey == today &&
          item.scheduledTime == time &&
          item.status == 'taken'));
      medication.taken = allToday;
      medication.takenDate = allToday ? today : null;
    }
    await _save();
    if (medication != null && removed.dateKey == today) {
      final parts = removed.scheduledTime.split(':');
      await NotificationService.cancel(
          medicationAlarmId(medication.id, removed.scheduledTime));
      await NotificationService.scheduleDaily(
        id: medicationAlarmId(medication.id, removed.scheduledTime),
        medicationId: medication.id,
        scheduledTime: removed.scheduledTime,
        name: medication.name,
        amount: medication.amount,
        time: TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1])),
      );
      await NotificationService.refreshFollowUps(items, history);
    }
  }

  Future<void> updateDoseTime(DoseRecord record, DateTime takenAt) async {
    final index = history.indexWhere((item) =>
        item.medicationId == record.medicationId &&
        item.dateKey == record.dateKey &&
        item.scheduledTime == record.scheduledTime &&
        item.takenAt == record.takenAt);
    if (index < 0) return;
    final original = history[index];
    final date = DateTime.parse(original.dateKey);
    history[index] = DoseRecord(
      medicationId: original.medicationId,
      medicationName: original.medicationName,
      amount: original.amount,
      scheduledTime: original.scheduledTime,
      dateKey: original.dateKey,
      takenAt: DateTime(
          date.year, date.month, date.day, takenAt.hour, takenAt.minute),
      coinsAwarded: original.coinsAwarded,
      stockConsumed: original.stockConsumed,
      status: original.status,
    );
    await _save();
  }

  DoseRecord? recordFor(
      Medication medication, DateTime date, String scheduledTime) {
    final key = doseDateKey(date);
    return history
        .where((record) =>
            record.medicationId == medication.id &&
            record.dateKey == key &&
            record.scheduledTime == scheduledTime)
        .firstOrNull;
  }

  Future<void> update(Medication medication) async {
    final index = items.indexWhere((item) => item.id == medication.id);
    if (index < 0) return;
    final previous = items[index];
    await NotificationService.cancel(
        previous.id); // Legacy one-alarm-per-medication ID.
    for (final oldTime in previous.times) {
      await NotificationService.cancel(medicationAlarmId(previous.id, oldTime));
    }
    await NotificationService.cancelMedicationFollowUps(
        previous.id, previous.times);
    items[index] = medication;
    await _save();
    for (final time in medication.times) {
      final parts = time.split(':');
      await NotificationService.scheduleDaily(
        id: medicationAlarmId(medication.id, time),
        medicationId: medication.id,
        scheduledTime: time,
        name: medication.name,
        amount: medication.amount,
        time: TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1])),
      );
    }
    await NotificationService.refreshFollowUps(items, history);
  }

  Future<bool> buyItem(String id, int price) async {
    if (ownedItems.contains(id)) {
      equippedItem = id;
      await _save();
      return true;
    }
    if (coins < price) return false;
    coins -= price;
    ownedItems.add(id);
    equippedItem = id;
    await _save();
    return true;
  }

  Future<bool> buySkin(String id, int price) async {
    if (ownedSkins.contains(id)) {
      equippedSkin = id;
      await _save();
      return true;
    }
    if (coins < price) return false;
    coins -= price;
    ownedSkins.add(id);
    equippedSkin = id;
    await _save();
    return true;
  }

  Future<void> equipSkin(String id) async {
    if (!ownedSkins.contains(id)) return;
    equippedSkin = id;
    await _save();
  }

  List<Medication> get lowStockItems =>
      items.where((item) => item.needsRestock).toList();

  Future<void> delete(Medication medication) async {
    items.removeWhere((e) => e.id == medication.id);
    await NotificationService.cancel(medication.id); // Legacy alarm ID.
    for (final time in medication.times) {
      await NotificationService.cancel(medicationAlarmId(medication.id, time));
    }
    await NotificationService.cancelMedicationFollowUps(
        medication.id, medication.times);
    await _save();
    await NotificationService.refreshFollowUps(items, history);
  }

  int get takenCount {
    final today = doseDateKey(DateTime.now());
    return items.fold<int>(
        0,
        (count, medication) =>
            count +
            medication.times
                .where((time) => history.any((record) =>
                    record.medicationId == medication.id &&
                    record.dateKey == today &&
                    record.scheduledTime == time &&
                    record.status == 'taken'))
                .length);
  }

  int get totalDoseCount =>
      items.fold<int>(0, (sum, item) => sum + item.times.length);

  Map<String, dynamic> createBackupData() => {
        'format': 'miau-remedios-backup',
        'schemaVersion': 1,
        'exportedAt': DateTime.now().toIso8601String(),
        'medications': items.map((item) => item.toJson()).toList(),
        'history': history.map((record) => record.toJson()).toList(),
        'profileName': profileName,
        'themePreference': themePreference,
        'coins': coins,
        'ownedItems': ownedItems.toList(),
        'equippedItem': equippedItem,
        'ownedSkins': ownedSkins.toList(),
        'equippedSkin': equippedSkin,
      };

  Future<void> restoreBackupData(Map<String, dynamic> data,
      {bool requireAlarmSuccess = false}) async {
    if (data['format'] != 'miau-remedios-backup' ||
        data['schemaVersion'] != 1 ||
        data['medications'] is! List ||
        data['history'] is! List) {
      throw const FormatException(
          'Este arquivo não é um backup válido do Miau Remédios.');
    }
    final restoredItems = (data['medications'] as List)
        .map((entry) =>
            Medication.fromJson(Map<String, dynamic>.from(entry as Map)))
        .toList();
    final restoredHistory = (data['history'] as List)
        .map((entry) =>
            DoseRecord.fromJson(Map<String, dynamic>.from(entry as Map)))
        .toList();

    // Validate every preference before touching the current store.
    final restoredProfile = data['profileName'] as String? ?? '';
    final restoredTheme =
        ['system', 'light', 'dark'].contains(data['themePreference'])
            ? data['themePreference'] as String
            : 'system';
    final restoredCoins = (data['coins'] as num?)?.toInt() ?? 0;
    final restoredOwnedItems =
        (data['ownedItems'] as List?)?.cast<String>().toSet() ?? {'default'};
    final restoredEquippedItem = data['equippedItem'] as String? ?? 'default';
    final restoredOwnedSkins =
        (data['ownedSkins'] as List?)?.cast<String>().toSet() ?? {'default'};
    final restoredEquippedSkin = data['equippedSkin'] as String? ?? 'default';
    if (restoredItems.map((item) => item.id).toSet().length !=
        restoredItems.length) {
      throw const FormatException('Medicamentos duplicados.');
    }
    final previousItems = List<Medication>.of(items);
    final previousHistory = List<DoseRecord>.of(history);
    final previous = createBackupData();
    final activeIds = restoredItems
        .expand((item) =>
            item.times.map((time) => medicationAlarmId(item.id, time)))
        .toSet();
    items
      ..clear()
      ..addAll(restoredItems);
    history
      ..clear()
      ..addAll(deduplicateDoseRecords(restoredHistory));
    profileName = restoredProfile;
    themePreference = restoredTheme;
    coins = restoredCoins;
    ownedItems = restoredOwnedItems;
    equippedItem = restoredEquippedItem;
    ownedSkins = restoredOwnedSkins;
    equippedSkin = ownedSkins.contains(restoredEquippedSkin)
        ? restoredEquippedSkin
        : 'default';
    try {
      await _save(strict: true);
    } catch (_) {
      items
        ..clear()
        ..addAll(previousItems);
      history
        ..clear()
        ..addAll(previousHistory);
      profileName = previous['profileName'] as String;
      themePreference = previous['themePreference'] as String;
      coins = previous['coins'] as int;
      ownedItems = (previous['ownedItems'] as List).cast<String>().toSet();
      equippedItem = previous['equippedItem'] as String;
      ownedSkins = (previous['ownedSkins'] as List).cast<String>().toSet();
      equippedSkin = previous['equippedSkin'] as String;
      await _save(strict: true);
      rethrow;
    }

    var alarmsFailed = false;
    // Cancel only obsolete daily slots, not valid snoozes or unrelated alarms.
    for (final medication in previousItems) {
      for (final time in medication.times) {
        final id = medicationAlarmId(medication.id, time);
        if (!activeIds.contains(id)) {
          try {
            await NotificationService.cancel(id);
          } catch (_) {
            alarmsFailed = true;
          }
        }
      }
    }
    for (final medication in items) {
      for (final time in medication.times) {
        final parts = time.split(':');
        try {
          await NotificationService.scheduleDaily(
            id: medicationAlarmId(medication.id, time),
            medicationId: medication.id,
            scheduledTime: time,
            name: medication.name,
            amount: medication.amount,
            time: TimeOfDay(
                hour: int.parse(parts[0]), minute: int.parse(parts[1])),
            startTomorrow: history.any((record) =>
                record.medicationId == medication.id &&
                record.scheduledTime == time &&
                record.dateKey == doseDateKey(DateTime.now())),
          );
        } catch (_) {
          alarmsFailed = true;
          debugPrint('Não foi possível restaurar o alarme.');
        }
      }
    }
    try {
      await NotificationService.refreshFollowUps(items, history);
    } catch (_) {
      alarmsFailed = true;
      debugPrint(
          'Dados restaurados, mas não foi possível recriar todos os lembretes.');
    }
    notifyListeners();
    if (alarmsFailed && requireAlarmSuccess) {
      throw StateError(
          'Dados restaurados; revise os lembretes antes de concluir.');
    }
  }
}

final store = MedicationStore();

class RemediosApp extends StatelessWidget {
  const RemediosApp({super.key});

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: store,
        builder: (context, _) => MaterialApp(
          title: 'Miau Remédios',
          locale: const Locale('pt', 'BR'),
          supportedLocales: const [Locale('pt', 'BR')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          debugShowCheckedModeBanner: false,
          themeMode: store.themePreference == 'dark'
              ? ThemeMode.dark
              : store.themePreference == 'light'
                  ? ThemeMode.light
                  : ThemeMode.system,
          theme: ThemeData(
            useMaterial3: true,
            brightness: Brightness.light,
            scaffoldBackgroundColor: const Color(0xFFFFF3F7),
            colorScheme: ColorScheme.fromSeed(
                seedColor: const Color(0xFFC0447B),
                brightness: Brightness.light,
                surface: const Color(0xFFFFF3F7)),
            fontFamily: 'Roboto',
            appBarTheme: AppBarTheme(
                backgroundColor: Color(0xFFFFF3F7),
                foregroundColor: Color(0xFF34232D),
                elevation: 0),
            cardTheme: const CardThemeData(color: Colors.white),
          ),
          darkTheme: ThemeData(
            useMaterial3: true,
            brightness: Brightness.dark,
            scaffoldBackgroundColor: const Color(0xFF191419),
            colorScheme: ColorScheme.fromSeed(
                seedColor: const Color(0xFFE58AB2),
                brightness: Brightness.dark,
                surface: const Color(0xFF29212A)),
            fontFamily: 'Roboto',
            appBarTheme: AppBarTheme(
                backgroundColor: Color(0xFF191419),
                foregroundColor: Color(0xFFF7EAF0),
                elevation: 0),
            cardTheme: const CardThemeData(color: Color(0xFF29212A)),
          ),
          home: const HomeScreen(),
        ),
      );
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int tab = 0;
  DateTime _historyDate = DateTime.now();
  int _reportDays = 7;
  bool _notificationsEnabled = true;
  bool _exactAlarmsEnabled = true;
  bool _notificationPromptShown = false;

  @override
  void initState() {
    super.initState();
    _loadAndRequestName();
  }

  Future<void> _loadAndRequestName() async {
    await store.load();
    if (!mounted) return;
    if (!store.hasProfileName) {
      await _showFirstLaunchNameDialog();
    }
    if (!mounted) return;
    await _refreshNotificationAccess();
    if (mounted && (!_notificationsEnabled || !_exactAlarmsEnabled)) {
      _showNotificationAccessDialog();
    }

    // A consulta automática acontece em silêncio; somente uma versão nova
    // gera o diálogo de atualização. Falhas de rede não afetam a abertura.
    if (mounted) {
      _checkForUpdatesSilently();
      _checkWeeklyHealthBackup();
    }
  }

  Future<void> _checkWeeklyHealthBackup() async {
    if (!MiauAccount.healthCloudEnabled || !store.isLoaded) return;
    try {
      final account = MiauAccount();
      await account.load();
      final id = account.userId;
      if (id == null) return;
      final vault = HealthVault(id);
      if (!await vault.weeklyEnabled()) return;
      final service = HealthSyncService(
        repository: await account.healthRepository(),
        vault: vault,
        readLocal: store.createBackupData,
        restoreLocal: (data) =>
            store.restoreBackupData(data, requireAlarmSuccess: true),
      );
      await service.synchronizeIfDue(DateTime.now());
    } catch (_) {
      // Local access and reminders never depend on cloud availability.
      debugPrint('Sincronização semanal não concluída.');
    }
  }

  Future<void> _checkForUpdatesSilently() async {
    try {
      final release = await AppUpdateService.check();
      if (!mounted || release == null) return;

      // Aguarda o primeiro frame e eventuais diálogos de permissões/nome.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _showAvailableUpdateDialog(
          version: release['version']!,
          notes: release['notes'] ?? '',
        );
      });
    } catch (_) {
      // A verificação automática é propositalmente silenciosa.
      debugPrint('Verificação automática de atualização ignorada.');
    }
  }

  Future<void> _refreshNotificationAccess() async {
    try {
      final notificationsAllowed =
          await NotificationAccess.notificationsEnabled();
      final exactAllowed = await NotificationAccess.exactAlarmsEnabled();
      if (!mounted) return;
      setState(() {
        _notificationsEnabled = notificationsAllowed;
        _exactAlarmsEnabled = exactAllowed;
      });
    } catch (_) {
      debugPrint('Não foi possível consultar as permissões de notificação.');
    }
  }

  void _showNotificationAccessDialog() {
    if (_notificationPromptShown || !mounted) return;
    _notificationPromptShown = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || (_notificationsEnabled && _exactAlarmsEnabled)) return;
      showMiauDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: blush,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
          title: Text('Ative os lembretes',
              style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
          content: Text(
            'O Miau Remédios precisa de autorização para avisar quando chegar a hora dos medicamentos. Ative as notificações e os alarmes para não perder nenhum horário.',
            style: TextStyle(color: ink),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text('Depois', style: TextStyle(color: muted)),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: pink),
              onPressed: () async {
                Navigator.pop(dialogContext);
                await _requestNotificationAccess();
              },
              icon: const Icon(Icons.notifications_active_outlined),
              label: const Text('Ativar agora'),
            ),
          ],
        ),
      );
    });
  }

  Future<void> _showFirstLaunchNameDialog() async {
    final controller = TextEditingController();
    final formKey = GlobalKey<FormState>();
    await showMiauDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: blush,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        title: Text('Como podemos chamar você?'),
        content: Form(
          key: formKey,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            CatFace(size: 84),
            const SizedBox(height: 12),
            Text('Vamos personalizar seu Miau Remédios!',
                textAlign: TextAlign.center, style: TextStyle(color: muted)),
            const SizedBox(height: 16),
            TextFormField(
              controller: controller,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                  labelText: 'Seu nome', hintText: 'Ex.: Clara'),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Digite seu nome para continuar.'
                  : null,
              onFieldSubmitted: (_) async {
                if (formKey.currentState?.validate() ?? false) {
                  await store.setProfileName(controller.text);
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                }
              },
            ),
          ]),
        ),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: pink),
            onPressed: () async {
              if (!(formKey.currentState?.validate() ?? false)) return;
              await store.setProfileName(controller.text);
              if (dialogContext.mounted) Navigator.pop(dialogContext);
            },
            child: Text('Começar'),
          ),
        ],
      ),
    );
    controller.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final pages = [
          _home(),
          MedicationList(onAdd: _addMedication),
          _history(),
        ];
        return Scaffold(
          body: SafeArea(
              child: Column(
            children: [
              if (!_notificationsEnabled || !_exactAlarmsEnabled)
                _notificationWarningBanner(),
              Expanded(child: pages[tab]),
            ],
          )),
          floatingActionButton: tab == 1
              ? FloatingActionButton(
                  backgroundColor: pink,
                  foregroundColor: Colors.white,
                  onPressed: _addMedication,
                  child: const Icon(Icons.add),
                )
              : null,
          bottomNavigationBar: NavigationBar(
            selectedIndex: tab,
            backgroundColor: surfaceColor,
            indicatorColor: softPink,
            onDestinationSelected: (value) => setState(() => tab = value),
            destinations: const [
              NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home),
                  label: 'Início'),
              NavigationDestination(
                  icon: Icon(Icons.medication_outlined),
                  selectedIcon: Icon(Icons.medication),
                  label: 'Remédios'),
              NavigationDestination(
                  icon: Icon(Icons.calendar_month_outlined),
                  selectedIcon: Icon(Icons.calendar_month),
                  label: 'Histórico'),
            ],
          ),
        );
      },
    );
  }

  Widget _notificationWarningBanner() {
    final missingNotifications = !_notificationsEnabled;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(14, 10, 14, 6),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: alertSurface,
        border: Border.all(color: alertBorder),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.notifications_off_outlined, color: deepPink),
          const SizedBox(width: 10),
          Expanded(
              child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Lembretes desativados',
                  style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
              const SizedBox(height: 3),
              Text(
                missingNotifications
                    ? 'Ative as notificações em Configurações > Aplicativos > Miau Remédios > Notificações.'
                    : 'Ative “Alarmes e lembretes” em Configurações > Aplicativos > Miau Remédios para receber avisos no horário certo.',
                style: TextStyle(color: muted, fontSize: 12),
              ),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 4, children: [
                TextButton(
                  onPressed: _requestNotificationAccess,
                  child: const Text('Tentar ativar'),
                ),
                TextButton(
                  onPressed: () async {
                    try {
                      await NotificationAccess.openSettings();
                    } catch (_) {
                      debugPrint('Não foi possível abrir configurações.');
                    }
                  },
                  child: const Text('Abrir configurações'),
                ),
              ]),
            ],
          )),
        ],
      ),
    );
  }

  Widget _home() {
    final today =
        DateFormat("EEEE, d 'de' MMMM", 'pt_BR').format(DateTime.now());
    final sorted = [...store.items]..sort((a, b) => a.time.compareTo(b.time));
    final scheduleEntries = [
      for (final medication in sorted)
        for (final time in medication.times)
          (medication: medication, time: time),
    ]..sort((a, b) => a.time.compareTo(b.time));
    final next = scheduleEntries
        .where((entry) =>
            store.recordFor(entry.medication, DateTime.now(), entry.time) ==
            null)
        .firstOrNull;
    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 28),
      children: [
        Row(children: [
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text('Oi, ${store.profileName} 🌸',
                    style: TextStyle(
                        fontSize: 29, fontWeight: FontWeight.w800, color: ink)),
                const SizedBox(height: 5),
                Text('${today[0].toUpperCase()}${today.substring(1)}',
                    style: TextStyle(fontSize: 16, color: muted)),
                const SizedBox(height: 4),
                TextButton.icon(
                  onPressed: _openCoinShop,
                  icon: Icon(Icons.monetization_on_outlined, color: pink),
                  label: Text('${store.coins} moedas · Loja',
                      style:
                          TextStyle(color: pink, fontWeight: FontWeight.w700)),
                  style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      alignment: Alignment.centerLeft),
                ),
              ])),
          IconButton(
            tooltip: 'Personalizar nome e alarmes',
            onPressed: _openSettings,
            icon: Icon(Icons.settings_outlined, color: pink),
          ),
          GestureDetector(onTap: _showAbout, child: CatFace(size: 72)),
        ]),
        const SizedBox(height: 24),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
              color: surfaceColor, borderRadius: BorderRadius.circular(28)),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
                '${store.takenCount} de ${store.totalDoseCount} doses tomadas hoje',
                style: TextStyle(
                    fontSize: 17, fontWeight: FontWeight.w700, color: ink)),
            const SizedBox(height: 14),
            ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: LinearProgressIndicator(
                  minHeight: 11,
                  value: store.totalDoseCount == 0
                      ? 0
                      : (store.takenCount / store.totalDoseCount)
                          .clamp(0.0, 1.0),
                  backgroundColor: progressTrack,
                  color: pink,
                )),
          ]),
        ),
        const SizedBox(height: 20),
        if (store.lowStockItems.isNotEmpty) ...[
          _stockAlertCard(store.lowStockItems),
          const SizedBox(height: 20),
        ],
        if (next != null)
          _nextCard(next.medication, next.time)
        else
          _emptyNext(),
        const SizedBox(height: 24),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text('Doses de hoje 🐾',
              style: TextStyle(
                  fontSize: 20, fontWeight: FontWeight.w800, color: ink)),
          TextButton(
              onPressed: () => setState(() => tab = 1),
              child: Text('Ver todas')),
        ]),
        if (sorted.isEmpty)
          const EmptyState(text: 'Nenhum medicamento cadastrado ainda.')
        else
          ...scheduleEntries
              .map((entry) => _doseTile(entry.medication, entry.time)),
      ],
    );
  }

  Widget _stockAlertCard(List<Medication> lowStock) => Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: alertSurface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: alertBorder),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.shopping_bag_outlined, color: deepPink),
            SizedBox(width: 8),
            Text('Atenção ao estoque',
                style: TextStyle(
                  color: ink,
                  fontWeight: FontWeight.w800,
                  fontSize: 17,
                )),
          ]),
          const SizedBox(height: 8),
          ...lowStock.map((m) => Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Row(children: [
                  Expanded(child: Text(m.name, style: TextStyle(color: ink))),
                  Text(
                    m.stockRemaining == 0 ? 'Acabou' : 'Restam ${m.stockLabel}',
                    style:
                        TextStyle(color: deepPink, fontWeight: FontWeight.w700),
                  ),
                ]),
              )),
          const SizedBox(height: 5),
          Text('Considere comprar mais antes de acabar.',
              style: TextStyle(color: muted, fontSize: 12)),
        ]),
      );

  Widget _nextCard(Medication m, String scheduledTime) => Container(
        padding: const EdgeInsets.all(22),
        decoration:
            BoxDecoration(color: pink, borderRadius: BorderRadius.circular(30)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text('Próximo remédio',
                style: TextStyle(color: Color(0xFFFFE5EF), fontSize: 16)),
            CatFace(size: 66),
          ]),
          Text(scheduledTime,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 38,
                  fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(m.name,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 25,
                  fontWeight: FontWeight.w800)),
          Text(m.amount,
              style: const TextStyle(color: Colors.white, fontSize: 17)),
          if (m.note.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text(m.note, style: TextStyle(color: Color(0xFFFFE5EF))),
            ),
          const SizedBox(height: 18),
          Row(children: [
            Expanded(
                child: FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: surfaceColor,
                  foregroundColor: pink,
                  padding: const EdgeInsets.symmetric(vertical: 16)),
              onPressed: () => _handleDoseAction(m, scheduledTime),
              child: Text('Registrar tomada',
                  style: TextStyle(fontWeight: FontWeight.w800)),
            )),
          ]),
        ]),
      );

  Widget _emptyNext() => Container(
        padding: const EdgeInsets.all(22),
        decoration:
            BoxDecoration(color: pink, borderRadius: BorderRadius.circular(30)),
        child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Tudo em dia! 🌷',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 25,
                      fontWeight: FontWeight.w800)),
              SizedBox(height: 6),
              Text('Cadastre um medicamento ou aproveite seu descanso.',
                  style: TextStyle(color: Colors.white)),
            ]),
      );

  Widget _doseTile(Medication m, String scheduledTime) {
    final record = store.recordFor(m, DateTime.now(), scheduledTime);
    final isTaken = record?.status == 'taken';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: BoxDecoration(
          color: surfaceColor, borderRadius: BorderRadius.circular(24)),
      child: Row(children: [
        Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(color: blush, shape: BoxShape.circle),
            child: Icon(Icons.medication_outlined, color: pink, size: 27)),
        const SizedBox(width: 12),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(m.name,
              style: TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w800, color: ink)),
          Text('${m.amount} · $scheduledTime', style: TextStyle(color: muted)),
          if (m.stockRemaining != null)
            Text(
              'Estoque: ${m.stockLabel}',
              style: TextStyle(
                color: m.needsRestock ? deepPink : muted,
                fontSize: 12,
                fontWeight:
                    m.needsRestock ? FontWeight.w700 : FontWeight.normal,
              ),
            ),
        ])),
        Column(mainAxisSize: MainAxisSize.min, children: [
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: isTaken ? disabledSurface : pink,
                foregroundColor: isTaken ? muted : Colors.white),
            onPressed: () => _handleDoseAction(m, scheduledTime),
            child: Text(isTaken
                ? 'Tomado'
                : record?.status == 'skipped'
                    ? 'Pulei'
                    : record?.status == 'missed'
                        ? 'Esquecida'
                        : 'Tomei'),
          ),
          PopupMenuButton<String>(
            enabled: !isTaken,
            tooltip: 'Mais opções para esta dose',
            icon: Icon(Icons.more_horiz, color: muted),
            onSelected: (value) async {
              final dateKey = doseDateKey(DateTime.now());
              if (value == 'skipped' || value == 'missed') {
                await store.setDoseStatus(m, scheduledTime, dateKey, value);
              } else {
                try {
                  await store.snoozeDose(
                      m, scheduledTime, dateKey, int.parse(value));
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                          content: Text('Lembrete adiado por $value minutos.')),
                    );
                  }
                } catch (error) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                          content: Text(
                              'Não foi possível adiar o lembrete: $error')),
                    );
                  }
                }
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                  value: 'skipped', child: Text('Marcar como pulada')),
              PopupMenuItem(
                  value: 'missed', child: Text('Marcar como esquecida')),
              PopupMenuDivider(),
              PopupMenuItem(value: '10', child: Text('Adiar 10 minutos')),
              PopupMenuItem(value: '15', child: Text('Adiar 15 minutos')),
              PopupMenuItem(value: '30', child: Text('Adiar 30 minutos')),
            ],
          ),
        ]),
      ]),
    );
  }

  Future<DateTime?> _chooseTakenDateTime({DateTime? initial}) async {
    final now = DateTime.now();
    var selectedDate = DateTime(
        (initial ?? now).year, (initial ?? now).month, (initial ?? now).day);
    var selectedTime = TimeOfDay.fromDateTime(initial ?? now);
    String? validationMessage;

    return showMiauDialog<DateTime>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          backgroundColor: blush,
          title: Text('Quando você tomou?',
              style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Registre a data e o horário reais da dose.',
                style: TextStyle(color: muted)),
            const SizedBox(height: 14),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.calendar_today_outlined, color: pink),
              title: Text('Data'),
              subtitle: Text(DateFormat('dd/MM/yyyy').format(selectedDate),
                  style: TextStyle(color: ink, fontWeight: FontWeight.w700)),
              onTap: () async {
                final picked = await showDatePicker(
                  context: dialogContext,
                  initialDate: selectedDate,
                  firstDate: DateTime(now.year - 3),
                  lastDate: DateTime(now.year, now.month, now.day),
                  locale: const Locale('pt', 'BR'),
                );
                if (picked != null) {
                  setDialogState(() {
                    selectedDate = picked;
                    validationMessage = null;
                  });
                }
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.access_time, color: pink),
              title: Text('Horário'),
              subtitle: Text(selectedTime.format(dialogContext),
                  style: TextStyle(color: ink, fontWeight: FontWeight.w700)),
              onTap: () async {
                final picked = await showTimePicker(
                    context: dialogContext, initialTime: selectedTime);
                if (picked != null) {
                  setDialogState(() {
                    selectedTime = picked;
                    validationMessage = null;
                  });
                }
              },
            ),
            if (validationMessage != null)
              Align(
                  alignment: Alignment.centerLeft,
                  child: Text(validationMessage!,
                      style: TextStyle(color: Colors.red, fontSize: 12))),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancelar')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: pink),
              onPressed: () {
                final result = DateTime(selectedDate.year, selectedDate.month,
                    selectedDate.day, selectedTime.hour, selectedTime.minute);
                if (result.isAfter(DateTime.now())) {
                  setDialogState(() => validationMessage =
                      'A data e o horário não podem estar no futuro.');
                  return;
                }
                Navigator.pop(dialogContext, result);
              },
              child: const Text('Salvar registro'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleDoseAction(
      Medication medication, String scheduledTime) async {
    final existing = store.recordFor(medication, DateTime.now(), scheduledTime);
    if (existing?.status == 'taken') {
      await store.removeDoseRecord(existing!);
      return;
    }
    final takenAt = await _chooseTakenDateTime();
    if (takenAt == null || !mounted) return;
    final recorded = await store.recordDose(medication, takenAt,
        scheduledTime: scheduledTime);
    if (!recorded && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content:
                Text('Esta dose deste horário já foi registrada nesta data.')),
      );
    }
  }

  Future<void> _addHistoricalDose() async {
    if (store.items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content:
                Text('Cadastre um medicamento antes de registrar uma tomada.')),
      );
      return;
    }
    final medication = await showMiauDialog<Medication>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: blush,
        title: Text('Qual medicamento você tomou?',
            style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
        content: SizedBox(
          width: 360,
          child: ListView(
            shrinkWrap: true,
            children: store.items
                .map((item) => ListTile(
                      leading: Icon(Icons.medication_outlined, color: pink),
                      title: Text(item.name),
                      subtitle:
                          Text('${item.amount} · ${item.times.join(' / ')}'),
                      onTap: () => Navigator.pop(dialogContext, item),
                    ))
                .toList(),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancelar'))
        ],
      ),
    );
    if (medication == null || !mounted) return;
    final scheduledTime = await showMiauDialog<String>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: Text('Qual horário da dose?'),
        children: medication.times
            .map((time) => SimpleDialogOption(
                  onPressed: () => Navigator.pop(dialogContext, time),
                  child: Text(time),
                ))
            .toList(),
      ),
    );
    if (scheduledTime == null || !mounted) return;
    final takenAt = await _chooseTakenDateTime(initial: _historyDate);
    if (takenAt == null || !mounted) return;
    final recorded = await store.recordDose(medication, takenAt,
        scheduledTime: scheduledTime);
    if (!recorded && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content:
                Text('Esta dose deste horário já foi registrada nesta data.')),
      );
    } else if (mounted) {
      setState(() => _historyDate = takenAt);
    }
  }

  Future<void> _editDoseTime(DoseRecord record) async {
    final parsedDate = DateTime.tryParse(record.dateKey) ?? DateTime.now();
    final baseline = record.takenAt ?? parsedDate;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(baseline),
      helpText: 'Horário real da tomada',
      confirmText: 'Salvar',
      cancelText: 'Cancelar',
    );
    if (picked == null || !mounted) return;
    final updated = DateTime(parsedDate.year, parsedDate.month, parsedDate.day,
        picked.hour, picked.minute);
    if (updated.isAfter(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('O horário não pode estar no futuro.')),
      );
      return;
    }
    await store.updateDoseTime(record, updated);
  }

  Future<void> _selectHistoryDate() async {
    final today = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: _historyDate.isAfter(today)
          ? DateTime(today.year, today.month, today.day)
          : DateTime(_historyDate.year, _historyDate.month, _historyDate.day),
      firstDate: DateTime(today.year - 3),
      lastDate: DateTime(today.year, today.month, today.day),
      locale: const Locale('pt', 'BR'),
    );
    if (selected != null) setState(() => _historyDate = selected);
  }

  Widget _historyRecordTile(DoseRecord record) {
    final actual = record.status == 'skipped'
        ? 'Dose pulada'
        : record.status == 'missed'
            ? 'Dose esquecida'
            : record.takenAt == null
                ? 'Horário não registrado na versão anterior'
                : 'Tomado às ${DateFormat('HH:mm').format(record.takenAt!)}';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
          color: surfaceColor, borderRadius: BorderRadius.circular(20)),
      child: Row(children: [
        Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: softPink, shape: BoxShape.circle),
            child: Icon(Icons.medication_outlined, color: deepPink)),
        const SizedBox(width: 12),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(record.medicationName,
              style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
          Text(record.amount, style: TextStyle(color: muted, fontSize: 12)),
          Text('$actual · Horário previsto ${record.scheduledTime}',
              style: TextStyle(color: muted, fontSize: 12)),
        ])),
        if (record.status == 'taken')
          IconButton(
            tooltip: 'Corrigir horário da tomada',
            onPressed: () => _editDoseTime(record),
            icon: Icon(Icons.edit_outlined, color: pink),
          ),
      ]),
    );
  }

  Widget _history() {
    final selectedKey = doseDateKey(_historyDate);
    final dayRecords = store.history
        .where((record) => record.dateKey == selectedKey)
        .toList()
      ..sort((a, b) =>
          (a.takenAt ?? DateTime(1970)).compareTo(b.takenAt ?? DateTime(1970)));

    final today = DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);
    final periodStart = todayDate.subtract(Duration(days: _reportDays - 1));
    final startKey = doseDateKey(periodStart);
    final endKey = doseDateKey(todayDate);
    final periodRecords = store.history
        .where((record) =>
            record.dateKey.compareTo(startKey) >= 0 &&
            record.dateKey.compareTo(endKey) <= 0)
        .toList();
    final takenRecords =
        periodRecords.where((record) => record.status == 'taken').toList();
    final skippedRecords =
        periodRecords.where((record) => record.status == 'skipped').toList();
    final missedRecords =
        periodRecords.where((record) => record.status == 'missed').toList();
    final activeDays =
        takenRecords.map((record) => record.dateKey).toSet().length;
    final average = takenRecords.length / _reportDays;
    final byMedicationTaken = <String, int>{};
    final byMedicationSkipped = <String, int>{};
    final byMedicationMissed = <String, int>{};
    final byMedicationUnrecorded = <String, int>{};
    final byDayTaken = <String, int>{};
    final byDaySkipped = <String, int>{};
    final byDayMissed = <String, int>{};
    final byDayUnrecorded = <String, int>{};

    for (final record in takenRecords) {
      byMedicationTaken.update(record.medicationName, (value) => value + 1,
          ifAbsent: () => 1);
      byDayTaken.update(record.dateKey, (value) => value + 1,
          ifAbsent: () => 1);
    }
    for (final record in skippedRecords) {
      byMedicationSkipped.update(record.medicationName, (value) => value + 1,
          ifAbsent: () => 1);
      byDaySkipped.update(record.dateKey, (value) => value + 1,
          ifAbsent: () => 1);
    }

    for (final record in missedRecords) {
      byMedicationMissed.update(record.medicationName, (value) => value + 1,
          ifAbsent: () => 1);
      byDayMissed.update(record.dateKey, (value) => value + 1,
          ifAbsent: () => 1);
    }

    // Estima doses vencidas sem registro apenas a partir do primeiro registro
    // conhecido de cada medicamento, para evitar presumir horários anteriores.
    for (final medication in store.items) {
      final medicationDates = store.history
          .where((record) => record.medicationId == medication.id)
          .map((record) => record.dateKey)
          .toList()
        ..sort();
      final trackingStart = medicationDates.isEmpty
          ? todayDate
          : DateTime.parse(medicationDates.first);
      final start =
          trackingStart.isAfter(periodStart) ? trackingStart : periodStart;
      for (var day = start;
          !day.isAfter(todayDate);
          day = day.add(const Duration(days: 1))) {
        final key = doseDateKey(day);
        if (hasHistoricalScheduleMismatchForDay(
          medication: medication,
          records: store.history,
          dateKey: key,
        )) {
          // Há registros feitos na agenda antiga; não inventamos pendências
          // usando os horários atuais para esse dia.
          continue;
        }
        for (final time in medication.times) {
          final parts = time.split(':');
          final due = DateTime(day.year, day.month, day.day,
              int.parse(parts[0]), int.parse(parts[1]));
          if (!due.isBefore(today)) continue;
          final record = store.history
              .where((item) =>
                  item.medicationId == medication.id &&
                  item.dateKey == key &&
                  item.scheduledTime == time)
              .firstOrNull;
          if (record != null) continue;
          byMedicationUnrecorded.update(medication.name, (value) => value + 1,
              ifAbsent: () => 1);
          byDayUnrecorded.update(key, (value) => value + 1, ifAbsent: () => 1);
        }
      }
    }

    final medicationNames = <String>{
      ...byMedicationTaken.keys,
      ...byMedicationSkipped.keys,
      ...byMedicationMissed.keys,
      ...byMedicationUnrecorded.keys,
    }.toList();
    medicationNames.sort((a, b) {
      final aTotal = (byMedicationTaken[a] ?? 0) +
          (byMedicationSkipped[a] ?? 0) +
          (byMedicationMissed[a] ?? 0) +
          (byMedicationUnrecorded[a] ?? 0);
      final bTotal = (byMedicationTaken[b] ?? 0) +
          (byMedicationSkipped[b] ?? 0) +
          (byMedicationMissed[b] ?? 0) +
          (byMedicationUnrecorded[b] ?? 0);
      return bTotal.compareTo(aTotal);
    });

    final activityBuckets = <({
      String label,
      int taken,
      int skipped,
      int missed,
      int unrecorded
    })>[];
    if (_reportDays == 7) {
      for (var offset = 0; offset < 7; offset++) {
        final date = periodStart.add(Duration(days: offset));
        final key = doseDateKey(date);
        activityBuckets.add((
          label: DateFormat('dd/MM').format(date),
          taken: byDayTaken[key] ?? 0,
          skipped: byDaySkipped[key] ?? 0,
          missed: byDayMissed[key] ?? 0,
          unrecorded: byDayUnrecorded[key] ?? 0,
        ));
      }
    } else {
      final bucketCount = (_reportDays / 7).ceil();
      for (var bucket = 0; bucket < bucketCount; bucket++) {
        final start = periodStart.add(Duration(days: bucket * 7));
        final endCandidate = start.add(const Duration(days: 6));
        final end = endCandidate.isAfter(todayDate) ? todayDate : endCandidate;
        var taken = 0, skipped = 0, missed = 0, unrecorded = 0;
        for (var day = start;
            !day.isAfter(end);
            day = day.add(const Duration(days: 1))) {
          final key = doseDateKey(day);
          taken += byDayTaken[key] ?? 0;
          skipped += byDaySkipped[key] ?? 0;
          missed += byDayMissed[key] ?? 0;
          unrecorded += byDayUnrecorded[key] ?? 0;
        }
        activityBuckets.add((
          label:
              "${DateFormat('dd/MM').format(start)}–${DateFormat('dd/MM').format(end)}",
          taken: taken,
          skipped: skipped,
          missed: missed,
          unrecorded: unrecorded,
        ));
      }
    }
    final totalSkipped = skippedRecords.length;
    final totalMissed = missedRecords.length;
    final totalUnrecorded =
        byDayUnrecorded.values.fold<int>(0, (sum, value) => sum + value);
    final totalDue =
        takenRecords.length + totalSkipped + totalMissed + totalUnrecorded;
    final adherence = totalDue == 0 ? 0.0 : takenRecords.length / totalDue;
    final timeSuggestions = buildDoseTimeSuggestions(
      medications: store.items,
      records: takenRecords,
    );
    final punctualityRecords =
        takenRecords.where((record) => record.takenAt != null).toList();
    var earlyCount = 0,
        onTimeCount = 0,
        lateUnderHourCount = 0,
        lateOverHourCount = 0;
    for (final record in punctualityRecords) {
      final scheduled =
          DateTime.tryParse('${record.dateKey}T${record.scheduledTime}:00');
      if (scheduled == null) continue;
      final difference = record.takenAt!.difference(scheduled).inMinutes;
      if (difference < -15) {
        earlyCount++;
      } else if (difference <= 15) {
        onTimeCount++;
      } else if (difference <= 60) {
        lateUnderHourCount++;
      } else {
        lateOverHourCount++;
      }
    }
    final medicationRanking = medicationNames;

    return ListView(
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 96),
        children: [
          Text('Histórico',
              style: TextStyle(
                  fontSize: 29, fontWeight: FontWeight.w800, color: ink)),
          const SizedBox(height: 5),
          Text('Consulte as doses por dia e acompanhe seus registros.',
              style: TextStyle(color: muted)),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
                color: surfaceColor, borderRadius: BorderRadius.circular(20)),
            child: Row(children: [
              IconButton(
                  onPressed: () => setState(() => _historyDate =
                      _historyDate.subtract(const Duration(days: 1))),
                  icon: Icon(Icons.chevron_left, color: pink)),
              Expanded(
                  child: TextButton.icon(
                onPressed: _selectHistoryDate,
                icon: Icon(Icons.calendar_month, color: pink),
                label: Text(
                    DateFormat("EEEE, d 'de' MMMM 'de' yyyy", 'pt_BR')
                        .format(_historyDate),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: ink, fontWeight: FontWeight.w700)),
              )),
              IconButton(
                onPressed: doseDateKey(_historyDate) == endKey
                    ? null
                    : () => setState(() => _historyDate =
                        _historyDate.add(const Duration(days: 1))),
                icon: Icon(Icons.chevron_right, color: pink),
              ),
            ]),
          ),
          const SizedBox(height: 8),
          Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _addHistoricalDose,
                icon: Icon(Icons.add_circle_outline, color: pink),
                label: Text('Registrar uma dose',
                    style: TextStyle(color: pink, fontWeight: FontWeight.w700)),
              )),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
                color: surfaceColor, borderRadius: BorderRadius.circular(22)),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                  '${dayRecords.where((record) => record.status == 'taken').length} tomada(s) · ${dayRecords.where((record) => record.status == 'skipped').length} pulada(s) · ${dayRecords.where((record) => record.status == 'missed').length} esquecida(s)',
                  style: TextStyle(
                      color: ink, fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(
                  dayRecords.isEmpty
                      ? 'Nenhuma dose registrada nesta data.'
                      : 'Tomadas, doses puladas e esquecidas registradas neste dia.',
                  style: TextStyle(color: muted, fontSize: 12)),
            ]),
          ),
          const SizedBox(height: 14),
          if (dayRecords.isEmpty)
            const EmptyState(
                text:
                    'Nenhum registro neste dia. Quando você registrar uma tomada, ela aparecerá aqui com o horário real.')
          else
            ...dayRecords.map(_historyRecordTile),
          const SizedBox(height: 18),
          Text('Relatórios',
              style: TextStyle(
                  fontSize: 22, fontWeight: FontWeight.w800, color: ink)),
          const SizedBox(height: 5),
          Text('Resumo dos registros de doses neste aparelho.',
              style: TextStyle(color: muted, fontSize: 12)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 6, children: [
            OutlinedButton.icon(
                onPressed: _exportHistoryCsv,
                icon: const Icon(Icons.table_chart_outlined),
                label: const Text('CSV')),
            OutlinedButton.icon(
                onPressed: _exportHistoryPdf,
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: const Text('PDF')),
            OutlinedButton.icon(
                onPressed: _exportBackup,
                icon: const Icon(Icons.backup_outlined),
                label: const Text('Backup')),
            OutlinedButton.icon(
                onPressed: _restoreBackup,
                icon: const Icon(Icons.restore),
                label: const Text('Restaurar')),
          ]),
          const SizedBox(height: 10),
          Wrap(spacing: 8, children: [
            ChoiceChip(
                label: const Text('7 dias'),
                selected: _reportDays == 7,
                onSelected: (_) => setState(() => _reportDays = 7)),
            ChoiceChip(
                label: const Text('30 dias'),
                selected: _reportDays == 30,
                onSelected: (_) => setState(() => _reportDays = 30)),
            ChoiceChip(
                label: const Text('90 dias'),
                selected: _reportDays == 90,
                onSelected: (_) => setState(() => _reportDays = 90)),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: _reportMetric('${takenRecords.length}', 'Tomadas')),
            const SizedBox(width: 8),
            Expanded(child: _reportMetric('$totalSkipped', 'Puladas')),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: _reportMetric('$totalMissed', 'Esquecidas')),
            const SizedBox(width: 8),
            Expanded(child: _reportMetric('$totalUnrecorded', 'Sem registro')),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
                child: _reportMetric(
                    '${(adherence * 100).round()}%', 'Adesão estimada')),
            const SizedBox(width: 7),
            Expanded(child: _reportMetric('$activeDays', 'Dias com tomadas')),
            const SizedBox(width: 7),
            Expanded(
                child: _reportMetric(
                    average.toStringAsFixed(1).replaceAll('.', ','),
                    'Tomadas/dia')),
          ]),
          const SizedBox(height: 16),
          Text('Pontualidade das tomadas registradas',
              style: TextStyle(
                  color: ink, fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(
              'Considera o horário previsto e o horário real salvo. Até 15 minutos de diferença é classificado como no horário.',
              style: TextStyle(color: muted, fontSize: 11)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            _reportMetric('$onTimeCount', 'No horário'),
            _reportMetric('$earlyCount', 'Antecipadas'),
            _reportMetric('$lateUnderHourCount', 'Atraso até 1h'),
            _reportMetric('$lateOverHourCount', 'Atraso acima de 1h'),
          ]),
          if (timeSuggestions.isNotEmpty) ...[
            const SizedBox(height: 18),
            Text('Sugestões de horário',
                style: TextStyle(
                  color: ink,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                )),
            const SizedBox(height: 4),
            Text(
              'Média dos horários reais das últimas $_reportDays dias. A sugestão aparece após pelo menos 3 tomadas registradas e quando a diferença passa de 1 hora.',
              style: TextStyle(color: muted, fontSize: 11),
            ),
            const SizedBox(height: 8),
            ...timeSuggestions.map((suggestion) {
              final medication = suggestion.medication;
              final differenceHours = suggestion.differenceMinutes ~/ 60;
              final differenceRemainder = suggestion.differenceMinutes % 60;
              final differenceLabel = differenceHours > 0
                  ? '${differenceHours}h${differenceRemainder == 0 ? '' : ' ${differenceRemainder}min'}'
                  : '${differenceRemainder}min';
              return Container(
                margin: const EdgeInsets.only(bottom: 9),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: surfaceColor,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: alertBorder),
                ),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Icon(Icons.schedule_rounded, color: deepPink),
                        const SizedBox(width: 8),
                        Expanded(
                            child: Text(medication.name,
                                style: TextStyle(
                                  color: ink,
                                  fontWeight: FontWeight.w800,
                                ))),
                      ]),
                      const SizedBox(height: 6),
                      Text(
                        'Previsto às ${suggestion.scheduledTime}, mas você costuma tomar às ${suggestion.averageTakenTime}.',
                        style: TextStyle(color: ink, fontSize: 13),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Média de ${suggestion.sampleCount} tomadas · diferença de $differenceLabel.',
                        style: TextStyle(color: muted, fontSize: 11),
                      ),
                      const SizedBox(height: 8),
                      Align(
                          alignment: Alignment.centerRight,
                          child: FilledButton.tonalIcon(
                            onPressed: suggestion.conflictsWithExistingTime
                                ? null
                                : () async {
                                    final newTimes = medication.times
                                        .map((time) =>
                                            time == suggestion.scheduledTime
                                                ? suggestion.averageTakenTime
                                                : time)
                                        .toList();
                                    final updated = Medication(
                                      id: medication.id,
                                      name: medication.name,
                                      amount: medication.amount,
                                      time: newTimes.first,
                                      times: newTimes,
                                      note: medication.note,
                                      taken: medication.taken,
                                      takenDate: medication.takenDate,
                                      stockRemaining: medication.stockRemaining,
                                      stockUnit: medication.stockUnit,
                                      stockAlertAt: medication.stockAlertAt,
                                      unitsPerDose: medication.unitsPerDose,
                                      form: medication.form,
                                    );
                                    await store.update(updated);
                                    if (mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(SnackBar(
                                        content: Text(
                                            'Horário de ${medication.name} alterado para ${suggestion.averageTakenTime}.'),
                                      ));
                                    }
                                  },
                            icon: const Icon(Icons.edit_calendar_outlined,
                                size: 18),
                            label: Text(suggestion.conflictsWithExistingTime
                                ? 'Horário já cadastrado'
                                : 'Ajustar para ${suggestion.averageTakenTime}'),
                          )),
                    ]),
              );
            }),
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                'Ajustar o alarme não altera a dose. Confirme se o novo horário respeita a orientação da prescrição ou de um profissional de saúde.',
                style: TextStyle(color: muted, fontSize: 11),
              ),
            ),
          ],
          const SizedBox(height: 16),
          Text(_reportDays == 7 ? 'Atividade por dia' : 'Atividade por semana',
              style: TextStyle(
                  color: ink, fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Row(children: [
            _reportLegend(pink, 'Tomadas'),
            const SizedBox(width: 12),
            _reportLegend(Colors.orange.shade400, 'Puladas'),
            const SizedBox(width: 12),
            _reportLegend(Colors.deepOrange, 'Esquecidas'),
            const SizedBox(width: 12),
            _reportLegend(Colors.blueGrey, 'Sem registro'),
          ]),
          const SizedBox(height: 12),
          if (totalDue == 0)
            Text('Ainda não há doses previstas ou registradas neste período.',
                style: TextStyle(color: muted))
          else
            ...activityBuckets.map((entry) {
              final total =
                  entry.taken + entry.skipped + entry.missed + entry.unrecorded;
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(children: [
                  SizedBox(
                      width: _reportDays == 7 ? 55 : 100,
                      child: Text(entry.label,
                          style: TextStyle(color: muted, fontSize: 11))),
                  Expanded(
                      child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                        height: 12,
                        child: Row(children: [
                          if (entry.taken > 0)
                            Expanded(
                                flex: entry.taken,
                                child: Container(color: pink)),
                          if (entry.skipped > 0)
                            Expanded(
                                flex: entry.skipped,
                                child:
                                    Container(color: Colors.orange.shade400)),
                          if (entry.missed > 0)
                            Expanded(
                                flex: entry.missed,
                                child: Container(color: Colors.deepOrange)),
                          if (entry.unrecorded > 0)
                            Expanded(
                                flex: entry.unrecorded,
                                child: Container(color: Colors.blueGrey)),
                          if (total == 0)
                            Expanded(child: Container(color: progressTrack)),
                        ])),
                  )),
                  const SizedBox(width: 8),
                  SizedBox(
                      width: 28,
                      child: Text('$total',
                          textAlign: TextAlign.end,
                          style: TextStyle(
                              color: ink, fontWeight: FontWeight.w700))),
                ]),
              );
            }),
          if (medicationRanking.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Por medicamento',
                style: TextStyle(
                    color: ink, fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            ...medicationRanking.map((name) {
              final taken = byMedicationTaken[name] ?? 0;
              final skipped = byMedicationSkipped[name] ?? 0;
              final missed = byMedicationMissed[name] ?? 0;
              final unrecorded = byMedicationUnrecorded[name] ?? 0;
              return ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(name, style: TextStyle(color: ink)),
                subtitle: Text(
                    '$taken tomada(s) · $skipped pulada(s) · $missed esquecida(s) · $unrecorded sem registro',
                    style: TextStyle(color: muted, fontSize: 11)),
                trailing: Text('${taken + skipped + unrecorded}',
                    style: TextStyle(
                        color: deepPink, fontWeight: FontWeight.w800)),
              );
            }),
          ],
          const SizedBox(height: 12),
          Text(
              '“Sem registro” é uma estimativa: o horário já passou e não existe tomada, dose pulada ou esquecida salva. O cálculo histórico começa no primeiro registro conhecido de cada medicamento; se ele não tiver histórico, considera apenas hoje, e usa os horários atualmente cadastrados. Alterações antigas de horários podem afetar a estimativa. Isso não confirma que a dose foi esquecida.',
              style: TextStyle(color: muted, fontSize: 11)),
        ]);
  }

  Widget _reportLegend(Color color, String label) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 5),
        Text(label, style: TextStyle(color: muted, fontSize: 10)),
      ]);

  Widget _reportMetric(String value, String label) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: surfaceColor, borderRadius: BorderRadius.circular(18)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(value,
              style: TextStyle(
                  color: deepPink, fontWeight: FontWeight.w800, fontSize: 21)),
          Text(label, style: TextStyle(color: muted, fontSize: 10)),
        ]),
      );

  Future<void> _exportHistoryCsv() async {
    final rows = <List<String>>[
      [
        'Data',
        'Medicamento',
        'Dose',
        'Horário previsto',
        'Horário real',
        'Status'
      ],
      ...store.history.map((record) => [
            record.dateKey,
            record.medicationName,
            record.amount,
            record.scheduledTime,
            record.takenAt == null
                ? ''
                : DateFormat('HH:mm').format(record.takenAt!),
            record.status == 'taken'
                ? 'Tomada'
                : record.status == 'skipped'
                    ? 'Pulada'
                    : 'Esquecida',
          ]),
    ];
    String quote(String value) => '"${value.replaceAll('"', '""')}"';
    final csv = rows.map((row) => row.map(quote).join(';')).join('\r\n');
    final bytes = Uint8List.fromList(utf8.encode('\uFEFF$csv'));
    await SharePlus.instance.share(ShareParams(
      files: [
        XFile.fromData(bytes,
            mimeType: 'text/csv', name: 'miau-remedios-historico.csv')
      ],
      text: 'Histórico do Miau Remédios',
    ));
  }

  Future<void> _exportHistoryPdf() async {
    final document = pw.Document();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final reportStart = today.subtract(Duration(days: _reportDays - 1));
    final startKey = doseDateKey(reportStart);
    final endKey = doseDateKey(today);
    final normalizedHistory = deduplicateDoseRecords(store.history);
    final periodRecords = normalizedHistory
        .where((record) =>
            record.dateKey.compareTo(startKey) >= 0 &&
            record.dateKey.compareTo(endKey) <= 0)
        .toList()
      ..sort((a, b) {
        final dateOrder = b.dateKey.compareTo(a.dateKey);
        if (dateOrder != 0) return dateOrder;
        return a.scheduledTime.compareTo(b.scheduledTime);
      });

    final taken = periodRecords.where((r) => r.status == 'taken').length;
    final skipped = periodRecords.where((r) => r.status == 'skipped').length;
    final missed = periodRecords.where((r) => r.status == 'missed').length;
    final total = periodRecords.length;
    final adherence = total == 0 ? 0.0 : taken / total * 100;
    final suggestions = buildDoseTimeSuggestions(
      medications: store.items,
      records: periodRecords.where((r) => r.status == 'taken'),
    );

    const blush = pdf.PdfColor.fromInt(0xFFFFF3F7);
    const deepPink = pdf.PdfColor.fromInt(0xFFAD356B);
    const ink = pdf.PdfColor.fromInt(0xFF34232D);
    const muted = pdf.PdfColor.fromInt(0xFF927985);
    const white = pdf.PdfColor.fromInt(0xFFFFFFFF);
    const softPink = pdf.PdfColor.fromInt(0xFFF8D7E5);
    const borderRose = pdf.PdfColor.fromInt(0xFFF1D1DE);
    const paleGreen = pdf.PdfColor.fromInt(0xFFEAF5EE);
    const green = pdf.PdfColor.fromInt(0xFF397A55);
    const paleAmber = pdf.PdfColor.fromInt(0xFFFFF3DB);
    const amber = pdf.PdfColor.fromInt(0xFF93631C);
    const paleRed = pdf.PdfColor.fromInt(0xFFFFE9E9);
    const red = pdf.PdfColor.fromInt(0xFFAC4545);

    pw.Widget metricCard(String label, String value, String detail,
        pdf.PdfColor background, pdf.PdfColor accent) {
      return pw.Expanded(
        child: pw.Container(
          padding: const pw.EdgeInsets.all(10),
          decoration: pw.BoxDecoration(
            color: background,
            borderRadius: pw.BorderRadius.circular(13),
            border: pw.Border.all(color: borderRose, width: 0.6),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(label,
                  style: pw.TextStyle(
                    color: muted,
                    fontSize: 7,
                    fontWeight: pw.FontWeight.bold,
                  )),
              pw.SizedBox(height: 5),
              pw.Text(value,
                  style: pw.TextStyle(
                    color: accent,
                    fontSize: 19,
                    fontWeight: pw.FontWeight.bold,
                  )),
              pw.SizedBox(height: 3),
              pw.Text(detail,
                  style: const pw.TextStyle(color: muted, fontSize: 6.5)),
            ],
          ),
        ),
      );
    }

    pw.Widget sectionTitle(String title, String subtitle) => pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 8),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(title,
                  style: pw.TextStyle(
                    color: deepPink,
                    fontSize: 12,
                    fontWeight: pw.FontWeight.bold,
                  )),
              pw.SizedBox(height: 2),
              pw.Text(subtitle,
                  style: const pw.TextStyle(color: muted, fontSize: 7.5)),
            ],
          ),
        );

    final historyRows = periodRecords.map((record) {
      final date = DateTime.tryParse(record.dateKey);
      final status = switch (record.status) {
        'taken' => 'Tomada',
        'skipped' => 'Pulada',
        'missed' => 'Esquecida',
        _ => 'Sem confirmação',
      };
      return [
        date == null ? record.dateKey : DateFormat('dd/MM/yy').format(date),
        record.medicationName,
        record.amount.isEmpty ? '—' : record.amount,
        record.scheduledTime,
        record.takenAt == null
            ? '—'
            : DateFormat('HH:mm').format(record.takenAt!),
        status,
      ];
    }).toList();

    document.addPage(pw.MultiPage(
      pageFormat: pdf.PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(32, 34, 32, 42),
      theme: pw.ThemeData.withFont(
        base: pw.Font.helvetica(),
        bold: pw.Font.helveticaBold(),
      ),
      header: (context) => pw.Container(
        padding: const pw.EdgeInsets.only(bottom: 9),
        decoration: const pw.BoxDecoration(
          border:
              pw.Border(bottom: pw.BorderSide(color: borderRose, width: 0.8)),
        ),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text('MIAU REMÉDIOS',
                style: pw.TextStyle(
                  color: deepPink,
                  fontSize: 9,
                  fontWeight: pw.FontWeight.bold,
                  letterSpacing: 1.2,
                )),
            pw.Text('RELATÓRIO DE ACOMPANHAMENTO',
                style: const pw.TextStyle(color: muted, fontSize: 7)),
          ],
        ),
      ),
      footer: (context) => pw.Container(
        alignment: pw.Alignment.centerRight,
        padding: const pw.EdgeInsets.only(top: 8),
        decoration: const pw.BoxDecoration(
          border: pw.Border(top: pw.BorderSide(color: borderRose, width: 0.6)),
        ),
        child: pw.Text(
          'Página ${context.pageNumber} de ${context.pagesCount}',
          style: const pw.TextStyle(color: muted, fontSize: 7),
        ),
      ),
      build: (context) => [
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.all(19),
          decoration: pw.BoxDecoration(
            color: blush,
            borderRadius: pw.BorderRadius.circular(18),
            border: pw.Border.all(color: borderRose, width: 0.8),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Container(
                padding:
                    const pw.EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: pw.BoxDecoration(
                  color: softPink,
                  borderRadius: pw.BorderRadius.circular(20),
                ),
                child: pw.Text('RESUMO DE SAÚDE',
                    style: pw.TextStyle(
                      color: deepPink,
                      fontSize: 7,
                      fontWeight: pw.FontWeight.bold,
                      letterSpacing: 0.8,
                    )),
              ),
              pw.SizedBox(height: 10),
              pw.Text('Seu tratamento, em perspectiva',
                  style: pw.TextStyle(
                      color: ink,
                      fontSize: 19,
                      fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 5),
              pw.Text(
                '${DateFormat('dd/MM/yyyy').format(reportStart)} a ${DateFormat('dd/MM/yyyy').format(today)}  •  $_reportDays dias',
                style: const pw.TextStyle(color: muted, fontSize: 8),
              ),
              pw.SizedBox(height: 4),
              pw.Text(
                'Gerado em ${DateFormat('dd/MM/yyyy às HH:mm').format(now)}',
                style: const pw.TextStyle(color: muted, fontSize: 7.5),
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 15),
        sectionTitle('Visão geral',
            'Resumo dos registros encontrados no período selecionado'),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            metricCard('ADESÃO REGISTRADA', '${adherence.toStringAsFixed(0)}%',
                '$taken de $total doses', blush, deepPink),
            pw.SizedBox(width: 7),
            metricCard(
                'TOMADAS', '$taken', 'Doses confirmadas', paleGreen, green),
            pw.SizedBox(width: 7),
            metricCard('PULADAS', '$skipped', 'Marcadas como puladas',
                paleAmber, amber),
            pw.SizedBox(width: 7),
            metricCard('ESQUECIDAS', '$missed', 'Marcadas como esquecidas',
                paleRed, red),
          ],
        ),
        pw.SizedBox(height: 8),
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: pw.BoxDecoration(
            color: white,
            borderRadius: pw.BorderRadius.circular(11),
            border: pw.Border.all(color: borderRose, width: 0.7),
          ),
          child: pw.Row(children: [
            pw.Expanded(
                child: pw.Text('Total de doses com registro',
                    style: const pw.TextStyle(color: muted, fontSize: 8))),
            pw.Text('$total',
                style: pw.TextStyle(
                  color: ink,
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold,
                )),
          ]),
        ),
        pw.SizedBox(height: 17),
        sectionTitle('Medicamentos cadastrados',
            'Posologia e informações registradas no aplicativo'),
        if (store.items.isEmpty)
          pw.Text('Nenhum medicamento cadastrado.',
              style: const pw.TextStyle(color: muted, fontSize: 9))
        else
          ...store.items.map((medication) => pw.Container(
                margin: const pw.EdgeInsets.only(bottom: 7),
                padding: const pw.EdgeInsets.all(11),
                decoration: pw.BoxDecoration(
                  color: white,
                  borderRadius: pw.BorderRadius.circular(13),
                  border: pw.Border.all(color: borderRose, width: 0.7),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(medication.name,
                        style: pw.TextStyle(
                          color: deepPink,
                          fontSize: 9,
                          fontWeight: pw.FontWeight.bold,
                        )),
                    pw.SizedBox(height: 5),
                    pw.Wrap(spacing: 5, runSpacing: 4, children: [
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(
                            horizontal: 7, vertical: 4),
                        decoration: pw.BoxDecoration(
                            color: blush,
                            borderRadius: pw.BorderRadius.circular(8)),
                        child: pw.Text('Dose: ${medication.amount}',
                            style:
                                const pw.TextStyle(color: ink, fontSize: 7.5)),
                      ),
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(
                            horizontal: 7, vertical: 4),
                        decoration: pw.BoxDecoration(
                            color: blush,
                            borderRadius: pw.BorderRadius.circular(8)),
                        child: pw.Text(
                            'Horários: ${medication.times.join(' • ')}',
                            style:
                                const pw.TextStyle(color: ink, fontSize: 7.5)),
                      ),
                      if (medication.stockRemaining != null)
                        pw.Container(
                          padding: const pw.EdgeInsets.symmetric(
                              horizontal: 7, vertical: 4),
                          decoration: pw.BoxDecoration(
                              color: blush,
                              borderRadius: pw.BorderRadius.circular(8)),
                          child: pw.Text(
                              'Estoque: ${formatQuantity(medication.stockRemaining!)} ${medication.stockUnit}',
                              style: const pw.TextStyle(
                                  color: ink, fontSize: 7.5)),
                        ),
                    ]),
                    if (medication.note.trim().isNotEmpty) ...[
                      pw.SizedBox(height: 6),
                      pw.Text('Observações: ${medication.note}',
                          style:
                              const pw.TextStyle(color: muted, fontSize: 7.5)),
                    ],
                  ],
                ),
              )),
        if (suggestions.isNotEmpty) ...[
          pw.SizedBox(height: 9),
          sectionTitle('Padrões de horário observados',
              'Médias calculadas a partir de pelo menos 3 doses tomadas e registradas'),
          ...suggestions.map((suggestion) => pw.Container(
                margin: const pw.EdgeInsets.only(bottom: 6),
                padding: const pw.EdgeInsets.all(10),
                decoration: pw.BoxDecoration(
                  color: blush,
                  borderRadius: pw.BorderRadius.circular(12),
                  border: pw.Border.all(color: borderRose, width: 0.7),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(suggestion.medication.name,
                        style: pw.TextStyle(
                          color: deepPink,
                          fontSize: 8.5,
                          fontWeight: pw.FontWeight.bold,
                        )),
                    pw.SizedBox(height: 4),
                    pw.Text(
                      'Programado: ${suggestion.scheduledTime}  •  Média registrada: ${suggestion.averageTakenTime}',
                      style: const pw.TextStyle(color: ink, fontSize: 7.5),
                    ),
                    pw.Text('${suggestion.sampleCount} registros considerados',
                        style: const pw.TextStyle(color: muted, fontSize: 7)),
                    if (suggestion.conflictsWithExistingTime)
                      pw.Text(
                          'A média coincide com outro horário já cadastrado.',
                          style: const pw.TextStyle(color: amber, fontSize: 7)),
                  ],
                ),
              )),
        ],
        pw.SizedBox(height: 15),
        sectionTitle('Histórico de doses',
            'Data, dose prevista, horário registrado e situação'),
        if (historyRows.isEmpty)
          pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(
                color: blush, borderRadius: pw.BorderRadius.circular(12)),
            child: pw.Text('Não há doses registradas neste período.',
                style: const pw.TextStyle(color: muted, fontSize: 9)),
          )
        else
          pw.Table(
            border: pw.TableBorder(
              horizontalInside:
                  const pw.BorderSide(color: borderRose, width: 0.45),
              bottom: const pw.BorderSide(color: borderRose, width: 0.7),
            ),
            columnWidths: const {
              0: pw.FlexColumnWidth(1.05),
              1: pw.FlexColumnWidth(1.8),
              2: pw.FlexColumnWidth(1.25),
              3: pw.FlexColumnWidth(0.72),
              4: pw.FlexColumnWidth(0.72),
              5: pw.FlexColumnWidth(0.9),
            },
            children: [
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: softPink),
                children:
                    ['DATA', 'MEDICAMENTO', 'DOSE', 'PREV.', 'REAL', 'STATUS']
                        .map((label) => pw.Padding(
                              padding: const pw.EdgeInsets.symmetric(
                                  horizontal: 4, vertical: 8),
                              child: pw.Text(label,
                                  style: pw.TextStyle(
                                    color: deepPink,
                                    fontSize: 6.5,
                                    fontWeight: pw.FontWeight.bold,
                                  )),
                            ))
                        .toList(),
              ),
              ...historyRows.asMap().entries.map((entry) => pw.TableRow(
                    decoration: pw.BoxDecoration(
                        color: entry.key.isEven ? white : blush),
                    children: entry.value
                        .map((value) => pw.Padding(
                              padding: const pw.EdgeInsets.symmetric(
                                  horizontal: 4, vertical: 7),
                              child: pw.Text(value,
                                  style: const pw.TextStyle(
                                      color: ink, fontSize: 7)),
                            ))
                        .toList(),
                  )),
            ],
          ),
        pw.SizedBox(height: 15),
        pw.Container(
          padding: const pw.EdgeInsets.all(11),
          decoration: pw.BoxDecoration(
            color: blush,
            borderRadius: pw.BorderRadius.circular(12),
            border: pw.Border.all(color: borderRose, width: 0.6),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text('Nota importante',
                  style: pw.TextStyle(
                    color: deepPink,
                    fontSize: 8,
                    fontWeight: pw.FontWeight.bold,
                  )),
              pw.SizedBox(height: 4),
              pw.Text(
                'Este documento reúne informações registradas pelo usuário no Miau Remédios. Não substitui receita, prontuário ou avaliação profissional. A porcentagem considera apenas doses com registro no período; doses sem registro não são classificadas automaticamente como esquecidas.',
                style: const pw.TextStyle(
                    color: muted, fontSize: 7, lineSpacing: 2),
              ),
            ],
          ),
        ),
      ],
    ));

    await Printing.sharePdf(
      bytes: await document.save(),
      filename: 'miau-remedios-relatorio.pdf',
    );
  }

  Future<void> _exportBackup() async {
    final json =
        const JsonEncoder.withIndent('  ').convert(store.createBackupData());
    await SharePlus.instance.share(ShareParams(
      files: [
        XFile.fromData(
          Uint8List.fromList(utf8.encode(json)),
          mimeType: 'application/json',
          name: 'miau-remedios-backup.json',
        )
      ],
      text: 'Backup dos dados do Miau Remédios',
    ));
  }

  Future<void> _restoreBackup() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
      withData: true,
    );
    if (picked == null || picked.files.single.bytes == null || !mounted) return;
    Map<String, dynamic> data;
    try {
      final decoded = jsonDecode(utf8.decode(picked.files.single.bytes!));
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException(
            'O arquivo selecionado não contém um objeto JSON válido.');
      }
      data = decoded;
    } catch (_) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Arquivo de backup inválido.')),
      );
      return;
    }
    final confirmed = await showMiauDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: blush,
        title: Text('Restaurar backup?',
            style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
        content: Text(
          'Os medicamentos, histórico, moedas e personalizações atuais serão substituídos pelos dados do arquivo selecionado.',
          style: TextStyle(color: ink),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: pink),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Restaurar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await store.restoreBackupData(data);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text(
                'Backup restaurado. Os dados e lembretes foram atualizados.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Não foi possível restaurar o backup.')),
      );
    }
  }

  Future<void> _showAbout() async {
    final packageInfo = await PackageInfo.fromPlatform();
    if (!mounted) return;
    showMiauDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: blush,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          CatFace(size: 88),
          const SizedBox(height: 12),
          Text('Miau Remédios',
              style: TextStyle(
                  color: ink, fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text('Desenvolvido por: Clara Cavalcante',
              textAlign: TextAlign.center, style: TextStyle(color: ink)),
          const SizedBox(height: 4),
          Text('Versão ${packageInfo.version}',
              style: TextStyle(color: muted, fontSize: 12)),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Fechar'))
        ],
      ),
    );
  }

  Future<void> _openCoinShop() async {
    const goods =
        <({String id, String title, String detail, int price, IconData icon})>[
      (
        id: 'pink_bow',
        title: 'Laço rosa',
        detail: 'Um laço delicado para o gatinho',
        price: 25,
        icon: Icons.favorite
      ),
      (
        id: 'flower_crown',
        title: 'Coroa de flores',
        detail: 'Uma coroa florida',
        price: 50,
        icon: Icons.local_florist
      ),
      (
        id: 'starry_theme',
        title: 'Brilho das estrelas',
        detail: 'Pequenos brilhos ao redor do gatinho',
        price: 80,
        icon: Icons.auto_awesome
      ),
    ];
    const skins = <({String id, String title, String detail, int price})>[
      (
        id: 'siamese',
        title: 'Siamês',
        detail: 'Pelagem creme, máscara escura e olhos azuis',
        price: 60
      ),
      (
        id: 'persian',
        title: 'Persa',
        detail: 'Pelagem longa em tom perolado e focinho delicado',
        price: 80
      ),
      (
        id: 'maine_coon',
        title: 'Maine Coon',
        detail: 'Pelagem ruiva rajada, olhos verdes e orelhas tufadas',
        price: 100
      ),
      (
        id: 'ragdoll',
        title: 'Ragdoll',
        detail: 'Pelagem clara com máscara e olhos azuis',
        price: 120
      ),
      (
        id: 'bengal',
        title: 'Bengal',
        detail: 'Pelagem dourada com pintinhas marcantes',
        price: 140
      ),
      (
        id: 'scottish_fold',
        title: 'Scottish Fold',
        detail: 'Pelagem cinza-lilás e orelhinhas dobradas',
        price: 160
      ),
      (
        id: 'bombay',
        title: 'Bombay',
        detail: 'Pelagem preta brilhante e olhos cor de mel',
        price: 180
      ),
    ];
    await showMiauDialog<void>(
      context: context,
      builder: (ctx) => AnimatedBuilder(
        animation: store,
        builder: (ctx, _) => AlertDialog(
          backgroundColor: blush,
          title: Row(children: [
            const Icon(Icons.storefront, color: Color(0xFFC0447B)),
            const SizedBox(width: 8),
            const Text('Loja do gatinho')
          ]),
          content: SizedBox(
            width: 380,
            height: MediaQuery.of(ctx).size.height * 0.58,
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                Text('Você tem ${store.coins} moedas',
                    style: TextStyle(color: pink, fontWeight: FontWeight.w800)),
                const SizedBox(height: 14),
                Text('Skins de raças',
                    style: TextStyle(
                        color: ink, fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 4),
                Text(
                    'Compre uma aparência e equipe para trocar o visual do seu gatinho.',
                    style: TextStyle(color: muted, fontSize: 12)),
                const SizedBox(height: 8),
                ...skins.map((skin) {
                  final owned = store.ownedSkins.contains(skin.id);
                  final equipped = store.equippedSkin == skin.id;
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CatFace(
                        size: 52, skinId: skin.id, accessoryId: 'default'),
                    title: Text(skin.title,
                        style:
                            TextStyle(color: ink, fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      owned
                          ? (equipped ? 'Em uso' : 'Já adquirido')
                          : '${skin.detail} · ${skin.price} moedas',
                      style: TextStyle(color: muted, fontSize: 11),
                    ),
                    trailing: owned
                        ? (equipped
                            ? const Icon(Icons.check_circle,
                                color: Colors.green)
                            : TextButton(
                                onPressed: () => store.equipSkin(skin.id),
                                child: const Text('Usar')))
                        : FilledButton.tonal(
                            onPressed: store.coins >= skin.price
                                ? () async {
                                    await store.buySkin(skin.id, skin.price);
                                  }
                                : null,
                            child: Text('${skin.price} 🪙'),
                          ),
                  );
                }),
                const Divider(height: 24),
                Text('Acessórios',
                    style: TextStyle(
                        color: ink, fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 4),
                ...goods.map((item) {
                  final owned = store.ownedItems.contains(item.id);
                  final equipped = store.equippedItem == item.id;
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                        backgroundColor: softPink,
                        child: Icon(item.icon, color: deepPink)),
                    title: Text(item.title,
                        style:
                            TextStyle(color: ink, fontWeight: FontWeight.w700)),
                    subtitle: Text(
                        owned
                            ? (equipped ? 'Em uso' : 'Já adquirido')
                            : '${item.detail} · ${item.price} moedas',
                        style: TextStyle(color: muted, fontSize: 11)),
                    trailing: owned
                        ? (equipped
                            ? const Icon(Icons.check_circle,
                                color: Colors.green)
                            : TextButton(
                                onPressed: () =>
                                    store.buyItem(item.id, item.price),
                                child: const Text('Usar')))
                        : FilledButton.tonal(
                            onPressed: store.coins >= item.price
                                ? () async {
                                    await store.buyItem(item.id, item.price);
                                  }
                                : null,
                            child: Text('${item.price} 🪙')),
                  );
                }),
                const SizedBox(height: 8),
                Text(
                    'Ganhe 5 moedas ao marcar uma dose como tomada. Se desfizer a marcação, as moedas são devolvidas.',
                    style: TextStyle(color: muted, fontSize: 12)),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Fechar'))
          ],
        ),
      ),
    );
  }

  List<Widget> _releaseNoteWidgets(String notes) {
    final lines = notes
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .where((line) => !line.toLowerCase().contains('full changelog'))
        .where((line) => !line.toLowerCase().contains('comparação completa'))
        .where((line) => !line.startsWith('http'))
        .toList();
    if (lines.isEmpty) {
      return [
        Text(
          'Esta versão traz melhorias e ajustes para o Miau Remédios.',
          style: TextStyle(color: ink, height: 1.4),
        ),
      ];
    }

    return lines.map((line) {
      final isBullet = line.startsWith('- ') || line.startsWith('* ');
      final isHeading = line.startsWith('#');
      final clean = line
          .replaceFirst(RegExp(r'^#{1,4}\s*'), '')
          .replaceFirst(RegExp(r'^[-*]\s*'), '')
          .trim();
      if (clean.isEmpty) return const SizedBox.shrink();
      if (isHeading) {
        return Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 5),
          child: Text(clean,
              style: TextStyle(
                color: ink,
                fontWeight: FontWeight.w800,
                fontSize: 13,
              )),
        );
      }
      if (isBullet) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child:
                    Icon(Icons.check_circle_rounded, size: 15, color: deepPink),
              ),
              const SizedBox(width: 8),
              Expanded(
                  child: Text(clean,
                      style:
                          TextStyle(color: ink, height: 1.35, fontSize: 13))),
            ],
          ),
        );
      }
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(clean,
            style: TextStyle(color: ink, height: 1.35, fontSize: 13)),
      );
    }).toList();
  }

  Future<void> _showAvailableUpdateDialog({
    required String version,
    required String notes,
  }) async {
    if (!mounted) return;

    final accepted = await showMiauDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: blush,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
        titlePadding: const EdgeInsets.fromLTRB(24, 22, 24, 8),
        contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
        actionsPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        title: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: softPink,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(Icons.system_update_alt_rounded, color: deepPink),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Uma novidade chegou!',
                      style: TextStyle(
                          color: ink,
                          fontWeight: FontWeight.w800,
                          fontSize: 18)),
                  Text('Miau Remédios · versão $version',
                      style: TextStyle(
                          color: muted,
                          fontSize: 12,
                          fontWeight: FontWeight.w500)),
                ],
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: surfaceColor,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: alertBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Icon(Icons.auto_awesome_rounded,
                          color: deepPink, size: 18),
                      const SizedBox(width: 7),
                      Text('O que mudou',
                          style: TextStyle(
                            color: deepPink,
                            fontWeight: FontWeight.w800,
                          )),
                    ]),
                    const SizedBox(height: 10),
                    ..._releaseNoteWidgets(notes),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline_rounded, color: muted, size: 16),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      'A atualização será baixada no aplicativo. Depois, o Android pedirá sua confirmação para instalar.',
                      style:
                          TextStyle(color: muted, fontSize: 12, height: 1.35),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Agora não'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Baixar atualização'),
          ),
        ],
      ),
    );

    if (accepted == true && mounted) {
      await _downloadAndInstallUpdate();
    }
  }

  Future<void> _downloadAndInstallUpdate() async {
    const owner = 'claralimasilva';
    const repository = 'miau-remedios';
    final updater = FlutterOtaUpdate(
      owner: owner,
      repo: repository,
      assetPattern: RegExp(r'^miau-remedios-[0-9]+\.[0-9]+\.[0-9]+\.apk$'),
    );

    var downloadingDialogOpen = false;
    StateSetter? updateProgressState;
    double? progress;

    try {
      downloadingDialogOpen = true;
      showMiauDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            updateProgressState = setDialogState;
            return AlertDialog(
              backgroundColor: blush,
              title: Text('Baixando atualização',
                  style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LinearProgressIndicator(value: progress, color: pink),
                  const SizedBox(height: 12),
                  Text(
                    progress == null
                        ? 'Conectando ao GitHub...'
                        : '${(progress! * 100).round()}%',
                    style: TextStyle(color: muted),
                  ),
                ],
              ),
            );
          },
        ),
      );

      // O mesmo mecanismo nativo do botão manual baixa o APK e inicia
      // o instalador do Android, sem encaminhar o usuário ao navegador.
      final release = await updater.checkForUpdate();
      if (release == null) {
        if (mounted && downloadingDialogOpen) {
          Navigator.of(context, rootNavigator: true).pop();
          downloadingDialogOpen = false;
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
                content: Text('A atualização não está mais disponível.')),
          );
        }
        return;
      }

      await updater.downloadAndInstall(
        release,
        onProgress: (received, total) {
          if (total > 0) {
            final newProgress = (received / total).clamp(0.0, 1.0).toDouble();
            updateProgressState?.call(() => progress = newProgress);
          }
        },
      );

      // downloadAndInstall termina quando o instalador do Android abre.
      if (mounted && downloadingDialogOpen) {
        Navigator.of(context, rootNavigator: true).pop();
        downloadingDialogOpen = false;
      }
    } catch (error) {
      if (mounted && downloadingDialogOpen) {
        Navigator.of(context, rootNavigator: true).pop();
        downloadingDialogOpen = false;
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível atualizar: $error')),
      );
    }
  }

  Future<void> _showLatestVersionDialog() async {
    if (!mounted) return;
    await showMiauDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: blush,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        title: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                  color: softPink, borderRadius: BorderRadius.circular(15)),
              child:
                  Icon(Icons.check_circle_rounded, color: deepPink, size: 25),
            ),
            const SizedBox(width: 12),
            Expanded(
                child: Text('Tudo atualizado!',
                    style: TextStyle(
                        color: ink,
                        fontWeight: FontWeight.w800,
                        fontSize: 18))),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CatFace(size: 82),
            const SizedBox(height: 12),
            Text(
              'Você já está usando a versão mais recente do Miau Remédios.',
              textAlign: TextAlign.center,
              style: TextStyle(color: ink, height: 1.4),
            ),
          ],
        ),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: pink),
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Entendi'),
          ),
        ],
      ),
    );
  }

  Future<void> _checkForAppUpdates() async {
    // Fluxo manual: mantém o aviso de verificação e informa quando já está atualizada.
    try {
      final release = await AppUpdateService.check();
      if (!mounted) return;
      if (release == null) {
        await _showLatestVersionDialog();
        return;
      }
      await _showAvailableUpdateDialog(
        version: release['version']!,
        notes: release['notes'] ?? '',
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('Não foi possível verificar atualizações: $error')),
      );
    }
  }

  Future<void> _requestNotificationAccess() async {
    try {
      final androidPlugin = notifications.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final notificationsGranted =
          await androidPlugin?.requestNotificationsPermission();
      var exactGranted = await androidPlugin?.canScheduleExactNotifications();
      if (exactGranted != true) {
        await androidPlugin?.requestExactAlarmsPermission();
        exactGranted = await androidPlugin?.canScheduleExactNotifications();
      }

      var scheduledCount = 0;
      if (notificationsGranted == true && exactGranted == true) {
        for (final medication in store.items) {
          for (final time in medication.times) {
            try {
              final parts = time.split(':');
              await NotificationService.scheduleDaily(
                id: medicationAlarmId(medication.id, time),
                medicationId: medication.id,
                scheduledTime: time,
                name: medication.name,
                amount: medication.amount,
                time: TimeOfDay(
                    hour: int.parse(parts[0]), minute: int.parse(parts[1])),
              );
              scheduledCount++;
            } catch (_) {
              debugPrint('Falha na operação de lembrete.');
            }
          }
        }
      }
      if (notificationsGranted == true && exactGranted == true) {
        await NotificationService.refreshFollowUps(store.items, store.history);
      }
      if (!mounted) return;
      final allPermissions =
          notificationsGranted == true && exactGranted == true;
      showMiauDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: blush,
          title: Text(
              allPermissions ? 'Alarmes autorizados' : 'Falta uma autorização'),
          content: Text(
            allPermissions
                ? 'Permissões liberadas. $scheduledCount de ${store.totalDoseCount} horários foram programados com horário exato, som Miau e vibração. Faça um teste pelo botão de notificação de teste.'
                : 'Para os lembretes funcionarem pontualmente, habilite as duas permissões: notificações e “Alarmes e lembretes”. Se o Android abriu a tela especial, ative o acesso, volte ao Miau Remédios e toque novamente em “Ativar notificações e alarmes” para reprogramar os horários.',
            style: TextStyle(color: ink),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Fechar'))
          ],
        ),
      );
      await _refreshNotificationAccess();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('Não foi possível configurar os alarmes: $error')),
      );
    }
  }

  Future<void> _openSettings() async {
    final controller = TextEditingController(text: store.profileName);
    await showMiauDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
                backgroundColor: blush,
                title: Text('Personalizar aplicativo'),
                content: SingleChildScrollView(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                  MiauAccountPanel(
                    readLocal: store.createBackupData,
                    restoreLocal: (data) => store.restoreBackupData(data,
                        requireAlarmSuccess: true),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: controller,
                    textCapitalization: TextCapitalization.words,
                    decoration:
                        const InputDecoration(labelText: 'Nome da pessoa'),
                  ),
                  const SizedBox(height: 18),
                  Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Aparência',
                          style: TextStyle(
                              fontWeight: FontWeight.w700, color: ink))),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    initialValue: store.themePreference,
                    decoration:
                        const InputDecoration(labelText: 'Tema do aplicativo'),
                    items: const [
                      DropdownMenuItem(
                          value: 'system',
                          child: Text('Automático (seguir celular)')),
                      DropdownMenuItem(value: 'light', child: Text('Claro')),
                      DropdownMenuItem(value: 'dark', child: Text('Escuro')),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        store.setThemePreference(value);
                        setDialogState(() {});
                      }
                    },
                  ),
                  const SizedBox(height: 8),
                  Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(dialogContext);
                          _checkForAppUpdates();
                        },
                        icon: const Icon(Icons.system_update_alt),
                        label: const Text('Verificar atualizações'),
                      )),
                  const SizedBox(height: 8),
                  Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: _requestNotificationAccess,
                        icon: const Icon(Icons.notifications_active_outlined),
                        label: const Text('Ativar notificações e alarmes'),
                      )),
                  const SizedBox(height: 6),
                  Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          try {
                            await NotificationService.showTestNotification();
                            if (dialogContext.mounted) {
                              ScaffoldMessenger.of(dialogContext).showSnackBar(
                                const SnackBar(
                                    content: Text(
                                        'Notificação de teste enviada. Confira a barra de notificações.')),
                              );
                            }
                          } catch (_) {
                            if (dialogContext.mounted) {
                              ScaffoldMessenger.of(dialogContext).showSnackBar(
                                const SnackBar(
                                    content:
                                        Text('Falha ao enviar notificação.')),
                              );
                            }
                          }
                        },
                        icon: const Icon(Icons.notification_important_outlined),
                        label: const Text('Enviar notificação de teste'),
                      )),
                  const SizedBox(height: 12),
                ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      child: Text('Cancelar')),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: pink),
                    onPressed: () async {
                      if (controller.text.trim().isEmpty) return;
                      await store.setProfileName(controller.text);
                      if (dialogContext.mounted) Navigator.pop(dialogContext);
                    },
                    child: Text('Salvar'),
                  ),
                ],
              )),
    );
    controller.dispose();
  }

  Future<void> _addMedication() async {
    final result = await showMiauDialog<Medication>(
      context: context,
      builder: (_) => const MedicationDialog(),
    );
    if (result != null) {
      try {
        await store.add(result);
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
                content: Text(
                    'Medicamento salvo, mas o alarme não foi programado: $error')),
          );
        }
      }
    }
  }
}

class MedicationList extends StatelessWidget {
  const MedicationList({super.key, required this.onAdd});
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 90),
        children: [
          Text('Meus remédios',
              style: TextStyle(
                  fontSize: 29, fontWeight: FontWeight.w800, color: ink)),
          Text('Organize seus medicamentos e horários.',
              style: TextStyle(color: muted)),
          const SizedBox(height: 20),
          if (store.items.isEmpty)
            const EmptyState(text: 'Você ainda não cadastrou medicamentos.'),
          ...store.items.map((m) => Card(
                color: surfaceColor,
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(22)),
                child: ListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                  leading: CircleAvatar(
                      backgroundColor: blush,
                      child: Icon(m.form.icon, color: pink)),
                  title: Text(m.name,
                      style:
                          TextStyle(fontWeight: FontWeight.w800, color: ink)),
                  subtitle: Text(
                    '${m.form == MedicationForm.unspecified ? '' : '${m.form.label} · '}'
                    '${m.amount} · ${m.times.join(' / ')}'
                    '${m.note.isEmpty ? '' : '\n${m.note}'}'
                    '${m.stockRemaining == null ? '\nEstoque não cadastrado' : '\nEstoque: ${m.stockLabel}'}'
                    '${m.estimatedStockDays == null ? '' : '\nDuração estimada: ${m.stockForecastLabel}'}'
                    '${m.needsRestock ? ' · Comprar mais' : ''}',
                    style: TextStyle(color: m.needsRestock ? deepPink : muted),
                  ),
                  isThreeLine: true,
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                      tooltip: 'Editar medicamento',
                      icon: Icon(Icons.edit_outlined, color: pink),
                      onPressed: () async {
                        final updated = await showMiauDialog<Medication>(
                          context: context,
                          builder: (_) => MedicationDialog(medication: m),
                        );
                        if (updated != null) await store.update(updated);
                      },
                    ),
                    IconButton(
                      tooltip: 'Excluir',
                      icon: Icon(Icons.delete_outline, color: muted),
                      onPressed: () async {
                        final ok = await showMiauDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                                  title: Text('Excluir medicamento?'),
                                  content: Text(
                                      'Deseja excluir ${m.name} e seu lembrete?'),
                                  actions: [
                                    TextButton(
                                        onPressed: () =>
                                            Navigator.pop(ctx, false),
                                        child: Text('Cancelar')),
                                    FilledButton(
                                        onPressed: () =>
                                            Navigator.pop(ctx, true),
                                        child: Text('Excluir')),
                                  ],
                                ));
                        if (ok == true) await store.delete(m);
                      },
                    ),
                  ]),
                ),
              )),
          const SizedBox(height: 14),
          OutlinedButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add),
              label: Text('Adicionar medicamento')),
        ],
      );
}

class MedicationDialog extends StatefulWidget {
  const MedicationDialog({super.key, this.medication});
  final Medication? medication;
  @override
  State<MedicationDialog> createState() => _MedicationDialogState();
}

class _MedicationDialogState extends State<MedicationDialog> {
  late final TextEditingController name;
  late final TextEditingController amount;
  late final TextEditingController note;
  late final TextEditingController stockRemaining;
  late final TextEditingController stockUnit;
  late final TextEditingController stockAlertAt;
  late final TextEditingController unitsPerDose;
  late List<TimeOfDay> times;
  late MedicationForm form;
  String? validationError;

  @override
  void initState() {
    super.initState();
    final medication = widget.medication;
    name = TextEditingController(text: medication?.name ?? '');
    form = medication?.form ?? MedicationForm.unspecified;
    amount = TextEditingController(text: medication?.amount ?? '');
    note = TextEditingController(text: medication?.note ?? '');
    stockRemaining = TextEditingController(
      text: medication?.stockRemaining == null
          ? ''
          : formatQuantity(medication!.stockRemaining!),
    );
    stockUnit =
        TextEditingController(text: medication?.stockUnit ?? 'unidades');
    stockAlertAt = TextEditingController(
      text: formatQuantity(medication?.stockAlertAt ?? 5.0),
    );
    unitsPerDose = TextEditingController(
      text: formatQuantity(medication?.unitsPerDose ?? 1.0),
    );
    final storedTimes = medication?.times ?? ['07:00'];
    times = storedTimes.map((value) {
      final parts = value.split(':');
      return TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
    }).toList()
      ..sort((a, b) => formatTimeOfDay(a).compareTo(formatTimeOfDay(b)));
  }

  @override
  void dispose() {
    name.dispose();
    amount.dispose();
    note.dispose();
    stockRemaining.dispose();
    stockUnit.dispose();
    stockAlertAt.dispose();
    unitsPerDose.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        backgroundColor: blush,
        title: Text(
          widget.medication == null ? 'Novo medicamento' : 'Editar medicamento',
          style: TextStyle(color: ink, fontWeight: FontWeight.w800),
        ),
        content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
              controller: name,
              textCapitalization: TextCapitalization.sentences,
              decoration:
                  const InputDecoration(labelText: 'Nome do medicamento')),
          const SizedBox(height: 8),
          DropdownButtonFormField<MedicationForm>(
            initialValue: form,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Tipo de medicamento'),
            items: MedicationForm.values.map((item) {
              return DropdownMenuItem(value: item, child: Text(item.label));
            }).toList(),
            onChanged: (value) {
              if (value == null) return;
              setState(() {
                if (widget.medication == null &&
                    stockRemaining.text.trim().isEmpty &&
                    stockUnit.text == form.unit) {
                  stockUnit.text = value.unit;
                }
                form = value;
              });
            },
          ),
          const SizedBox(height: 8),
          TextField(
              controller: amount,
              decoration: const InputDecoration(
                  labelText: 'Dose prescrita',
                  hintText: 'Informe a quantidade e a unidade')),
          const SizedBox(height: 8),
          TextField(
              controller: note,
              decoration:
                  const InputDecoration(labelText: 'Observação (opcional)')),
          const SizedBox(height: 16),
          Align(
              alignment: Alignment.centerLeft,
              child: Text('Controle de estoque',
                  style:
                      TextStyle(color: deepPink, fontWeight: FontWeight.w800))),
          const SizedBox(height: 5),
          TextField(
            controller: stockRemaining,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Quantidade restante',
              hintText: 'Ex.: 30 ou 120,5',
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: stockUnit,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Unidade do estoque',
              hintText: 'Ex.: comprimidos, cápsulas ou mL',
            ),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
                child: TextField(
              controller: stockAlertAt,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration:
                  const InputDecoration(labelText: 'Avisar quando restarem'),
            )),
            const SizedBox(width: 12),
            Expanded(
                child: TextField(
              controller: unitsPerDose,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Unidades por dose'),
            )),
          ]),
          const SizedBox(height: 4),
          Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Ao marcar uma dose como tomada, o estoque será reduzido automaticamente.',
                style: TextStyle(color: muted, fontSize: 12),
              )),
          const SizedBox(height: 12),
          Align(
              alignment: Alignment.centerLeft,
              child: Text('Horários diários',
                  style:
                      TextStyle(color: deepPink, fontWeight: FontWeight.w800))),
          const SizedBox(height: 7),
          Wrap(spacing: 8, runSpacing: 6, children: [
            ...times.map((scheduled) => InputChip(
                  avatar: Icon(Icons.alarm, size: 16, color: deepPink),
                  label: Text(formatTimeOfDay(scheduled)),
                  tooltip: 'Toque para alterar este horário',
                  onPressed: () async {
                    final selected = await showTimePicker(
                      context: context,
                      initialTime: scheduled,
                    );
                    if (selected == null) return;
                    final formatted = formatTimeOfDay(selected);
                    final duplicate = times.any((existing) =>
                        existing != scheduled &&
                        formatTimeOfDay(existing) == formatted);
                    if (duplicate) {
                      setState(() =>
                          validationError = 'Esse horário já foi adicionado.');
                      return;
                    }
                    setState(() {
                      final index = times.indexOf(scheduled);
                      if (index >= 0) times[index] = selected;
                      times.sort((a, b) =>
                          formatTimeOfDay(a).compareTo(formatTimeOfDay(b)));
                      validationError = null;
                    });
                  },
                  onDeleted: times.length > 1
                      ? () => setState(() => times.remove(scheduled))
                      : null,
                )),
            ActionChip(
              avatar: Icon(Icons.add, color: pink),
              label: const Text('Adicionar horário'),
              onPressed: () async {
                final selected = await showTimePicker(
                  context: context,
                  initialTime: times.isEmpty
                      ? const TimeOfDay(hour: 7, minute: 0)
                      : times.last,
                );
                if (selected == null) return;
                final formatted = formatTimeOfDay(selected);
                if (times.any(
                    (existing) => formatTimeOfDay(existing) == formatted)) {
                  setState(() =>
                      validationError = 'Esse horário já foi adicionado.');
                  return;
                }
                setState(() {
                  times.add(selected);
                  times.sort((a, b) =>
                      formatTimeOfDay(a).compareTo(formatTimeOfDay(b)));
                  validationError = null;
                });
              },
            ),
          ]),
          const SizedBox(height: 4),
          Text(
              'Toque em um horário para alterá-lo ou use “Adicionar horário” para incluir outros.',
              style: TextStyle(color: muted, fontSize: 12)),
          if (validationError != null)
            Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  validationError!,
                  style: TextStyle(color: Colors.red, fontSize: 12),
                )),
        ])),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: pink),
            onPressed: () {
              final stockText = stockRemaining.text.trim();
              double? parseQuantity(String value) =>
                  double.tryParse(value.trim().replaceAll(',', '.'));
              final stock = stockText.isEmpty ? null : parseQuantity(stockText);
              final alert = parseQuantity(stockAlertAt.text);
              final doseUnits = parseQuantity(unitsPerDose.text);
              if (name.text.trim().isEmpty || amount.text.trim().isEmpty) {
                setState(() => validationError =
                    'Informe o nome e a dose do medicamento.');
                return;
              }
              if ((stockText.isNotEmpty &&
                      (stock == null || !stock.isFinite || stock < 0)) ||
                  alert == null ||
                  !alert.isFinite ||
                  alert < 0 ||
                  doseUnits == null ||
                  !doseUnits.isFinite ||
                  doseUnits <= 0 ||
                  stockUnit.text.trim().isEmpty) {
                setState(() => validationError =
                    'Confira os valores do estoque e informe uma unidade válida.');
                return;
              }
              final previous = widget.medication;
              final id = previous?.id ??
                  DateTime.now().microsecondsSinceEpoch.remainder(2147483647);
              Navigator.pop(
                  context,
                  Medication(
                    id: id,
                    name: name.text.trim(),
                    amount: amount.text.trim(),
                    time: formatTimeOfDay(times.first),
                    times: times.map(formatTimeOfDay).toList(),
                    note: note.text.trim(),
                    taken: previous?.taken ?? false,
                    takenDate: previous?.takenDate,
                    stockRemaining: stock,
                    stockUnit: stockUnit.text.trim(),
                    stockAlertAt: alert,
                    unitsPerDose: doseUnits,
                    form: form,
                  ));
            },
            child: Text('Salvar'),
          ),
        ],
      );
}

class CatFace extends StatelessWidget {
  const CatFace({super.key, this.size = 64, this.skinId, this.accessoryId});
  final double size;
  final String? skinId;
  final String? accessoryId;
  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: CatPainter(
            skinId: skinId ?? store.equippedSkin,
            accessoryId: accessoryId ?? store.equippedItem,
          ),
        ),
      );
}

class CatPainter extends CustomPainter {
  const CatPainter({this.skinId = 'default', this.accessoryId = 'default'});
  final String skinId;
  final String accessoryId;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 100;
    final fill = Paint()..style = PaintingStyle.fill;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Todas as skins usam o mesmo molde, olhos, focinho, bochechas e traço.
    // A identidade de cada raça aparece apenas nas cores e em marcas suaves.
    Color headColor = const Color(0xFFFFF8FA);
    Color innerEarColor = const Color(0xFFF4B8CD);
    Color eyeColor = const Color(0xFF765164);
    Color markingColor = const Color(0xFFDABCC8);
    Color whiskerColor = const Color(0xFFD7A0B5);
    Color noseColor = const Color(0xFFE99BB8);
    Color cheekColor = const Color(0xFFF5C2D3);

    switch (skinId) {
      case 'siamese':
        headColor = const Color(0xFFFFEEDC);
        innerEarColor = const Color(0xFFD9B5A7);
        eyeColor = const Color(0xFF78AFCB);
        markingColor = const Color(0xFFC6A092);
        whiskerColor = const Color(0xFFD7AFA4);
        noseColor = const Color(0xFFD99E9F);
        break;
      case 'persian':
        headColor = const Color(0xFFF0E9E5);
        innerEarColor = const Color(0xFFE6BFCB);
        eyeColor = const Color(0xFF9785A0);
        markingColor = const Color(0xFFD3C4C1);
        whiskerColor = const Color(0xFFC7AEB9);
        noseColor = const Color(0xFFD99EAE);
        break;
      case 'maine_coon':
        headColor = const Color(0xFFFFD9B8);
        innerEarColor = const Color(0xFFE9AFA0);
        eyeColor = const Color(0xFF82A77B);
        markingColor = const Color(0xFFD89A76);
        whiskerColor = const Color(0xFFD2A18C);
        noseColor = const Color(0xFFE6A0A7);
        break;
      case 'ragdoll':
        headColor = const Color(0xFFFFF0E5);
        innerEarColor = const Color(0xFFDCC4C0);
        eyeColor = const Color(0xFF79AFCB);
        markingColor = const Color(0xFFD0B7AC);
        whiskerColor = const Color(0xFFD1B5AE);
        noseColor = const Color(0xFFDFA4B0);
        break;
      case 'bengal':
        headColor = const Color(0xFFFFE2B8);
        innerEarColor = const Color(0xFFE9B99A);
        eyeColor = const Color(0xFF86A66E);
        markingColor = const Color(0xFFC9955F);
        whiskerColor = const Color(0xFFD1A47D);
        noseColor = const Color(0xFFE2A0A0);
        break;
      case 'scottish_fold':
        headColor = const Color(0xFFE4DEE9);
        innerEarColor = const Color(0xFFD5B7CC);
        eyeColor = const Color(0xFFB59A62);
        markingColor = const Color(0xFFBEB1C8);
        whiskerColor = const Color(0xFFC4B4C7);
        noseColor = const Color(0xFFDDA2B7);
        break;
      case 'bombay':
        headColor = const Color(0xFF77717F);
        innerEarColor = const Color(0xFFB18DA5);
        eyeColor = const Color(0xFFE0BB69);
        markingColor = const Color(0xFF938797);
        whiskerColor = const Color(0xFFD4B9CE);
        noseColor = const Color(0xFFD6A2B8);
        cheekColor = const Color(0xFF9A8297);
        break;
    }

    // Silhueta única do gatinho padrão, preservada em todas as raças.
    final head = Path()
      ..moveTo(14 * s, 43 * s)
      ..lineTo(18 * s, 12 * s)
      ..quadraticBezierTo(19 * s, 7 * s, 24 * s, 11 * s)
      ..lineTo(43 * s, 29 * s)
      ..quadraticBezierTo(50 * s, 26 * s, 57 * s, 29 * s)
      ..lineTo(76 * s, 11 * s)
      ..quadraticBezierTo(81 * s, 7 * s, 82 * s, 12 * s)
      ..lineTo(86 * s, 43 * s)
      ..quadraticBezierTo(95 * s, 55 * s, 89 * s, 73 * s)
      ..quadraticBezierTo(81 * s, 94 * s, 50 * s, 95 * s)
      ..quadraticBezierTo(19 * s, 94 * s, 11 * s, 73 * s)
      ..quadraticBezierTo(5 * s, 55 * s, 14 * s, 43 * s)
      ..close();
    fill.color = headColor;
    canvas.drawPath(head, fill);

    // Interior das orelhas mantém o mesmo formato e proporção em todas as skins.
    fill.color = innerEarColor;
    final leftEar = Path()
      ..moveTo(23 * s, 34 * s)
      ..lineTo(25 * s, 17 * s)
      ..lineTo(40 * s, 31 * s)
      ..close();
    final rightEar = Path()
      ..moveTo(77 * s, 34 * s)
      ..lineTo(75 * s, 17 * s)
      ..lineTo(60 * s, 31 * s)
      ..close();
    canvas.drawPath(leftEar, fill);
    canvas.drawPath(rightEar, fill);

    // Marcas de raça discretas, desenhadas com a mesma linguagem arredondada.
    if (skinId == 'siamese' || skinId == 'ragdoll') {
      // Pontas coloridas suaves nas laterais do rosto, sem cobrir os olhos.
      fill.color = markingColor.withValues(alpha: 0.52);
      canvas.drawOval(
          Rect.fromCenter(
              center: Offset(19 * s, 51 * s), width: 12 * s, height: 21 * s),
          fill);
      canvas.drawOval(
          Rect.fromCenter(
              center: Offset(81 * s, 51 * s), width: 12 * s, height: 21 * s),
          fill);
      fill.color = headColor;
      canvas.drawCircle(Offset(19 * s, 51 * s), 3.5 * s, fill);
      canvas.drawCircle(Offset(81 * s, 51 * s), 3.5 * s, fill);
    } else if (skinId == 'maine_coon') {
      stroke.color = markingColor.withValues(alpha: 0.75);
      stroke.strokeWidth = 2.1 * s;
      final stripes = Path()
        ..moveTo(39 * s, 31 * s)
        ..quadraticBezierTo(36 * s, 37 * s, 38 * s, 42 * s)
        ..moveTo(50 * s, 29 * s)
        ..quadraticBezierTo(48 * s, 35 * s, 50 * s, 40 * s)
        ..moveTo(61 * s, 31 * s)
        ..quadraticBezierTo(64 * s, 37 * s, 62 * s, 42 * s);
      canvas.drawPath(stripes, stroke);
    } else if (skinId == 'persian') {
      // Pelagem mais cheia sugerida por três curvas curtas nas bochechas.
      stroke.color = markingColor.withValues(alpha: 0.7);
      stroke.strokeWidth = 1.8 * s;
      final fluff = Path()
        ..moveTo(13 * s, 72 * s)
        ..quadraticBezierTo(18 * s, 78 * s, 22 * s, 76 * s)
        ..moveTo(87 * s, 72 * s)
        ..quadraticBezierTo(82 * s, 78 * s, 78 * s, 76 * s);
      canvas.drawPath(fluff, stroke);
    } else if (skinId == 'bengal') {
      fill.color = markingColor.withValues(alpha: 0.72);
      for (final spot in <Offset>[
        Offset(35 * s, 39 * s),
        Offset(50 * s, 35 * s),
        Offset(65 * s, 39 * s),
        Offset(23 * s, 57 * s),
        Offset(77 * s, 57 * s),
      ]) {
        canvas.drawOval(
            Rect.fromCenter(center: spot, width: 4.4 * s, height: 3.2 * s),
            fill);
      }
    } else if (skinId == 'scottish_fold') {
      // Pequenos vincos sugerem a orelha dobrada, sem alterar a silhueta-base.
      stroke.color = markingColor;
      stroke.strokeWidth = 2 * s;
      final folds = Path()
        ..moveTo(18 * s, 17 * s)
        ..quadraticBezierTo(23 * s, 14 * s, 28 * s, 19 * s)
        ..moveTo(82 * s, 17 * s)
        ..quadraticBezierTo(77 * s, 14 * s, 72 * s, 19 * s);
      canvas.drawPath(folds, stroke);
    }

    // Olhos, brilho, nariz, sorriso, bochechas e bigodes iguais ao mascote original.
    fill.color = eyeColor;
    canvas.drawOval(
        Rect.fromCenter(
            center: Offset(35 * s, 55 * s), width: 7 * s, height: 9 * s),
        fill);
    canvas.drawOval(
        Rect.fromCenter(
            center: Offset(65 * s, 55 * s), width: 7 * s, height: 9 * s),
        fill);
    fill.color = Colors.white;
    canvas.drawCircle(Offset(36.3 * s, 53.2 * s), 1.3 * s, fill);
    canvas.drawCircle(Offset(66.3 * s, 53.2 * s), 1.3 * s, fill);

    fill.color = cheekColor;
    canvas.drawOval(
        Rect.fromCenter(
            center: Offset(25 * s, 69 * s), width: 15 * s, height: 8 * s),
        fill);
    canvas.drawOval(
        Rect.fromCenter(
            center: Offset(75 * s, 69 * s), width: 15 * s, height: 8 * s),
        fill);

    stroke.color = whiskerColor;
    stroke.strokeWidth = 1.5 * s;
    final whiskers = Path()
      ..moveTo(15 * s, 61 * s)
      ..lineTo(5 * s, 58 * s)
      ..moveTo(15 * s, 67 * s)
      ..lineTo(4 * s, 68 * s)
      ..moveTo(85 * s, 61 * s)
      ..lineTo(95 * s, 58 * s)
      ..moveTo(85 * s, 67 * s)
      ..lineTo(96 * s, 68 * s);
    canvas.drawPath(whiskers, stroke);

    fill.color = noseColor;
    final nose = Path()
      ..moveTo(46 * s, 62 * s)
      ..quadraticBezierTo(50 * s, 60 * s, 54 * s, 62 * s)
      ..lineTo(50 * s, 67 * s)
      ..close();
    canvas.drawPath(nose, fill);
    stroke.color = const Color(0xFF765164);
    stroke.strokeWidth = 2.0 * s;
    final mouth = Path()
      ..moveTo(50 * s, 66 * s)
      ..quadraticBezierTo(49 * s, 76 * s, 42 * s, 72 * s)
      ..moveTo(50 * s, 66 * s)
      ..quadraticBezierTo(51 * s, 76 * s, 58 * s, 72 * s);
    canvas.drawPath(mouth, stroke);

    // Acessórios que já podem ser comprados na lojinha.
    if (accessoryId == 'pink_bow') {
      fill.color = const Color(0xFFE878A5);
      final bow = Path()
        ..moveTo(29 * s, 23 * s)
        ..quadraticBezierTo(19 * s, 13 * s, 18 * s, 25 * s)
        ..quadraticBezierTo(22 * s, 33 * s, 30 * s, 27 * s)
        ..moveTo(31 * s, 23 * s)
        ..quadraticBezierTo(40 * s, 13 * s, 42 * s, 25 * s)
        ..quadraticBezierTo(38 * s, 33 * s, 30 * s, 27 * s);
      canvas.drawPath(bow, fill);
      canvas.drawCircle(Offset(30 * s, 25 * s), 3 * s,
          Paint()..color = const Color(0xFFB94779));
    } else if (accessoryId == 'flower_crown') {
      stroke.color = const Color(0xFF78A66B);
      stroke.strokeWidth = 2 * s;
      final stem = Path()
        ..moveTo(25 * s, 34 * s)
        ..quadraticBezierTo(50 * s, 12 * s, 75 * s, 34 * s);
      canvas.drawPath(stem, stroke);
      for (final center in <Offset>[
        Offset(31 * s, 27 * s),
        Offset(42 * s, 20 * s),
        Offset(55 * s, 20 * s),
        Offset(68 * s, 27 * s)
      ]) {
        fill.color = const Color(0xFFFFD5E3);
        for (var i = 0; i < 5; i++) {
          final angle = i * 6.283185307179586 / 5;
          canvas.drawCircle(
              Offset(center.dx + 3 * s * math.cos(angle),
                  center.dy + 3 * s * math.sin(angle)),
              2.2 * s,
              fill);
        }
        fill.color = const Color(0xFFE8B64F);
        canvas.drawCircle(center, 1.6 * s, fill);
      }
    } else if (accessoryId == 'starry_theme') {
      stroke.color = const Color(0xFFE6B95C);
      stroke.strokeWidth = 1.8 * s;
      for (final point in <Offset>[
        Offset(10 * s, 42 * s),
        Offset(90 * s, 42 * s),
        Offset(50 * s, 8 * s)
      ]) {
        canvas.drawLine(Offset(point.dx - 3 * s, point.dy),
            Offset(point.dx + 3 * s, point.dy), stroke);
        canvas.drawLine(Offset(point.dx, point.dy - 3 * s),
            Offset(point.dx, point.dy + 3 * s), stroke);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CatPainter oldDelegate) =>
      oldDelegate.skinId != skinId || oldDelegate.accessoryId != accessoryId;
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.text});
  final String text;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
            color: surfaceColor, borderRadius: BorderRadius.circular(22)),
        child: Column(children: [
          CatFace(size: 70),
          const SizedBox(height: 10),
          Text(text,
              textAlign: TextAlign.center, style: TextStyle(color: muted)),
        ]),
      );
}

String formatQuantity(double value) => value == value.roundToDouble()
    ? value.toInt().toString()
    : value.toString().replaceAll('.', ',');

extension FirstOrNull<E> on Iterable<E> {
  E? get firstOrNull => isEmpty ? null : first;
}
