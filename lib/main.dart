import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:intl/date_symbol_data_local.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_ota_update/flutter_ota_update.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:url_launcher/url_launcher.dart';

bool get _darkPalette => store.themePreference == 'dark' ||
    (store.themePreference == 'system' &&
        WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark);
Color get blush => _darkPalette ? const Color(0xFF191419) : const Color(0xFFFFF3F7);
Color get pink => _darkPalette ? const Color(0xFFE58AB2) : const Color(0xFFC0447B);
Color get deepPink => _darkPalette ? const Color(0xFFF0A5C5) : const Color(0xFFAD356B);
Color get ink => _darkPalette ? const Color(0xFFF7EAF0) : const Color(0xFF34232D);
Color get muted => _darkPalette ? const Color(0xFFBDAAB5) : const Color(0xFF927985);
Color get surfaceColor => _darkPalette ? const Color(0xFF29212A) : Colors.white;
Color get softPink => _darkPalette ? const Color(0xFF49303D) : const Color(0xFFF8D7E5);
Color get progressTrack => _darkPalette ? const Color(0xFF49303D) : const Color(0xFFF7DCE7);
Color get alertSurface => _darkPalette ? const Color(0xFF422936) : const Color(0xFFFFE8EF);
Color get alertBorder => _darkPalette ? const Color(0xFF704459) : const Color(0xFFF5C9D8);
Color get disabledSurface => _darkPalette ? const Color(0xFF403640) : const Color(0xFFE9E2E6);

final notifications = FlutterLocalNotificationsPlugin();
const _notificationSettingsChannel = MethodChannel('miau_remedios/notification_settings');


class AppUpdateService {
  static const _releaseApi =
      'https://api.github.com/repos/claralimasilva/miau-remedios/releases/latest';

  static Future<Map<String, String>?> check() async {
    final packageInfo = await PackageInfo.fromPlatform();
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final request = await client.getUrl(Uri.parse(_releaseApi))
          .timeout(const Duration(seconds: 10));
      request.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
      request.headers.set(HttpHeaders.userAgentHeader, 'Miau-Remedios-Android');
      final response = await request.close().timeout(const Duration(seconds: 10));
      if (response.statusCode != HttpStatus.ok) return null;
      final body = await utf8.decoder.bind(response).join()
          .timeout(const Duration(seconds: 10));
      final release = jsonDecode(body) as Map<String, dynamic>;
      final tag = (release['tag_name'] as String? ?? '').replaceFirst(RegExp(r'^[vV]'), '');
      if (tag.isEmpty || !_isNewer(tag, packageInfo.version)) return null;

      final assets = (release['assets'] as List<dynamic>? ?? const []);
      final apk = assets.cast<Map<String, dynamic>>().where((asset) =>
          (asset['name'] as String? ?? '').toLowerCase().endsWith('.apk')).firstOrNull;
      final downloadUrl = apk?['browser_download_url'] as String?;
      if (downloadUrl == null || downloadUrl.isEmpty) return null;

      return {
        'version': tag,
        'currentVersion': packageInfo.version,
        'notes': (release['body'] as String? ?? '').trim(),
        'downloadUrl': downloadUrl,
      };
    } finally {
      client.close(force: true);
    }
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

  // Evita que uma exceção de construção produza apenas uma tela cinza.
  ErrorWidget.builder = (details) {
    debugPrint('Erro ao construir a interface: ${details.exceptionAsString()}');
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
  } catch (error, stack) {
    debugPrint('Não foi possível carregar os dados de data pt_BR: $error');
    debugPrintStack(stackTrace: stack);
  }
  runApp(const RemediosApp());

  // As notificações são opcionais para a interface funcionar. Se o plugin
  // falhar em algum aparelho, o app continua abrindo normalmente.
  NotificationService.initialize().catchError((Object error, StackTrace stack) {
    debugPrint('Não foi possível inicializar as notificações: $error');
    debugPrintStack(stackTrace: stack);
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
    await _notificationSettingsChannel.invokeMethod<void>('openNotificationSettings');
  }
}

class NotificationService {
  static Future<void>? _initializing;
  static const channelId = 'medication_reminders_v6';

  static Future<void> initialize() {
    return _initializing ??= _initialize();
  }

  static Future<void> _initialize() async {
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('America/Fortaleza'));
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const settings = InitializationSettings(android: android);
    await notifications.initialize(settings);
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
    required String name,
    required String amount,
    required TimeOfDay time,
  }) async {
    await initialize();
    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(
      tz.local, now.year, now.month, now.day, time.hour, time.minute,
    );
    if (!scheduled.isAfter(now)) scheduled = scheduled.add(const Duration(days: 1));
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
      ),
    );
    // Não usar fallback inexact: para lembretes de medicamento, um atraso
    // silencioso seria pior que informar claramente que falta permissão.
    await notifications.zonedSchedule(
      id, 'Miau Remédios · Hora do remédio', '$name · $amount', scheduled, details,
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
  final unique = values.map((value) => value.trim()).where((value) =>
      RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(value)).toSet().toList()
    ..sort();
  if (unique.isEmpty) return ['07:00'];
  return unique;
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

  bool get needsRestock =>
      stockRemaining != null && stockRemaining! <= stockAlertAt;

  String get stockLabel => stockRemaining == null
      ? 'Estoque não cadastrado'
      : '${formatQuantity(stockRemaining!)} $stockUnit';

  Map<String, dynamic> toJson() => {
    'id': id, 'name': name, 'amount': amount, 'time': time, 'times': times,
    'note': note, 'taken': taken, 'takenDate': takenDate,
    'stockRemaining': stockRemaining,
    'stockUnit': stockUnit, 'stockAlertAt': stockAlertAt,
    'unitsPerDose': unitsPerDose,
  };

  factory Medication.fromJson(Map<String, dynamic> json) => Medication(
    id: json['id'], name: json['name'], amount: json['amount'],
    time: json['time'] ?? ((json['times'] as List?)?.firstOrNull ?? '07:00'),
    times: (json['times'] as List?)?.map((value) => value.toString()).toList(),
    note: json['note'] ?? '',
    taken: json['taken'] ?? false,
    takenDate: json['takenDate'] as String?,
    stockRemaining: (json['stockRemaining'] as num?)?.toDouble(),
    stockUnit: json['stockUnit'] ?? 'unidades',
    stockAlertAt: (json['stockAlertAt'] as num?)?.toDouble() ?? 5.0,
    unitsPerDose: (json['unitsPerDose'] as num?)?.toDouble() ?? 1.0,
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
  });

  final int medicationId;
  final String medicationName;
  final String amount;
  final String scheduledTime;
  final String dateKey;
  final DateTime? takenAt;
  final bool coinsAwarded;
  final double stockConsumed;

  Map<String, dynamic> toJson() => {
    'medicationId': medicationId,
    'medicationName': medicationName,
    'amount': amount,
    'scheduledTime': scheduledTime,
    'dateKey': dateKey,
    'takenAt': takenAt?.toIso8601String(),
    'coinsAwarded': coinsAwarded,
    'stockConsumed': stockConsumed,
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
  );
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
  }

  Future<void> setProfileName(String value) async {
    final cleaned = value.trim();
    if (cleaned.isEmpty) return;
    profileName = cleaned;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_profileKey, cleaned);
    notifyListeners();
  }
  int _nextId = 1;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      profileName = prefs.getString(_profileKey) ?? '';
      themePreference = prefs.getString(_themeKey) ?? 'system';
      coins = prefs.getInt(_coinsKey) ?? 0;
      ownedItems = (prefs.getStringList(_ownedKey) ?? ['default']).toSet();
      equippedItem = prefs.getString(_equippedKey) ?? 'default';
      ownedSkins = (prefs.getStringList(_ownedSkinsKey) ?? ['default']).toSet();
      equippedSkin = prefs.getString(_equippedSkinKey) ?? 'default';
      if (!ownedSkins.contains(equippedSkin)) equippedSkin = 'default';
      final rawHistory = prefs.getString(_historyKey);
      if (rawHistory != null) {
        final decodedHistory = (jsonDecode(rawHistory) as List)
            .map((entry) => DoseRecord.fromJson(entry as Map<String, dynamic>))
            .toList();
        history
          ..clear()
          ..addAll(decodedHistory);
      }

      final raw = prefs.getString(_key);
      if (raw != null) {
        final list = (jsonDecode(raw) as List)
            .map((e) => Medication.fromJson(e)).toList();
        items
          ..clear()
          ..addAll(list);

        // Migra somente o estado antigo que ainda existe. Versões anteriores
        // não guardavam histórico diário; portanto, não inventamos datas/horas.
        for (final medication in items) {
          final oldDate = medication.takenDate;
          if (medication.taken && oldDate != null &&
              !history.any((record) => record.medicationId == medication.id && record.dateKey == oldDate)) {
            history.add(DoseRecord(
              medicationId: medication.id,
              medicationName: medication.name,
              amount: medication.amount,
              scheduledTime: medication.time,
              dateKey: oldDate,
              takenAt: null,
              coinsAwarded: true,
              stockConsumed: medication.stockRemaining == null ? 0 : medication.unitsPerDose,
            ));
          }
        }

        final today = doseDateKey(DateTime.now());
        for (final medication in items) {
          final hasAllToday = medication.times.every((time) => history.any((record) =>
              record.medicationId == medication.id &&
              record.dateKey == today && record.scheduledTime == time));
          medication.taken = hasAllToday;
          medication.takenDate = hasAllToday ? today : null;
        }
        if (items.isNotEmpty) {
          _nextId = items.map((e) => e.id).reduce((a, b) => a > b ? a : b) + 1;
        }
      }
    } catch (error, stack) {
      debugPrint('Não foi possível carregar os medicamentos salvos: $error');
      debugPrintStack(stackTrace: stack);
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
            await NotificationService.scheduleDaily(
              id: medicationAlarmId(medication.id, time),
              name: medication.name, amount: medication.amount,
              time: TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1])),
            );
          } catch (error, stack) {
            debugPrint('Falha ao restaurar alarme de ${medication.name} às $time: $error');
            debugPrintStack(stackTrace: stack);
          }
        }
      }
    } catch (error, stack) {
      debugPrint('Falha ao restaurar alarmes: $error');
      debugPrintStack(stackTrace: stack);
    }
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(items.map((e) => e.toJson()).toList()));
    await prefs.setString(_historyKey, jsonEncode(history.map((e) => e.toJson()).toList()));
    await prefs.setInt(_coinsKey, coins);
    await prefs.setStringList(_ownedKey, ownedItems.toList());
    await prefs.setString(_equippedKey, equippedItem);
    await prefs.setStringList(_ownedSkinsKey, ownedSkins.toList());
    await prefs.setString(_equippedSkinKey, equippedSkin);
    notifyListeners();
  }

  Future<void> add(Medication medication) async {
    items.add(medication);
    await _save();
    for (final time in medication.times) {
      final parts = time.split(':');
      await NotificationService.scheduleDaily(
        id: medicationAlarmId(medication.id, time),
        name: medication.name,
        amount: medication.amount,
        time: TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1])),
      );
    }
  }

  Future<bool> recordDose(
    Medication medication,
    DateTime takenAt, {
    String? scheduledTime,
  }) async {
    final date = doseDateKey(takenAt);
    final doseSlot = scheduledTime ?? formatTimeOfDay(TimeOfDay.fromDateTime(takenAt));
    final alreadyRecorded = history.any((record) =>
        record.medicationId == medication.id &&
        record.dateKey == date && record.scheduledTime == doseSlot);
    if (alreadyRecorded) return false;

    // Toda tomada confirmada pelo usuário, inclusive quando registrada
    // depois da meia-noite, recebe moedas. O histórico impede duplicidade.
    const awardedCoins = true;
    final today = doseDateKey(DateTime.now());
    // Registros retroativos documentam uma tomada passada, mas não podem
    // descontar do estoque atual do aparelho.
    final consumed = date == today && medication.stockRemaining != null
        ? medication.unitsPerDose : 0.0;
    if (consumed > 0 && medication.stockRemaining != null) {
      medication.stockRemaining = (medication.stockRemaining! - consumed)
          .clamp(0.0, 1e12).toDouble();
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
      return (b.takenAt ?? DateTime(1970)).compareTo(a.takenAt ?? DateTime(1970));
    });

    if (date == today) {
      medication.taken = medication.times.every((time) => history.any((record) =>
          record.medicationId == medication.id &&
          record.dateKey == today && record.scheduledTime == time));
      medication.takenDate = medication.taken ? date : null;
    }
    await _save();
    return true;
  }

  Future<void> removeDoseRecord(DoseRecord record) async {
    final index = history.indexWhere((item) =>
        item.medicationId == record.medicationId &&
        item.dateKey == record.dateKey &&
        item.scheduledTime == record.scheduledTime &&
        item.takenAt == record.takenAt);
    if (index < 0) return;
    final removed = history.removeAt(index);
    final medication = items.where((item) => item.id == removed.medicationId).firstOrNull;
    if (medication != null && medication.stockRemaining != null && removed.stockConsumed > 0) {
      medication.stockRemaining = medication.stockRemaining! + removed.stockConsumed;
    }
    if (removed.coinsAwarded) coins = (coins - 5).clamp(0, 1 << 30).toInt();

    final today = doseDateKey(DateTime.now());
    if (medication != null && removed.dateKey == today) {
      final allToday = medication.times.every((time) => history.any((item) =>
          item.medicationId == medication.id &&
          item.dateKey == today && item.scheduledTime == time));
      medication.taken = allToday;
      medication.takenDate = allToday ? today : null;
    }
    await _save();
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
      takenAt: DateTime(date.year, date.month, date.day, takenAt.hour, takenAt.minute),
      coinsAwarded: original.coinsAwarded,
      stockConsumed: original.stockConsumed,
    );
    await _save();
  }

  DoseRecord? recordFor(Medication medication, DateTime date, String scheduledTime) {
    final key = doseDateKey(date);
    return history.where((record) =>
        record.medicationId == medication.id &&
        record.dateKey == key &&
        record.scheduledTime == scheduledTime).firstOrNull;
  }

  Future<void> update(Medication medication) async {
    final index = items.indexWhere((item) => item.id == medication.id);
    if (index < 0) return;
    final previous = items[index];
    await NotificationService.cancel(previous.id); // Legacy one-alarm-per-medication ID.
    for (final oldTime in previous.times) {
      await NotificationService.cancel(medicationAlarmId(previous.id, oldTime));
    }
    items[index] = medication;
    await _save();
    for (final time in medication.times) {
      final parts = time.split(':');
      await NotificationService.scheduleDaily(
        id: medicationAlarmId(medication.id, time),
        name: medication.name,
        amount: medication.amount,
        time: TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1])),
      );
    }
  }

  Future<bool> buyItem(String id, int price) async {
    if (ownedItems.contains(id)) { equippedItem = id; await _save(); return true; }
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
    await _save();
  }

  int get takenCount {
    final today = doseDateKey(DateTime.now());
    return items.fold<int>(0, (count, medication) => count + medication.times.where((time) =>
        history.any((record) => record.medicationId == medication.id &&
            record.dateKey == today && record.scheduledTime == time)).length);
  }

  int get totalDoseCount => items.fold<int>(0, (sum, item) => sum + item.times.length);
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
          : store.themePreference == 'light' ? ThemeMode.light : ThemeMode.system,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        scaffoldBackgroundColor: const Color(0xFFFFF3F7),
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFFC0447B), brightness: Brightness.light, surface: const Color(0xFFFFF3F7)),
        fontFamily: 'Roboto',
        appBarTheme: AppBarTheme(backgroundColor: Color(0xFFFFF3F7), foregroundColor: Color(0xFF34232D), elevation: 0),
        cardTheme: const CardThemeData(color: Colors.white),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF191419),
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFFE58AB2), brightness: Brightness.dark, surface: const Color(0xFF29212A)),
        fontFamily: 'Roboto',
        appBarTheme: AppBarTheme(backgroundColor: Color(0xFF191419), foregroundColor: Color(0xFFF7EAF0), elevation: 0),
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
    if (mounted) await _checkForUpdates();
  }

  Future<void> _checkForUpdates() async {
    try {
      final update = await AppUpdateService.check();
      if (!mounted || update == null) return;
      final notes = update['notes'] ?? '';
      await showDialog<void>(
        context: context,
        barrierDismissible: true,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: blush,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
          title: const Text('Uma atualização está disponível!'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420, maxHeight: 360),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CatFace(size: 76),
                  const SizedBox(height: 10),
                  Text('Miau Remédios ${update['version']}',
                    style: TextStyle(color: deepPink, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  Text('Versão instalada: ${update['currentVersion']}',
                    style: TextStyle(color: muted, fontSize: 12)),
                  if (notes.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text('O que mudou', style: TextStyle(color: ink, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 5),
                    Text(notes, style: TextStyle(color: ink)),
                  ],
                  const SizedBox(height: 12),
                  Text('O APK será baixado pelo próprio aplicativo. O Android solicitará confirmação para instalar.',
                    style: TextStyle(color: muted, fontSize: 12)),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text('Agora não', style: TextStyle(color: muted)),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: pink),
              onPressed: () {
                Navigator.pop(dialogContext);
                _downloadAutomaticUpdate();
              },
              icon: const Icon(Icons.download),
              label: const Text('Atualizar'),
            ),
          ],
        ),
      );
    } catch (error, stack) {
      debugPrint('Não foi possível verificar atualizações: $error');
      debugPrintStack(stackTrace: stack);
    }
  }

  Future<void> _downloadAutomaticUpdate() async {
    final updater = FlutterOtaUpdate(
      owner: 'claralimasilva',
      repo: 'miau-remedios',
      assetPattern: RegExp(r'^miau-remedios-[0-9]+\.[0-9]+\.[0-9]+\.apk    );

    var downloadingDialogOpen = true;
    StateSetter? updateProgressState;
    double? progress;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          updateProgressState = setDialogState;
          return AlertDialog(
            backgroundColor: blush,
            title: Text('Baixando atualização', style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
            content: Column(mainAxisSize: MainAxisSize.min, children: [
              LinearProgressIndicator(value: progress, color: pink),
              const SizedBox(height: 12),
              Text(progress == null ? 'Conectando ao GitHub...' : '${(progress! * 100).round()}%',
                style: TextStyle(color: muted)),
            ]),
          );
        },
      ),
    );

    try {
      final release = await updater.checkForUpdate();
      if (release == null) {
        if (mounted && downloadingDialogOpen) {
          Navigator.of(context, rootNavigator: true).pop();
          downloadingDialogOpen = false;
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('A atualização não está mais disponível.')),
          );
        }
        return;
      }

      await updater.downloadAndInstall(
        release,
        onProgress: (received, total) {
          if (total > 0) {
            final value = (received / total).clamp(0.0, 1.0).toDouble();
            updateProgressState?.call(() => progress = value);
          }
        },
      );
      // O plugin conclui quando o instalador do Android é aberto.
      if (mounted && downloadingDialogOpen) {
        Navigator.of(context, rootNavigator: true).pop();
        downloadingDialogOpen = false;
      }
    } catch (error, stack) {
      if (mounted && downloadingDialogOpen) {
        Navigator.of(context, rootNavigator: true).pop();
        downloadingDialogOpen = false;
      }
      debugPrint('Falha ao baixar atualização automática: $error');
      debugPrintStack(stackTrace: stack);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Não foi possível baixar a atualização: $error')),
        );
      }
    }
  }

  Future<void> _refreshNotificationAccess() async {
    try {
      final notificationsAllowed = await NotificationAccess.notificationsEnabled();
      final exactAllowed = await NotificationAccess.exactAlarmsEnabled();
      if (!mounted) return;
      setState(() {
        _notificationsEnabled = notificationsAllowed;
        _exactAlarmsEnabled = exactAllowed;
      });
    } catch (error) {
      debugPrint('Não foi possível consultar as permissões de notificação: $error');
    }
  }

  void _showNotificationAccessDialog() {
    if (_notificationPromptShown || !mounted) return;
    _notificationPromptShown = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || (_notificationsEnabled && _exactAlarmsEnabled)) return;
      showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: blush,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
          title: Text('Ative os lembretes', style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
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

  Future<void> _enableNotificationAccess() async {
    final plugin = notifications.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    try {
      var granted = await plugin?.requestNotificationsPermission() ?? false;
      if (!granted) {
        await NotificationAccess.openSettings();
      } else {
        var exact = await plugin?.canScheduleExactNotifications() ?? false;
        if (!exact) {
          await plugin?.requestExactAlarmsPermission();
          exact = await plugin?.canScheduleExactNotifications() ?? false;
        }
      }
    } catch (error) {
      debugPrint('Falha ao solicitar permissões: $error');
      try { await NotificationAccess.openSettings(); } catch (_) {}
    }
    await _refreshNotificationAccess();
  }

  Future<void> _showFirstLaunchNameDialog() async {
    final controller = TextEditingController();
    final formKey = GlobalKey<FormState>();
    await showDialog<void>(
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
            Text('Vamos personalizar seu Miau Remédios!', textAlign: TextAlign.center, style: TextStyle(color: muted)),
            const SizedBox(height: 16),
            TextFormField(
              controller: controller,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Seu nome', hintText: 'Ex.: Clara'),
              validator: (value) => value == null || value.trim().isEmpty ? 'Digite seu nome para continuar.' : null,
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
          body: SafeArea(child: Column(
            children: [
              if (!_notificationsEnabled || !_exactAlarmsEnabled)
                _notificationWarningBanner(),
              Expanded(child: pages[tab]),
            ],
          )),
          floatingActionButton: tab == 1 ? FloatingActionButton(
            backgroundColor: pink,
            foregroundColor: Colors.white,
            onPressed: _addMedication,
            child: const Icon(Icons.add),
          ) : null,
          bottomNavigationBar: NavigationBar(
            selectedIndex: tab,
            backgroundColor: surfaceColor,
            indicatorColor: softPink,
            onDestinationSelected: (value) => setState(() => tab = value),
            destinations: const [
              NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Início'),
              NavigationDestination(icon: Icon(Icons.medication_outlined), selectedIcon: Icon(Icons.medication), label: 'Remédios'),
              NavigationDestination(icon: Icon(Icons.calendar_month_outlined), selectedIcon: Icon(Icons.calendar_month), label: 'Histórico'),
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
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Lembretes desativados', style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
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
                    try { await NotificationAccess.openSettings(); } catch (error) {
                      debugPrint('Não foi possível abrir configurações: $error');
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
    final today = DateFormat("EEEE, d 'de' MMMM", 'pt_BR').format(DateTime.now());
    final sorted = [...store.items]..sort((a,b) => a.time.compareTo(b.time));
    final scheduleEntries = [
      for (final medication in sorted)
        for (final time in medication.times)
          (medication: medication, time: time),
    ]..sort((a, b) => a.time.compareTo(b.time));
    final next = scheduleEntries.where((entry) =>
        store.recordFor(entry.medication, DateTime.now(), entry.time) == null).firstOrNull;
    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 28),
      children: [
        Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Oi, ${store.profileName} 🌸', style: TextStyle(fontSize: 29, fontWeight: FontWeight.w800, color: ink)),
            const SizedBox(height: 5),
            Text('${today[0].toUpperCase()}${today.substring(1)}', style: TextStyle(fontSize: 16, color: muted)),
            const SizedBox(height: 4),
            TextButton.icon(
              onPressed: _openCoinShop,
              icon: Icon(Icons.monetization_on_outlined, color: pink),
              label: Text('${store.coins} moedas · Loja', style: TextStyle(color: pink, fontWeight: FontWeight.w700)),
              style: TextButton.styleFrom(padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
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
          decoration: BoxDecoration(color: surfaceColor, borderRadius: BorderRadius.circular(28)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${store.takenCount} de ${store.totalDoseCount} doses tomadas hoje',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: ink)),
            const SizedBox(height: 14),
            ClipRRect(borderRadius: BorderRadius.circular(20), child: LinearProgressIndicator(
              minHeight: 11,
              value: store.totalDoseCount == 0 ? 0 : (store.takenCount / store.totalDoseCount).clamp(0.0, 1.0),
              backgroundColor: progressTrack, color: pink,
            )),
          ]),
        ),
        const SizedBox(height: 20),
        if (store.lowStockItems.isNotEmpty) ...[
          _stockAlertCard(store.lowStockItems),
          const SizedBox(height: 20),
        ],
        if (next != null) _nextCard(next.medication, next.time) else _emptyNext(),
        const SizedBox(height: 24),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text('Doses de hoje 🐾', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: ink)),
          TextButton(onPressed: () => setState(() => tab = 1), child: Text('Ver todas')),
        ]),
        if (sorted.isEmpty)
          const EmptyState(text: 'Nenhum medicamento cadastrado ainda.')
        else
          ...scheduleEntries.map((entry) => _doseTile(entry.medication, entry.time)),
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
        Text('Atenção ao estoque', style: TextStyle(
          color: ink, fontWeight: FontWeight.w800, fontSize: 17,
        )),
      ]),
      const SizedBox(height: 8),
      ...lowStock.map((m) => Padding(
        padding: const EdgeInsets.only(top: 5),
        child: Row(children: [
          Expanded(child: Text(m.name, style: TextStyle(color: ink))),
          Text(
            m.stockRemaining == 0 ? 'Acabou' : 'Restam ${m.stockLabel}',
            style: TextStyle(color: deepPink, fontWeight: FontWeight.w700),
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
    decoration: BoxDecoration(color: pink, borderRadius: BorderRadius.circular(30)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text('Próximo remédio', style: TextStyle(color: Color(0xFFFFE5EF), fontSize: 16)),
        CatFace(size: 66),
      ]),
      Text(scheduledTime, style: const TextStyle(color: Colors.white, fontSize: 38, fontWeight: FontWeight.w800)),
      const SizedBox(height: 4),
      Text(m.name, style: const TextStyle(color: Colors.white, fontSize: 25, fontWeight: FontWeight.w800)),
      Text(m.amount, style: const TextStyle(color: Colors.white, fontSize: 17)),
      if (m.note.isNotEmpty) Padding(
        padding: const EdgeInsets.only(top: 5),
        child: Text(m.note, style: TextStyle(color: Color(0xFFFFE5EF))),
      ),
      const SizedBox(height: 18),
      Row(children: [
        Expanded(child: FilledButton(
          style: FilledButton.styleFrom(backgroundColor: surfaceColor, foregroundColor: pink, padding: const EdgeInsets.symmetric(vertical: 16)),
          onPressed: () => _handleDoseAction(m, scheduledTime),
          child: Text('Registrar tomada', style: TextStyle(fontWeight: FontWeight.w800)),
        )),
      ]),
    ]),
  );

  Widget _emptyNext() => Container(
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(color: pink, borderRadius: BorderRadius.circular(30)),
    child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Tudo em dia! 🌷', style: const TextStyle(color: Colors.white, fontSize: 25, fontWeight: FontWeight.w800)),
      SizedBox(height: 6),
      Text('Cadastre um medicamento ou aproveite seu descanso.', style: const TextStyle(color: Colors.white)),
    ]),
  );

  Widget _doseTile(Medication m, String scheduledTime) {
    final record = store.recordFor(m, DateTime.now(), scheduledTime);
    final isTaken = record != null;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: BoxDecoration(color: surfaceColor, borderRadius: BorderRadius.circular(24)),
      child: Row(children: [
        Container(width: 48, height: 48, decoration: BoxDecoration(color: blush, shape: BoxShape.circle),
          child: Icon(Icons.medication_outlined, color: pink, size: 27)),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(m.name, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: ink)),
          Text('${m.amount} · $scheduledTime', style: TextStyle(color: muted)),
          if (m.stockRemaining != null) Text(
            'Estoque: ${m.stockLabel}',
            style: TextStyle(
              color: m.needsRestock ? deepPink : muted,
              fontSize: 12, fontWeight: m.needsRestock ? FontWeight.w700 : FontWeight.normal,
            ),
          ),
        ])),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: isTaken ? disabledSurface : pink,
            foregroundColor: isTaken ? muted : Colors.white),
          onPressed: () => _handleDoseAction(m, scheduledTime),
          child: Text(isTaken ? 'Tomado' : 'Tomei'),
        ),
      ]),
    );
  }

  Future<DateTime?> _chooseTakenDateTime({DateTime? initial}) async {
    final now = DateTime.now();
    var selectedDate = DateTime((initial ?? now).year, (initial ?? now).month, (initial ?? now).day);
    var selectedTime = TimeOfDay.fromDateTime(initial ?? now);
    String? validationMessage;

    return showDialog<DateTime>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          backgroundColor: blush,
          title: Text('Quando você tomou?', style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Registre a data e o horário reais da dose.', style: TextStyle(color: muted)),
            const SizedBox(height: 14),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.calendar_today_outlined, color: pink),
              title: Text('Data'),
              subtitle: Text(DateFormat('dd/MM/yyyy').format(selectedDate), style: TextStyle(color: ink, fontWeight: FontWeight.w700)),
              onTap: () async {
                final picked = await showDatePicker(
                  context: dialogContext,
                  initialDate: selectedDate,
                  firstDate: DateTime(now.year - 3),
                  lastDate: DateTime(now.year, now.month, now.day),
                  locale: const Locale('pt', 'BR'),
                );
                if (picked != null) setDialogState(() { selectedDate = picked; validationMessage = null; });
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.access_time, color: pink),
              title: Text('Horário'),
              subtitle: Text(selectedTime.format(dialogContext), style: TextStyle(color: ink, fontWeight: FontWeight.w700)),
              onTap: () async {
                final picked = await showTimePicker(context: dialogContext, initialTime: selectedTime);
                if (picked != null) setDialogState(() { selectedTime = picked; validationMessage = null; });
              },
            ),
            if (validationMessage != null)
              Align(alignment: Alignment.centerLeft, child: Text(validationMessage!, style: TextStyle(color: Colors.red, fontSize: 12))),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancelar')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: pink),
              onPressed: () {
                final result = DateTime(selectedDate.year, selectedDate.month, selectedDate.day, selectedTime.hour, selectedTime.minute);
                if (result.isAfter(DateTime.now())) {
                  setDialogState(() => validationMessage = 'A data e o horário não podem estar no futuro.');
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

  Future<void> _handleDoseAction(Medication medication, String scheduledTime) async {
    final existing = store.recordFor(medication, DateTime.now(), scheduledTime);
    if (existing != null) {
      await store.removeDoseRecord(existing);
      return;
    }
    final takenAt = await _chooseTakenDateTime();
    if (takenAt == null || !mounted) return;
    final recorded = await store.recordDose(medication, takenAt, scheduledTime: scheduledTime);
    if (!recorded && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Esta dose deste horário já foi registrada nesta data.')),
      );
    }
  }

  Future<void> _addHistoricalDose() async {
    if (store.items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cadastre um medicamento antes de registrar uma tomada.')),
      );
      return;
    }
    final medication = await showDialog<Medication>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: blush,
        title: Text('Qual medicamento você tomou?', style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
        content: SizedBox(
          width: 360,
          child: ListView(
            shrinkWrap: true,
            children: store.items.map((item) => ListTile(
              leading: Icon(Icons.medication_outlined, color: pink),
              title: Text(item.name),
              subtitle: Text('${item.amount} · ${item.times.join(' / ')}'),
              onTap: () => Navigator.pop(dialogContext, item),
            )).toList(),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancelar'))],
      ),
    );
    if (medication == null || !mounted) return;
    final scheduledTime = await showDialog<String>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: Text('Qual horário da dose?'),
        children: medication.times.map((time) => SimpleDialogOption(
          onPressed: () => Navigator.pop(dialogContext, time),
          child: Text(time),
        )).toList(),
      ),
    );
    if (scheduledTime == null || !mounted) return;
    final takenAt = await _chooseTakenDateTime(initial: _historyDate);
    if (takenAt == null || !mounted) return;
    final recorded = await store.recordDose(medication, takenAt, scheduledTime: scheduledTime);
    if (!recorded && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Esta dose deste horário já foi registrada nesta data.')),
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
    final updated = DateTime(parsedDate.year, parsedDate.month, parsedDate.day, picked.hour, picked.minute);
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
      initialDate: _historyDate.isAfter(today) ? DateTime(today.year, today.month, today.day) : DateTime(_historyDate.year, _historyDate.month, _historyDate.day),
      firstDate: DateTime(today.year - 3),
      lastDate: DateTime(today.year, today.month, today.day),
      locale: const Locale('pt', 'BR'),
    );
    if (selected != null) setState(() => _historyDate = selected);
  }

  Widget _historyRecordTile(DoseRecord record) {
    final actual = record.takenAt == null
        ? 'Horário não registrado na versão anterior'
        : 'Tomado às ${DateFormat('HH:mm').format(record.takenAt!)}';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(color: surfaceColor, borderRadius: BorderRadius.circular(20)),
      child: Row(children: [
        Container(width: 42, height: 42, decoration: BoxDecoration(color: softPink, shape: BoxShape.circle),
          child: Icon(Icons.medication_outlined, color: deepPink)),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(record.medicationName, style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
          Text(record.amount, style: TextStyle(color: muted, fontSize: 12)),
          Text('$actual · Horário previsto ${record.scheduledTime}', style: TextStyle(color: muted, fontSize: 12)),
        ])),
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
    final dayRecords = store.history.where((record) => record.dateKey == selectedKey).toList()
      ..sort((a, b) => (a.takenAt ?? DateTime(1970)).compareTo(b.takenAt ?? DateTime(1970)));

    final today = DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);
    final periodStart = todayDate.subtract(Duration(days: _reportDays - 1));
    final startKey = doseDateKey(periodStart);
    final endKey = doseDateKey(todayDate);
    final periodRecords = store.history.where((record) =>
        record.dateKey.compareTo(startKey) >= 0 && record.dateKey.compareTo(endKey) <= 0).toList();
    final activeDays = periodRecords.map((record) => record.dateKey).toSet().length;
    final average = periodRecords.length / _reportDays;
    final byMedication = <String, int>{};
    final byDay = <String, int>{};
    for (final record in periodRecords) {
      byMedication.update(record.medicationName, (value) => value + 1, ifAbsent: () => 1);
      byDay.update(record.dateKey, (value) => value + 1, ifAbsent: () => 1);
    }
    final medicationRanking = byMedication.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final activityBuckets = <MapEntry<String, int>>[];
    if (_reportDays == 7) {
      for (var offset = 0; offset < 7; offset++) {
        final date = periodStart.add(Duration(days: offset));
        final key = doseDateKey(date);
        activityBuckets.add(MapEntry(DateFormat('dd/MM').format(date), byDay[key] ?? 0));
      }
    } else {
      final bucketCount = (_reportDays / 7).ceil();
      for (var bucket = 0; bucket < bucketCount; bucket++) {
        final start = periodStart.add(Duration(days: bucket * 7));
        final endCandidate = start.add(const Duration(days: 6));
        final end = endCandidate.isAfter(todayDate) ? todayDate : endCandidate;
        var total = 0;
        for (var day = start; !day.isAfter(end); day = day.add(const Duration(days: 1))) {
          total += byDay[doseDateKey(day)] ?? 0;
        }
        activityBuckets.add(MapEntry(
          "${DateFormat('dd/MM').format(start)}–${DateFormat('dd/MM').format(end)}",
          total,
        ));
      }
    }
    final peak = activityBuckets.isEmpty
        ? 1
        : activityBuckets.map((entry) => entry.value).reduce((a, b) => a > b ? a : b).clamp(1, 1 << 30);

    return ListView(padding: const EdgeInsets.fromLTRB(22, 22, 22, 96), children: [
      Text('Histórico', style: TextStyle(fontSize: 29, fontWeight: FontWeight.w800, color: ink)),
      const SizedBox(height: 5),
      Text('Consulte as doses por dia e acompanhe seus registros.', style: TextStyle(color: muted)),
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: surfaceColor, borderRadius: BorderRadius.circular(20)),
        child: Row(children: [
          IconButton(onPressed: () => setState(() => _historyDate = _historyDate.subtract(const Duration(days: 1))), icon: Icon(Icons.chevron_left, color: pink)),
          Expanded(child: TextButton.icon(
            onPressed: _selectHistoryDate,
            icon: Icon(Icons.calendar_month, color: pink),
            label: Text(DateFormat("EEEE, d 'de' MMMM 'de' yyyy", 'pt_BR').format(_historyDate), textAlign: TextAlign.center,
              style: TextStyle(color: ink, fontWeight: FontWeight.w700)),
          )),
          IconButton(
            onPressed: doseDateKey(_historyDate) == endKey ? null : () => setState(() => _historyDate = _historyDate.add(const Duration(days: 1))),
            icon: Icon(Icons.chevron_right, color: pink),
          ),
        ]),
      ),
      const SizedBox(height: 8),
      Align(alignment: Alignment.centerRight, child: TextButton.icon(
        onPressed: _addHistoricalDose,
        icon: Icon(Icons.add_circle_outline, color: pink),
        label: Text('Registrar uma dose', style: TextStyle(color: pink, fontWeight: FontWeight.w700)),
      )),
      const SizedBox(height: 4),
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: surfaceColor, borderRadius: BorderRadius.circular(22)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${dayRecords.length} dose(s) registrada(s)', style: TextStyle(color: ink, fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(dayRecords.isEmpty ? 'Nenhuma dose registrada nesta data.' : 'Horários reais de tomada salvos neste dia.', style: TextStyle(color: muted, fontSize: 12)),
        ]),
      ),
      const SizedBox(height: 14),
      if (dayRecords.isEmpty)
        const EmptyState(text: 'Nenhum registro neste dia. Quando você registrar uma tomada, ela aparecerá aqui com o horário real.')
      else
        ...dayRecords.map(_historyRecordTile),
      const SizedBox(height: 18),
      Text('Relatórios', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: ink)),
      const SizedBox(height: 5),
      Text('Resumo dos registros de doses neste aparelho.', style: TextStyle(color: muted, fontSize: 12)),
      const SizedBox(height: 10),
      Wrap(spacing: 8, children: [
        ChoiceChip(label: const Text('7 dias'), selected: _reportDays == 7, onSelected: (_) => setState(() => _reportDays = 7)),
        ChoiceChip(label: const Text('30 dias'), selected: _reportDays == 30, onSelected: (_) => setState(() => _reportDays = 30)),
        ChoiceChip(label: const Text('90 dias'), selected: _reportDays == 90, onSelected: (_) => setState(() => _reportDays = 90)),
      ]),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: _reportMetric('${periodRecords.length}', 'Doses registradas')),
        const SizedBox(width: 8),
        Expanded(child: _reportMetric('$activeDays', 'Dias com registros')),
        const SizedBox(width: 8),
        Expanded(child: _reportMetric(average.toStringAsFixed(1).replaceAll('.', ','), 'Média por dia')),
      ]),
      const SizedBox(height: 16),
      Text(_reportDays == 7 ? 'Atividade por dia' : 'Atividade por semana',
        style: TextStyle(color: ink, fontSize: 16, fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      if (periodRecords.isEmpty)
        Text('Ainda não há registros neste período.', style: TextStyle(color: muted))
      else
        ...activityBuckets.map((entry) => Padding(
          padding: const EdgeInsets.only(bottom: 9),
          child: Row(children: [
            SizedBox(width: _reportDays == 7 ? 55 : 100,
              child: Text(entry.key, style: TextStyle(color: muted, fontSize: 11))),
            Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(12), child: LinearProgressIndicator(
              value: entry.value / peak, minHeight: 10, backgroundColor: progressTrack, color: pink,
            ))),
            const SizedBox(width: 9),
            SizedBox(width: 24, child: Text('${entry.value}', textAlign: TextAlign.end,
              style: TextStyle(color: ink, fontWeight: FontWeight.w700))),
          ]),
        )),
      if (medicationRanking.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text('Por medicamento', style: TextStyle(color: ink, fontSize: 16, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        ...medicationRanking.map((entry) => ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(entry.key, style: TextStyle(color: ink)),
          trailing: Text('${entry.value} dose(s)', style: TextStyle(color: deepPink, fontWeight: FontWeight.w800)),
        )),
      ],
      const SizedBox(height: 12),
      Text('Os relatórios contam apenas as tomadas registradas. Eles não presumem que uma dose foi esquecida quando não há registro.',
        style: TextStyle(color: muted, fontSize: 11)),
    ]);
  }

  Widget _reportMetric(String value, String label) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: surfaceColor, borderRadius: BorderRadius.circular(18)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(value, style: TextStyle(color: deepPink, fontWeight: FontWeight.w800, fontSize: 21)),
      Text(label, style: TextStyle(color: muted, fontSize: 10)),
    ]),
  );

  Future<void> _showAbout() async {
    final packageInfo = await PackageInfo.fromPlatform();
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: blush,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          CatFace(size: 88),
          const SizedBox(height: 12),
          Text('Miau Remédios', style: TextStyle(color: ink, fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text('Desenvolvido por: Clara Cavalcante', textAlign: TextAlign.center, style: TextStyle(color: ink)),
          const SizedBox(height: 4),
          Text('Versão ${packageInfo.version}', style: TextStyle(color: muted, fontSize: 12)),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fechar'))],
      ),
    );
  }

  Future<void> _openCoinShop() async {
    const goods = <({String id, String title, String detail, int price, IconData icon})>[
      (id: 'pink_bow', title: 'Laço rosa', detail: 'Um laço delicado para o gatinho', price: 25, icon: Icons.favorite),
      (id: 'flower_crown', title: 'Coroa de flores', detail: 'Uma coroa florida', price: 50, icon: Icons.local_florist),
      (id: 'starry_theme', title: 'Brilho das estrelas', detail: 'Pequenos brilhos ao redor do gatinho', price: 80, icon: Icons.auto_awesome),
    ];
    const skins = <({String id, String title, String detail, int price})>[
      (id: 'siamese', title: 'Siamês', detail: 'Pelagem creme, máscara escura e olhos azuis', price: 60),
      (id: 'persian', title: 'Persa', detail: 'Pelagem longa em tom perolado e focinho delicado', price: 80),
      (id: 'maine_coon', title: 'Maine Coon', detail: 'Pelagem ruiva rajada, olhos verdes e orelhas tufadas', price: 100),
      (id: 'ragdoll', title: 'Ragdoll', detail: 'Pelagem clara com máscara e olhos azuis', price: 120),
      (id: 'bengal', title: 'Bengal', detail: 'Pelagem dourada com pintinhas marcantes', price: 140),
      (id: 'scottish_fold', title: 'Scottish Fold', detail: 'Pelagem cinza-lilás e orelhinhas dobradas', price: 160),
      (id: 'bombay', title: 'Bombay', detail: 'Pelagem preta brilhante e olhos cor de mel', price: 180),
    ];
    await showDialog<void>(
      context: context,
      builder: (ctx) => AnimatedBuilder(
        animation: store,
        builder: (ctx, _) => AlertDialog(
          backgroundColor: blush,
          title: Row(children: [const Icon(Icons.storefront, color: Color(0xFFC0447B)), const SizedBox(width: 8), const Text('Loja do gatinho')]),
          content: SizedBox(
            width: 380,
            height: MediaQuery.of(ctx).size.height * 0.58,
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                Text('Você tem ${store.coins} moedas', style: TextStyle(color: pink, fontWeight: FontWeight.w800)),
                const SizedBox(height: 14),
                Text('Skins de raças', style: TextStyle(color: ink, fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 4),
                Text('Compre uma aparência e equipe para trocar o visual do seu gatinho.', style: TextStyle(color: muted, fontSize: 12)),
                const SizedBox(height: 8),
                ...skins.map((skin) {
                  final owned = store.ownedSkins.contains(skin.id);
                  final equipped = store.equippedSkin == skin.id;
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CatFace(size: 52, skinId: skin.id, accessoryId: 'default'),
                    title: Text(skin.title, style: TextStyle(color: ink, fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      owned ? (equipped ? 'Em uso' : 'Já adquirido') : '${skin.detail} · ${skin.price} moedas',
                      style: TextStyle(color: muted, fontSize: 11),
                    ),
                    trailing: owned
                        ? (equipped
                            ? const Icon(Icons.check_circle, color: Colors.green)
                            : TextButton(onPressed: () => store.equipSkin(skin.id), child: const Text('Usar')))
                        : FilledButton.tonal(
                            onPressed: store.coins >= skin.price ? () async { await store.buySkin(skin.id, skin.price); } : null,
                            child: Text('${skin.price} 🪙'),
                          ),
                  );
                }),
                const Divider(height: 24),
                Text('Acessórios', style: TextStyle(color: ink, fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 4),
                ...goods.map((item) {
                  final owned = store.ownedItems.contains(item.id);
                  final equipped = store.equippedItem == item.id;
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(backgroundColor: softPink, child: Icon(item.icon, color: deepPink)),
                    title: Text(item.title, style: TextStyle(color: ink, fontWeight: FontWeight.w700)),
                    subtitle: Text(owned ? (equipped ? 'Em uso' : 'Já adquirido') : '${item.detail} · ${item.price} moedas', style: TextStyle(color: muted, fontSize: 11)),
                    trailing: owned
                        ? (equipped ? const Icon(Icons.check_circle, color: Colors.green) : TextButton(onPressed: () => store.buyItem(item.id, item.price), child: const Text('Usar')))
                        : FilledButton.tonal(onPressed: store.coins >= item.price ? () async { await store.buyItem(item.id, item.price); } : null, child: Text('${item.price} 🪙')),
                  );
                }),
                const SizedBox(height: 8),
                Text('Ganhe 5 moedas ao marcar uma dose como tomada. Se desfizer a marcação, as moedas são devolvidas.', style: TextStyle(color: muted, fontSize: 12)),
              ],
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fechar'))],
        ),
      ),
    );
  }

  Future<void> _checkForAppUpdates() async {
    // Este repositório será a origem pública das Releases do Miau Remédios.
    const owner = 'claralimasilva';
    const repository = 'miau-remedios';
    final updater = FlutterOtaUpdate(
      owner: owner,
      repo: repository,
      assetPattern: RegExp(r'^miau-remedios-[0-9]+\.[0-9]+\.[0-9]+\.apk$'),
    );

    var checkingDialogOpen = true;
    var downloadingDialogOpen = false;
    StateSetter? updateProgressState;
    double? progress;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => const AlertDialog(
        content: Row(children: [
          CircularProgressIndicator(),
          SizedBox(width: 18),
          Expanded(child: Text('Verificando atualizações no GitHub...')),
        ]),
      ),
    );

    try {
      final release = await updater.checkForUpdate();
      if (!mounted) return;
      if (checkingDialogOpen) {
        Navigator.of(context, rootNavigator: true).pop();
        checkingDialogOpen = false;
      }
      if (release == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Você já está usando a versão mais recente.')),
        );
        return;
      }

      final accepted = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: blush,
          title: Text('Atualização disponível', style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
          content: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Nova versão: ${release.version}', style: TextStyle(color: deepPink, fontWeight: FontWeight.w800)),
              if (release.notes.trim().isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(release.notes, style: TextStyle(color: ink)),
              ],
              const SizedBox(height: 10),
              Text('O Android abrirá a tela de instalação. Você precisará confirmar a atualização.', style: TextStyle(color: muted, fontSize: 12)),
            ],
          )),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Agora não')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Baixar atualização')),
          ],
        ),
      );
      if (accepted != true || !mounted) return;

      downloadingDialogOpen = true;
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            updateProgressState = setDialogState;
            return AlertDialog(
              backgroundColor: blush,
              title: Text('Baixando atualização', style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
              content: Column(mainAxisSize: MainAxisSize.min, children: [
                LinearProgressIndicator(value: progress, color: pink),
                const SizedBox(height: 12),
                Text(progress == null ? 'Conectando ao GitHub...' : '${(progress! * 100).round()}%',
                  style: TextStyle(color: muted)),
              ]),
            );
          },
        ),
      );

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
      if (mounted && checkingDialogOpen) {
        Navigator.of(context, rootNavigator: true).pop();
        checkingDialogOpen = false;
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível atualizar: $error')),
      );
    }
  }

  Future<void> _requestNotificationAccess() async {
    try {
      final androidPlugin = notifications.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final notificationsGranted = await androidPlugin?.requestNotificationsPermission();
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
                name: medication.name,
                amount: medication.amount,
                time: TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1])),
              );
              scheduledCount++;
            } catch (error, stack) {
              debugPrint('Não foi possível reagendar ${medication.name} às $time: $error');
              debugPrintStack(stackTrace: stack);
            }
          }
        }
      }
      if (!mounted) return;
      final allPermissions = notificationsGranted == true && exactGranted == true;
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: blush,
          title: Text(allPermissions ? 'Alarmes autorizados' : 'Falta uma autorização'),
          content: Text(
            allPermissions
                ? 'Permissões liberadas. $scheduledCount de ${store.totalDoseCount} horários foram programados com horário exato, som Miau e vibração. Faça um teste pelo botão de notificação de teste.'
                : 'Para os lembretes funcionarem pontualmente, habilite as duas permissões: notificações e “Alarmes e lembretes”. Se o Android abriu a tela especial, ative o acesso, volte ao Miau Remédios e toque novamente em “Ativar notificações e alarmes” para reprogramar os horários.',
            style: TextStyle(color: ink),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fechar'))],
        ),
      );
      await _refreshNotificationAccess();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível configurar os alarmes: $error')),
      );
    }
  }

  Future<void> _openSettings() async {
    final controller = TextEditingController(text: store.profileName);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (dialogContext, setDialogState) => AlertDialog(
        backgroundColor: blush,
        title: Text('Personalizar aplicativo'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: controller,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nome da pessoa'),
          ),
          const SizedBox(height: 18),
          Align(alignment: Alignment.centerLeft, child: Text('Aparência', style: TextStyle(fontWeight: FontWeight.w700, color: ink))),
          const SizedBox(height: 6),
          DropdownButtonFormField<String>(
            value: store.themePreference,
            decoration: const InputDecoration(labelText: 'Tema do aplicativo'),
            items: const [
              DropdownMenuItem(value: 'system', child: Text('Automático (seguir celular)')),
              DropdownMenuItem(value: 'light', child: Text('Claro')),
              DropdownMenuItem(value: 'dark', child: Text('Escuro')),
            ],
            onChanged: (value) { if (value != null) { store.setThemePreference(value); setDialogState(() {}); } },
          ),
          const SizedBox(height: 8),
          Align(alignment: Alignment.centerLeft, child: OutlinedButton.icon(
            onPressed: () {
              Navigator.pop(dialogContext);
              _checkForAppUpdates();
            },
            icon: const Icon(Icons.system_update_alt),
            label: const Text('Verificar atualizações'),
          )),
          const SizedBox(height: 8),
          Align(alignment: Alignment.centerLeft, child: OutlinedButton.icon(
            onPressed: _requestNotificationAccess,
            icon: const Icon(Icons.notifications_active_outlined),
            label: const Text('Ativar notificações e alarmes'),
          )),
          const SizedBox(height: 6),
          Align(alignment: Alignment.centerLeft, child: OutlinedButton.icon(
            onPressed: () async {
              try {
                await NotificationService.showTestNotification();
                if (dialogContext.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Notificação de teste enviada. Confira a barra de notificações.')),
                  );
                }
              } catch (error) {
                if (dialogContext.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Falha ao enviar notificação: $error')),
                  );
                }
              }
            },
            icon: const Icon(Icons.notification_important_outlined),
            label: const Text('Enviar notificação de teste'),
          )),
          const SizedBox(height: 12),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text('Cancelar')),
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
    final result = await showDialog<Medication>(
      context: context, builder: (_) => const MedicationDialog(),
    );
    if (result != null) {
      try {
        await store.add(result);
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Medicamento salvo, mas o alarme não foi programado: $error')),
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
      Text('Meus remédios', style: TextStyle(fontSize: 29, fontWeight: FontWeight.w800, color: ink)),
      Text('Organize seus medicamentos e horários.', style: TextStyle(color: muted)),
      const SizedBox(height: 20),
      if (store.items.isEmpty) const EmptyState(text: 'Você ainda não cadastrou medicamentos.'),
      ...store.items.map((m) => Card(
        color: surfaceColor, elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          leading: CircleAvatar(backgroundColor: blush, child: Icon(Icons.medication, color: pink)),
          title: Text(m.name, style: TextStyle(fontWeight: FontWeight.w800, color: ink)),
          subtitle: Text(
            '${m.amount} · ${m.times.join(' / ')}'
            '${m.note.isEmpty ? '' : '\n${m.note}'}'
            '${m.stockRemaining == null ? '\nEstoque não cadastrado' : '\nEstoque: ${m.stockLabel}'}'
            '${m.needsRestock ? ' · Comprar mais' : ''}',
            style: TextStyle(color: m.needsRestock ? deepPink : muted),
          ),
          isThreeLine: true,
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
              tooltip: 'Editar medicamento',
              icon: Icon(Icons.edit_outlined, color: pink),
              onPressed: () async {
                final updated = await showDialog<Medication>(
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
              final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
                title: Text('Excluir medicamento?'),
                content: Text('Deseja excluir ${m.name} e seu lembrete?'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Cancelar')),
                  FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Excluir')),
                ],
              ));
                if (ok == true) await store.delete(m);
              },
            ),
          ]),
        ),
      )),
      const SizedBox(height: 14),
      OutlinedButton.icon(onPressed: onAdd, icon: const Icon(Icons.add), label: Text('Adicionar medicamento')),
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
  String? validationError;

  @override
  void initState() {
    super.initState();
    final medication = widget.medication;
    name = TextEditingController(text: medication?.name ?? '');
    amount = TextEditingController(text: medication?.amount ?? '1 comprimido');
    note = TextEditingController(text: medication?.note ?? '');
    stockRemaining = TextEditingController(
      text: medication?.stockRemaining == null
          ? '' : formatQuantity(medication!.stockRemaining!),
    );
    stockUnit = TextEditingController(text: medication?.stockUnit ?? 'comprimidos');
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
    }).toList()..sort((a, b) => formatTimeOfDay(a).compareTo(formatTimeOfDay(b)));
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
    content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
      TextField(controller: name, textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(labelText: 'Nome do medicamento')),
      const SizedBox(height: 8),
      TextField(controller: amount,
        decoration: const InputDecoration(labelText: 'Dose (ex.: 1 comprimido ou 5 mL)')),
      const SizedBox(height: 8),
      TextField(controller: note, decoration: const InputDecoration(labelText: 'Observação (opcional)')),
      const SizedBox(height: 16),
      Align(alignment: Alignment.centerLeft, child: Text('Controle de estoque',
        style: TextStyle(color: deepPink, fontWeight: FontWeight.w800))),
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
        Expanded(child: TextField(
          controller: stockAlertAt,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Avisar quando restarem'),
        )),
        const SizedBox(width: 12),
        Expanded(child: TextField(
          controller: unitsPerDose,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Unidades por dose'),
        )),
      ]),
      const SizedBox(height: 4),
      Align(alignment: Alignment.centerLeft, child: Text(
        'Ao marcar uma dose como tomada, o estoque será reduzido automaticamente.',
        style: TextStyle(color: muted, fontSize: 12),
      )),
      const SizedBox(height: 12),
      Align(alignment: Alignment.centerLeft, child: Text('Horários diários',
        style: TextStyle(color: deepPink, fontWeight: FontWeight.w800))),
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
                existing != scheduled && formatTimeOfDay(existing) == formatted);
            if (duplicate) {
              setState(() => validationError = 'Esse horário já foi adicionado.');
              return;
            }
            setState(() {
              final index = times.indexOf(scheduled);
              if (index >= 0) times[index] = selected;
              times.sort((a, b) => formatTimeOfDay(a).compareTo(formatTimeOfDay(b)));
              validationError = null;
            });
          },
          onDeleted: times.length > 1 ? () => setState(() => times.remove(scheduled)) : null,
        )),
        ActionChip(
          avatar: Icon(Icons.add, color: pink),
          label: const Text('Adicionar horário'),
          onPressed: () async {
            final selected = await showTimePicker(
              context: context,
              initialTime: times.isEmpty ? const TimeOfDay(hour: 7, minute: 0) : times.last,
            );
            if (selected == null) return;
            final formatted = formatTimeOfDay(selected);
            if (times.any((existing) => formatTimeOfDay(existing) == formatted)) {
              setState(() => validationError = 'Esse horário já foi adicionado.');
              return;
            }
            setState(() {
              times.add(selected);
              times.sort((a, b) => formatTimeOfDay(a).compareTo(formatTimeOfDay(b)));
              validationError = null;
            });
          },
        ),
      ]),
      const SizedBox(height: 4),
      Text('Toque em um horário para alterá-lo ou use “Adicionar horário” para incluir outros.',
        style: TextStyle(color: muted, fontSize: 12)),
      if (validationError != null)
        Align(alignment: Alignment.centerLeft, child: Text(
          validationError!, style: TextStyle(color: Colors.red, fontSize: 12),
        )),
    ])),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text('Cancelar')),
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
            setState(() => validationError = 'Informe o nome e a dose do medicamento.');
            return;
          }
          if ((stockText.isNotEmpty && (stock == null || !stock.isFinite || stock < 0)) ||
              alert == null || !alert.isFinite || alert < 0 ||
              doseUnits == null || !doseUnits.isFinite || doseUnits <= 0 ||
              stockUnit.text.trim().isEmpty) {
            setState(() => validationError = 'Confira os valores do estoque e informe uma unidade válida.');
            return;
          }
          final previous = widget.medication;
          final id = previous?.id ??
              DateTime.now().microsecondsSinceEpoch.remainder(2147483647);
          Navigator.pop(context, Medication(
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
          ));
        },
        child: Text('Salvar'),
      ),
    ],
  );
}

class CatFace extends StatelessWidget {
  CatFace({super.key, this.size = 64, this.skinId, this.accessoryId});
  final double size;
  final String? skinId;
  final String? accessoryId;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: size, height: size,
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
      canvas.drawOval(Rect.fromCenter(center: Offset(19 * s, 51 * s), width: 12 * s, height: 21 * s), fill);
      canvas.drawOval(Rect.fromCenter(center: Offset(81 * s, 51 * s), width: 12 * s, height: 21 * s), fill);
      fill.color = headColor;
      canvas.drawCircle(Offset(19 * s, 51 * s), 3.5 * s, fill);
      canvas.drawCircle(Offset(81 * s, 51 * s), 3.5 * s, fill);
    } else if (skinId == 'maine_coon') {
      stroke.color = markingColor.withValues(alpha: 0.75);
      stroke.strokeWidth = 2.1 * s;
      final stripes = Path()
        ..moveTo(39 * s, 31 * s)..quadraticBezierTo(36 * s, 37 * s, 38 * s, 42 * s)
        ..moveTo(50 * s, 29 * s)..quadraticBezierTo(48 * s, 35 * s, 50 * s, 40 * s)
        ..moveTo(61 * s, 31 * s)..quadraticBezierTo(64 * s, 37 * s, 62 * s, 42 * s);
      canvas.drawPath(stripes, stroke);
    } else if (skinId == 'persian') {
      // Pelagem mais cheia sugerida por três curvas curtas nas bochechas.
      stroke.color = markingColor.withValues(alpha: 0.7);
      stroke.strokeWidth = 1.8 * s;
      final fluff = Path()
        ..moveTo(13 * s, 72 * s)..quadraticBezierTo(18 * s, 78 * s, 22 * s, 76 * s)
        ..moveTo(87 * s, 72 * s)..quadraticBezierTo(82 * s, 78 * s, 78 * s, 76 * s);
      canvas.drawPath(fluff, stroke);
    } else if (skinId == 'bengal') {
      fill.color = markingColor.withValues(alpha: 0.72);
      for (final spot in <Offset>[
        Offset(35 * s, 39 * s), Offset(50 * s, 35 * s), Offset(65 * s, 39 * s),
        Offset(23 * s, 57 * s), Offset(77 * s, 57 * s),
      ]) {
        canvas.drawOval(Rect.fromCenter(center: spot, width: 4.4 * s, height: 3.2 * s), fill);
      }
    } else if (skinId == 'scottish_fold') {
      // Pequenos vincos sugerem a orelha dobrada, sem alterar a silhueta-base.
      stroke.color = markingColor;
      stroke.strokeWidth = 2 * s;
      final folds = Path()
        ..moveTo(18 * s, 17 * s)..quadraticBezierTo(23 * s, 14 * s, 28 * s, 19 * s)
        ..moveTo(82 * s, 17 * s)..quadraticBezierTo(77 * s, 14 * s, 72 * s, 19 * s);
      canvas.drawPath(folds, stroke);
    }

    // Olhos, brilho, nariz, sorriso, bochechas e bigodes iguais ao mascote original.
    fill.color = eyeColor;
    canvas.drawOval(Rect.fromCenter(center: Offset(35 * s, 55 * s), width: 7 * s, height: 9 * s), fill);
    canvas.drawOval(Rect.fromCenter(center: Offset(65 * s, 55 * s), width: 7 * s, height: 9 * s), fill);
    fill.color = Colors.white;
    canvas.drawCircle(Offset(36.3 * s, 53.2 * s), 1.3 * s, fill);
    canvas.drawCircle(Offset(66.3 * s, 53.2 * s), 1.3 * s, fill);

    fill.color = cheekColor;
    canvas.drawOval(Rect.fromCenter(center: Offset(25 * s, 69 * s), width: 15 * s, height: 8 * s), fill);
    canvas.drawOval(Rect.fromCenter(center: Offset(75 * s, 69 * s), width: 15 * s, height: 8 * s), fill);

    stroke.color = whiskerColor;
    stroke.strokeWidth = 1.5 * s;
    final whiskers = Path()
      ..moveTo(15 * s, 61 * s)..lineTo(5 * s, 58 * s)
      ..moveTo(15 * s, 67 * s)..lineTo(4 * s, 68 * s)
      ..moveTo(85 * s, 61 * s)..lineTo(95 * s, 58 * s)
      ..moveTo(85 * s, 67 * s)..lineTo(96 * s, 68 * s);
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
        ..moveTo(29 * s, 23 * s)..quadraticBezierTo(19 * s, 13 * s, 18 * s, 25 * s)..quadraticBezierTo(22 * s, 33 * s, 30 * s, 27 * s)
        ..moveTo(31 * s, 23 * s)..quadraticBezierTo(40 * s, 13 * s, 42 * s, 25 * s)..quadraticBezierTo(38 * s, 33 * s, 30 * s, 27 * s);
      canvas.drawPath(bow, fill);
      canvas.drawCircle(Offset(30 * s, 25 * s), 3 * s, Paint()..color = const Color(0xFFB94779));
    } else if (accessoryId == 'flower_crown') {
      stroke.color = const Color(0xFF78A66B);
      stroke.strokeWidth = 2 * s;
      final stem = Path()..moveTo(25 * s, 34 * s)..quadraticBezierTo(50 * s, 12 * s, 75 * s, 34 * s);
      canvas.drawPath(stem, stroke);
      for (final center in <Offset>[Offset(31 * s, 27 * s), Offset(42 * s, 20 * s), Offset(55 * s, 20 * s), Offset(68 * s, 27 * s)]) {
        fill.color = const Color(0xFFFFD5E3);
        for (var i = 0; i < 5; i++) {
          final angle = i * 6.283185307179586 / 5;
          canvas.drawCircle(Offset(center.dx + 3 * s * math.cos(angle), center.dy + 3 * s * math.sin(angle)), 2.2 * s, fill);
        }
        fill.color = const Color(0xFFE8B64F);
        canvas.drawCircle(center, 1.6 * s, fill);
      }
    } else if (accessoryId == 'starry_theme') {
      stroke.color = const Color(0xFFE6B95C);
      stroke.strokeWidth = 1.8 * s;
      for (final point in <Offset>[Offset(10 * s, 42 * s), Offset(90 * s, 42 * s), Offset(50 * s, 8 * s)]) {
        canvas.drawLine(Offset(point.dx - 3 * s, point.dy), Offset(point.dx + 3 * s, point.dy), stroke);
        canvas.drawLine(Offset(point.dx, point.dy - 3 * s), Offset(point.dx, point.dy + 3 * s), stroke);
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
    decoration: BoxDecoration(color: surfaceColor, borderRadius: BorderRadius.circular(22)),
    child: Column(children: [
      CatFace(size: 70),
      const SizedBox(height: 10),
      Text(text, textAlign: TextAlign.center, style: TextStyle(color: muted)),
    ]),
  );
}

String formatQuantity(double value) =>
    value == value.roundToDouble()
        ? value.toInt().toString()
        : value.toString().replaceAll('.', ',');

extension FirstOrNull<E> on Iterable<E> {
  E? get firstOrNull => isEmpty ? null : first;
}
),
    );

    var downloadingDialogOpen = true;
    StateSetter? updateProgressState;
    double? progress;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          updateProgressState = setDialogState;
          return AlertDialog(
            backgroundColor: blush,
            title: Text('Baixando atualização', style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
            content: Column(mainAxisSize: MainAxisSize.min, children: [
              LinearProgressIndicator(value: progress, color: pink),
              const SizedBox(height: 12),
              Text(progress == null ? 'Conectando ao GitHub...' : '${(progress! * 100).round()}%',
                style: TextStyle(color: muted)),
            ]),
          );
        },
      ),
    );

    try {
      final release = await updater.checkForUpdate();
      if (release == null) {
        if (mounted && downloadingDialogOpen) {
          Navigator.of(context, rootNavigator: true).pop();
          downloadingDialogOpen = false;
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('A atualização não está mais disponível.')),
          );
        }
        return;
      }

      await updater.downloadAndInstall(
        release,
        onProgress: (received, total) {
          if (total > 0) {
            final value = (received / total).clamp(0.0, 1.0).toDouble();
            updateProgressState?.call(() => progress = value);
          }
        },
      );
      // O plugin conclui quando o instalador do Android é aberto.
      if (mounted && downloadingDialogOpen) {
        Navigator.of(context, rootNavigator: true).pop();
        downloadingDialogOpen = false;
      }
    } catch (error, stack) {
      if (mounted && downloadingDialogOpen) {
        Navigator.of(context, rootNavigator: true).pop();
        downloadingDialogOpen = false;
      }
      debugPrint('Falha ao baixar atualização automática: $error');
      debugPrintStack(stackTrace: stack);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Não foi possível baixar a atualização: $error')),
        );
      }
    }
  }

  Future<void> _refreshNotificationAccess() async {
    try {
      final notificationsAllowed = await NotificationAccess.notificationsEnabled();
      final exactAllowed = await NotificationAccess.exactAlarmsEnabled();
      if (!mounted) return;
      setState(() {
        _notificationsEnabled = notificationsAllowed;
        _exactAlarmsEnabled = exactAllowed;
      });
    } catch (error) {
      debugPrint('Não foi possível consultar as permissões de notificação: $error');
    }
  }

  void _showNotificationAccessDialog() {
    if (_notificationPromptShown || !mounted) return;
    _notificationPromptShown = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || (_notificationsEnabled && _exactAlarmsEnabled)) return;
      showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: blush,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
          title: Text('Ative os lembretes', style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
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

  Future<void> _enableNotificationAccess() async {
    final plugin = notifications.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    try {
      var granted = await plugin?.requestNotificationsPermission() ?? false;
      if (!granted) {
        await NotificationAccess.openSettings();
      } else {
        var exact = await plugin?.canScheduleExactNotifications() ?? false;
        if (!exact) {
          await plugin?.requestExactAlarmsPermission();
          exact = await plugin?.canScheduleExactNotifications() ?? false;
        }
      }
    } catch (error) {
      debugPrint('Falha ao solicitar permissões: $error');
      try { await NotificationAccess.openSettings(); } catch (_) {}
    }
    await _refreshNotificationAccess();
  }

  Future<void> _showFirstLaunchNameDialog() async {
    final controller = TextEditingController();
    final formKey = GlobalKey<FormState>();
    await showDialog<void>(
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
            Text('Vamos personalizar seu Miau Remédios!', textAlign: TextAlign.center, style: TextStyle(color: muted)),
            const SizedBox(height: 16),
            TextFormField(
              controller: controller,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Seu nome', hintText: 'Ex.: Clara'),
              validator: (value) => value == null || value.trim().isEmpty ? 'Digite seu nome para continuar.' : null,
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
          body: SafeArea(child: Column(
            children: [
              if (!_notificationsEnabled || !_exactAlarmsEnabled)
                _notificationWarningBanner(),
              Expanded(child: pages[tab]),
            ],
          )),
          floatingActionButton: tab == 1 ? FloatingActionButton(
            backgroundColor: pink,
            foregroundColor: Colors.white,
            onPressed: _addMedication,
            child: const Icon(Icons.add),
          ) : null,
          bottomNavigationBar: NavigationBar(
            selectedIndex: tab,
            backgroundColor: surfaceColor,
            indicatorColor: softPink,
            onDestinationSelected: (value) => setState(() => tab = value),
            destinations: const [
              NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Início'),
              NavigationDestination(icon: Icon(Icons.medication_outlined), selectedIcon: Icon(Icons.medication), label: 'Remédios'),
              NavigationDestination(icon: Icon(Icons.calendar_month_outlined), selectedIcon: Icon(Icons.calendar_month), label: 'Histórico'),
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
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Lembretes desativados', style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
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
                    try { await NotificationAccess.openSettings(); } catch (error) {
                      debugPrint('Não foi possível abrir configurações: $error');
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
    final today = DateFormat("EEEE, d 'de' MMMM", 'pt_BR').format(DateTime.now());
    final sorted = [...store.items]..sort((a,b) => a.time.compareTo(b.time));
    final scheduleEntries = [
      for (final medication in sorted)
        for (final time in medication.times)
          (medication: medication, time: time),
    ]..sort((a, b) => a.time.compareTo(b.time));
    final next = scheduleEntries.where((entry) =>
        store.recordFor(entry.medication, DateTime.now(), entry.time) == null).firstOrNull;
    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 28),
      children: [
        Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Oi, ${store.profileName} 🌸', style: TextStyle(fontSize: 29, fontWeight: FontWeight.w800, color: ink)),
            const SizedBox(height: 5),
            Text('${today[0].toUpperCase()}${today.substring(1)}', style: TextStyle(fontSize: 16, color: muted)),
            const SizedBox(height: 4),
            TextButton.icon(
              onPressed: _openCoinShop,
              icon: Icon(Icons.monetization_on_outlined, color: pink),
              label: Text('${store.coins} moedas · Loja', style: TextStyle(color: pink, fontWeight: FontWeight.w700)),
              style: TextButton.styleFrom(padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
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
          decoration: BoxDecoration(color: surfaceColor, borderRadius: BorderRadius.circular(28)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${store.takenCount} de ${store.totalDoseCount} doses tomadas hoje',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: ink)),
            const SizedBox(height: 14),
            ClipRRect(borderRadius: BorderRadius.circular(20), child: LinearProgressIndicator(
              minHeight: 11,
              value: store.totalDoseCount == 0 ? 0 : (store.takenCount / store.totalDoseCount).clamp(0.0, 1.0),
              backgroundColor: progressTrack, color: pink,
            )),
          ]),
        ),
        const SizedBox(height: 20),
        if (store.lowStockItems.isNotEmpty) ...[
          _stockAlertCard(store.lowStockItems),
          const SizedBox(height: 20),
        ],
        if (next != null) _nextCard(next.medication, next.time) else _emptyNext(),
        const SizedBox(height: 24),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text('Doses de hoje 🐾', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: ink)),
          TextButton(onPressed: () => setState(() => tab = 1), child: Text('Ver todas')),
        ]),
        if (sorted.isEmpty)
          const EmptyState(text: 'Nenhum medicamento cadastrado ainda.')
        else
          ...scheduleEntries.map((entry) => _doseTile(entry.medication, entry.time)),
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
        Text('Atenção ao estoque', style: TextStyle(
          color: ink, fontWeight: FontWeight.w800, fontSize: 17,
        )),
      ]),
      const SizedBox(height: 8),
      ...lowStock.map((m) => Padding(
        padding: const EdgeInsets.only(top: 5),
        child: Row(children: [
          Expanded(child: Text(m.name, style: TextStyle(color: ink))),
          Text(
            m.stockRemaining == 0 ? 'Acabou' : 'Restam ${m.stockLabel}',
            style: TextStyle(color: deepPink, fontWeight: FontWeight.w700),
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
    decoration: BoxDecoration(color: pink, borderRadius: BorderRadius.circular(30)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text('Próximo remédio', style: TextStyle(color: Color(0xFFFFE5EF), fontSize: 16)),
        CatFace(size: 66),
      ]),
      Text(scheduledTime, style: const TextStyle(color: Colors.white, fontSize: 38, fontWeight: FontWeight.w800)),
      const SizedBox(height: 4),
      Text(m.name, style: const TextStyle(color: Colors.white, fontSize: 25, fontWeight: FontWeight.w800)),
      Text(m.amount, style: const TextStyle(color: Colors.white, fontSize: 17)),
      if (m.note.isNotEmpty) Padding(
        padding: const EdgeInsets.only(top: 5),
        child: Text(m.note, style: TextStyle(color: Color(0xFFFFE5EF))),
      ),
      const SizedBox(height: 18),
      Row(children: [
        Expanded(child: FilledButton(
          style: FilledButton.styleFrom(backgroundColor: surfaceColor, foregroundColor: pink, padding: const EdgeInsets.symmetric(vertical: 16)),
          onPressed: () => _handleDoseAction(m, scheduledTime),
          child: Text('Registrar tomada', style: TextStyle(fontWeight: FontWeight.w800)),
        )),
      ]),
    ]),
  );

  Widget _emptyNext() => Container(
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(color: pink, borderRadius: BorderRadius.circular(30)),
    child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Tudo em dia! 🌷', style: const TextStyle(color: Colors.white, fontSize: 25, fontWeight: FontWeight.w800)),
      SizedBox(height: 6),
      Text('Cadastre um medicamento ou aproveite seu descanso.', style: const TextStyle(color: Colors.white)),
    ]),
  );

  Widget _doseTile(Medication m, String scheduledTime) {
    final record = store.recordFor(m, DateTime.now(), scheduledTime);
    final isTaken = record != null;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: BoxDecoration(color: surfaceColor, borderRadius: BorderRadius.circular(24)),
      child: Row(children: [
        Container(width: 48, height: 48, decoration: BoxDecoration(color: blush, shape: BoxShape.circle),
          child: Icon(Icons.medication_outlined, color: pink, size: 27)),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(m.name, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: ink)),
          Text('${m.amount} · $scheduledTime', style: TextStyle(color: muted)),
          if (m.stockRemaining != null) Text(
            'Estoque: ${m.stockLabel}',
            style: TextStyle(
              color: m.needsRestock ? deepPink : muted,
              fontSize: 12, fontWeight: m.needsRestock ? FontWeight.w700 : FontWeight.normal,
            ),
          ),
        ])),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: isTaken ? disabledSurface : pink,
            foregroundColor: isTaken ? muted : Colors.white),
          onPressed: () => _handleDoseAction(m, scheduledTime),
          child: Text(isTaken ? 'Tomado' : 'Tomei'),
        ),
      ]),
    );
  }

  Future<DateTime?> _chooseTakenDateTime({DateTime? initial}) async {
    final now = DateTime.now();
    var selectedDate = DateTime((initial ?? now).year, (initial ?? now).month, (initial ?? now).day);
    var selectedTime = TimeOfDay.fromDateTime(initial ?? now);
    String? validationMessage;

    return showDialog<DateTime>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          backgroundColor: blush,
          title: Text('Quando você tomou?', style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Registre a data e o horário reais da dose.', style: TextStyle(color: muted)),
            const SizedBox(height: 14),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.calendar_today_outlined, color: pink),
              title: Text('Data'),
              subtitle: Text(DateFormat('dd/MM/yyyy').format(selectedDate), style: TextStyle(color: ink, fontWeight: FontWeight.w700)),
              onTap: () async {
                final picked = await showDatePicker(
                  context: dialogContext,
                  initialDate: selectedDate,
                  firstDate: DateTime(now.year - 3),
                  lastDate: DateTime(now.year, now.month, now.day),
                  locale: const Locale('pt', 'BR'),
                );
                if (picked != null) setDialogState(() { selectedDate = picked; validationMessage = null; });
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.access_time, color: pink),
              title: Text('Horário'),
              subtitle: Text(selectedTime.format(dialogContext), style: TextStyle(color: ink, fontWeight: FontWeight.w700)),
              onTap: () async {
                final picked = await showTimePicker(context: dialogContext, initialTime: selectedTime);
                if (picked != null) setDialogState(() { selectedTime = picked; validationMessage = null; });
              },
            ),
            if (validationMessage != null)
              Align(alignment: Alignment.centerLeft, child: Text(validationMessage!, style: TextStyle(color: Colors.red, fontSize: 12))),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancelar')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: pink),
              onPressed: () {
                final result = DateTime(selectedDate.year, selectedDate.month, selectedDate.day, selectedTime.hour, selectedTime.minute);
                if (result.isAfter(DateTime.now())) {
                  setDialogState(() => validationMessage = 'A data e o horário não podem estar no futuro.');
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

  Future<void> _handleDoseAction(Medication medication, String scheduledTime) async {
    final existing = store.recordFor(medication, DateTime.now(), scheduledTime);
    if (existing != null) {
      await store.removeDoseRecord(existing);
      return;
    }
    final takenAt = await _chooseTakenDateTime();
    if (takenAt == null || !mounted) return;
    final recorded = await store.recordDose(medication, takenAt, scheduledTime: scheduledTime);
    if (!recorded && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Esta dose deste horário já foi registrada nesta data.')),
      );
    }
  }

  Future<void> _addHistoricalDose() async {
    if (store.items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cadastre um medicamento antes de registrar uma tomada.')),
      );
      return;
    }
    final medication = await showDialog<Medication>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: blush,
        title: Text('Qual medicamento você tomou?', style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
        content: SizedBox(
          width: 360,
          child: ListView(
            shrinkWrap: true,
            children: store.items.map((item) => ListTile(
              leading: Icon(Icons.medication_outlined, color: pink),
              title: Text(item.name),
              subtitle: Text('${item.amount} · ${item.times.join(' / ')}'),
              onTap: () => Navigator.pop(dialogContext, item),
            )).toList(),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancelar'))],
      ),
    );
    if (medication == null || !mounted) return;
    final scheduledTime = await showDialog<String>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: Text('Qual horário da dose?'),
        children: medication.times.map((time) => SimpleDialogOption(
          onPressed: () => Navigator.pop(dialogContext, time),
          child: Text(time),
        )).toList(),
      ),
    );
    if (scheduledTime == null || !mounted) return;
    final takenAt = await _chooseTakenDateTime(initial: _historyDate);
    if (takenAt == null || !mounted) return;
    final recorded = await store.recordDose(medication, takenAt, scheduledTime: scheduledTime);
    if (!recorded && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Esta dose deste horário já foi registrada nesta data.')),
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
    final updated = DateTime(parsedDate.year, parsedDate.month, parsedDate.day, picked.hour, picked.minute);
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
      initialDate: _historyDate.isAfter(today) ? DateTime(today.year, today.month, today.day) : DateTime(_historyDate.year, _historyDate.month, _historyDate.day),
      firstDate: DateTime(today.year - 3),
      lastDate: DateTime(today.year, today.month, today.day),
      locale: const Locale('pt', 'BR'),
    );
    if (selected != null) setState(() => _historyDate = selected);
  }

  Widget _historyRecordTile(DoseRecord record) {
    final actual = record.takenAt == null
        ? 'Horário não registrado na versão anterior'
        : 'Tomado às ${DateFormat('HH:mm').format(record.takenAt!)}';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(color: surfaceColor, borderRadius: BorderRadius.circular(20)),
      child: Row(children: [
        Container(width: 42, height: 42, decoration: BoxDecoration(color: softPink, shape: BoxShape.circle),
          child: Icon(Icons.medication_outlined, color: deepPink)),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(record.medicationName, style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
          Text(record.amount, style: TextStyle(color: muted, fontSize: 12)),
          Text('$actual · Horário previsto ${record.scheduledTime}', style: TextStyle(color: muted, fontSize: 12)),
        ])),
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
    final dayRecords = store.history.where((record) => record.dateKey == selectedKey).toList()
      ..sort((a, b) => (a.takenAt ?? DateTime(1970)).compareTo(b.takenAt ?? DateTime(1970)));

    final today = DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);
    final periodStart = todayDate.subtract(Duration(days: _reportDays - 1));
    final startKey = doseDateKey(periodStart);
    final endKey = doseDateKey(todayDate);
    final periodRecords = store.history.where((record) =>
        record.dateKey.compareTo(startKey) >= 0 && record.dateKey.compareTo(endKey) <= 0).toList();
    final activeDays = periodRecords.map((record) => record.dateKey).toSet().length;
    final average = periodRecords.length / _reportDays;
    final byMedication = <String, int>{};
    final byDay = <String, int>{};
    for (final record in periodRecords) {
      byMedication.update(record.medicationName, (value) => value + 1, ifAbsent: () => 1);
      byDay.update(record.dateKey, (value) => value + 1, ifAbsent: () => 1);
    }
    final medicationRanking = byMedication.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final activityBuckets = <MapEntry<String, int>>[];
    if (_reportDays == 7) {
      for (var offset = 0; offset < 7; offset++) {
        final date = periodStart.add(Duration(days: offset));
        final key = doseDateKey(date);
        activityBuckets.add(MapEntry(DateFormat('dd/MM').format(date), byDay[key] ?? 0));
      }
    } else {
      final bucketCount = (_reportDays / 7).ceil();
      for (var bucket = 0; bucket < bucketCount; bucket++) {
        final start = periodStart.add(Duration(days: bucket * 7));
        final endCandidate = start.add(const Duration(days: 6));
        final end = endCandidate.isAfter(todayDate) ? todayDate : endCandidate;
        var total = 0;
        for (var day = start; !day.isAfter(end); day = day.add(const Duration(days: 1))) {
          total += byDay[doseDateKey(day)] ?? 0;
        }
        activityBuckets.add(MapEntry(
          "${DateFormat('dd/MM').format(start)}–${DateFormat('dd/MM').format(end)}",
          total,
        ));
      }
    }
    final peak = activityBuckets.isEmpty
        ? 1
        : activityBuckets.map((entry) => entry.value).reduce((a, b) => a > b ? a : b).clamp(1, 1 << 30);

    return ListView(padding: const EdgeInsets.fromLTRB(22, 22, 22, 96), children: [
      Text('Histórico', style: TextStyle(fontSize: 29, fontWeight: FontWeight.w800, color: ink)),
      const SizedBox(height: 5),
      Text('Consulte as doses por dia e acompanhe seus registros.', style: TextStyle(color: muted)),
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: surfaceColor, borderRadius: BorderRadius.circular(20)),
        child: Row(children: [
          IconButton(onPressed: () => setState(() => _historyDate = _historyDate.subtract(const Duration(days: 1))), icon: Icon(Icons.chevron_left, color: pink)),
          Expanded(child: TextButton.icon(
            onPressed: _selectHistoryDate,
            icon: Icon(Icons.calendar_month, color: pink),
            label: Text(DateFormat("EEEE, d 'de' MMMM 'de' yyyy", 'pt_BR').format(_historyDate), textAlign: TextAlign.center,
              style: TextStyle(color: ink, fontWeight: FontWeight.w700)),
          )),
          IconButton(
            onPressed: doseDateKey(_historyDate) == endKey ? null : () => setState(() => _historyDate = _historyDate.add(const Duration(days: 1))),
            icon: Icon(Icons.chevron_right, color: pink),
          ),
        ]),
      ),
      const SizedBox(height: 8),
      Align(alignment: Alignment.centerRight, child: TextButton.icon(
        onPressed: _addHistoricalDose,
        icon: Icon(Icons.add_circle_outline, color: pink),
        label: Text('Registrar uma dose', style: TextStyle(color: pink, fontWeight: FontWeight.w700)),
      )),
      const SizedBox(height: 4),
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: surfaceColor, borderRadius: BorderRadius.circular(22)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${dayRecords.length} dose(s) registrada(s)', style: TextStyle(color: ink, fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(dayRecords.isEmpty ? 'Nenhuma dose registrada nesta data.' : 'Horários reais de tomada salvos neste dia.', style: TextStyle(color: muted, fontSize: 12)),
        ]),
      ),
      const SizedBox(height: 14),
      if (dayRecords.isEmpty)
        const EmptyState(text: 'Nenhum registro neste dia. Quando você registrar uma tomada, ela aparecerá aqui com o horário real.')
      else
        ...dayRecords.map(_historyRecordTile),
      const SizedBox(height: 18),
      Text('Relatórios', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: ink)),
      const SizedBox(height: 5),
      Text('Resumo dos registros de doses neste aparelho.', style: TextStyle(color: muted, fontSize: 12)),
      const SizedBox(height: 10),
      Wrap(spacing: 8, children: [
        ChoiceChip(label: const Text('7 dias'), selected: _reportDays == 7, onSelected: (_) => setState(() => _reportDays = 7)),
        ChoiceChip(label: const Text('30 dias'), selected: _reportDays == 30, onSelected: (_) => setState(() => _reportDays = 30)),
        ChoiceChip(label: const Text('90 dias'), selected: _reportDays == 90, onSelected: (_) => setState(() => _reportDays = 90)),
      ]),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: _reportMetric('${periodRecords.length}', 'Doses registradas')),
        const SizedBox(width: 8),
        Expanded(child: _reportMetric('$activeDays', 'Dias com registros')),
        const SizedBox(width: 8),
        Expanded(child: _reportMetric(average.toStringAsFixed(1).replaceAll('.', ','), 'Média por dia')),
      ]),
      const SizedBox(height: 16),
      Text(_reportDays == 7 ? 'Atividade por dia' : 'Atividade por semana',
        style: TextStyle(color: ink, fontSize: 16, fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      if (periodRecords.isEmpty)
        Text('Ainda não há registros neste período.', style: TextStyle(color: muted))
      else
        ...activityBuckets.map((entry) => Padding(
          padding: const EdgeInsets.only(bottom: 9),
          child: Row(children: [
            SizedBox(width: _reportDays == 7 ? 55 : 100,
              child: Text(entry.key, style: TextStyle(color: muted, fontSize: 11))),
            Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(12), child: LinearProgressIndicator(
              value: entry.value / peak, minHeight: 10, backgroundColor: progressTrack, color: pink,
            ))),
            const SizedBox(width: 9),
            SizedBox(width: 24, child: Text('${entry.value}', textAlign: TextAlign.end,
              style: TextStyle(color: ink, fontWeight: FontWeight.w700))),
          ]),
        )),
      if (medicationRanking.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text('Por medicamento', style: TextStyle(color: ink, fontSize: 16, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        ...medicationRanking.map((entry) => ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(entry.key, style: TextStyle(color: ink)),
          trailing: Text('${entry.value} dose(s)', style: TextStyle(color: deepPink, fontWeight: FontWeight.w800)),
        )),
      ],
      const SizedBox(height: 12),
      Text('Os relatórios contam apenas as tomadas registradas. Eles não presumem que uma dose foi esquecida quando não há registro.',
        style: TextStyle(color: muted, fontSize: 11)),
    ]);
  }

  Widget _reportMetric(String value, String label) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: surfaceColor, borderRadius: BorderRadius.circular(18)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(value, style: TextStyle(color: deepPink, fontWeight: FontWeight.w800, fontSize: 21)),
      Text(label, style: TextStyle(color: muted, fontSize: 10)),
    ]),
  );

  Future<void> _showAbout() async {
    final packageInfo = await PackageInfo.fromPlatform();
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: blush,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          CatFace(size: 88),
          const SizedBox(height: 12),
          Text('Miau Remédios', style: TextStyle(color: ink, fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text('Desenvolvido por: Clara Cavalcante', textAlign: TextAlign.center, style: TextStyle(color: ink)),
          const SizedBox(height: 4),
          Text('Versão ${packageInfo.version}', style: TextStyle(color: muted, fontSize: 12)),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fechar'))],
      ),
    );
  }

  Future<void> _openCoinShop() async {
    const goods = <({String id, String title, String detail, int price, IconData icon})>[
      (id: 'pink_bow', title: 'Laço rosa', detail: 'Um laço delicado para o gatinho', price: 25, icon: Icons.favorite),
      (id: 'flower_crown', title: 'Coroa de flores', detail: 'Uma coroa florida', price: 50, icon: Icons.local_florist),
      (id: 'starry_theme', title: 'Brilho das estrelas', detail: 'Pequenos brilhos ao redor do gatinho', price: 80, icon: Icons.auto_awesome),
    ];
    const skins = <({String id, String title, String detail, int price})>[
      (id: 'siamese', title: 'Siamês', detail: 'Pelagem creme, máscara escura e olhos azuis', price: 60),
      (id: 'persian', title: 'Persa', detail: 'Pelagem longa em tom perolado e focinho delicado', price: 80),
      (id: 'maine_coon', title: 'Maine Coon', detail: 'Pelagem ruiva rajada, olhos verdes e orelhas tufadas', price: 100),
      (id: 'ragdoll', title: 'Ragdoll', detail: 'Pelagem clara com máscara e olhos azuis', price: 120),
      (id: 'bengal', title: 'Bengal', detail: 'Pelagem dourada com pintinhas marcantes', price: 140),
      (id: 'scottish_fold', title: 'Scottish Fold', detail: 'Pelagem cinza-lilás e orelhinhas dobradas', price: 160),
      (id: 'bombay', title: 'Bombay', detail: 'Pelagem preta brilhante e olhos cor de mel', price: 180),
    ];
    await showDialog<void>(
      context: context,
      builder: (ctx) => AnimatedBuilder(
        animation: store,
        builder: (ctx, _) => AlertDialog(
          backgroundColor: blush,
          title: Row(children: [const Icon(Icons.storefront, color: Color(0xFFC0447B)), const SizedBox(width: 8), const Text('Loja do gatinho')]),
          content: SizedBox(
            width: 380,
            height: MediaQuery.of(ctx).size.height * 0.58,
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                Text('Você tem ${store.coins} moedas', style: TextStyle(color: pink, fontWeight: FontWeight.w800)),
                const SizedBox(height: 14),
                Text('Skins de raças', style: TextStyle(color: ink, fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 4),
                Text('Compre uma aparência e equipe para trocar o visual do seu gatinho.', style: TextStyle(color: muted, fontSize: 12)),
                const SizedBox(height: 8),
                ...skins.map((skin) {
                  final owned = store.ownedSkins.contains(skin.id);
                  final equipped = store.equippedSkin == skin.id;
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CatFace(size: 52, skinId: skin.id, accessoryId: 'default'),
                    title: Text(skin.title, style: TextStyle(color: ink, fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      owned ? (equipped ? 'Em uso' : 'Já adquirido') : '${skin.detail} · ${skin.price} moedas',
                      style: TextStyle(color: muted, fontSize: 11),
                    ),
                    trailing: owned
                        ? (equipped
                            ? const Icon(Icons.check_circle, color: Colors.green)
                            : TextButton(onPressed: () => store.equipSkin(skin.id), child: const Text('Usar')))
                        : FilledButton.tonal(
                            onPressed: store.coins >= skin.price ? () async { await store.buySkin(skin.id, skin.price); } : null,
                            child: Text('${skin.price} 🪙'),
                          ),
                  );
                }),
                const Divider(height: 24),
                Text('Acessórios', style: TextStyle(color: ink, fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 4),
                ...goods.map((item) {
                  final owned = store.ownedItems.contains(item.id);
                  final equipped = store.equippedItem == item.id;
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(backgroundColor: softPink, child: Icon(item.icon, color: deepPink)),
                    title: Text(item.title, style: TextStyle(color: ink, fontWeight: FontWeight.w700)),
                    subtitle: Text(owned ? (equipped ? 'Em uso' : 'Já adquirido') : '${item.detail} · ${item.price} moedas', style: TextStyle(color: muted, fontSize: 11)),
                    trailing: owned
                        ? (equipped ? const Icon(Icons.check_circle, color: Colors.green) : TextButton(onPressed: () => store.buyItem(item.id, item.price), child: const Text('Usar')))
                        : FilledButton.tonal(onPressed: store.coins >= item.price ? () async { await store.buyItem(item.id, item.price); } : null, child: Text('${item.price} 🪙')),
                  );
                }),
                const SizedBox(height: 8),
                Text('Ganhe 5 moedas ao marcar uma dose como tomada. Se desfizer a marcação, as moedas são devolvidas.', style: TextStyle(color: muted, fontSize: 12)),
              ],
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fechar'))],
        ),
      ),
    );
  }

  Future<void> _checkForAppUpdates() async {
    // Este repositório será a origem pública das Releases do Miau Remédios.
    const owner = 'claralimasilva';
    const repository = 'miau-remedios';
    final updater = FlutterOtaUpdate(
      owner: owner,
      repo: repository,
      assetPattern: RegExp(r'^miau-remedios-[0-9]+\.[0-9]+\.[0-9]+\.apk$'),
    );

    var checkingDialogOpen = true;
    var downloadingDialogOpen = false;
    StateSetter? updateProgressState;
    double? progress;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => const AlertDialog(
        content: Row(children: [
          CircularProgressIndicator(),
          SizedBox(width: 18),
          Expanded(child: Text('Verificando atualizações no GitHub...')),
        ]),
      ),
    );

    try {
      final release = await updater.checkForUpdate();
      if (!mounted) return;
      if (checkingDialogOpen) {
        Navigator.of(context, rootNavigator: true).pop();
        checkingDialogOpen = false;
      }
      if (release == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Você já está usando a versão mais recente.')),
        );
        return;
      }

      final accepted = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: blush,
          title: Text('Atualização disponível', style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
          content: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Nova versão: ${release.version}', style: TextStyle(color: deepPink, fontWeight: FontWeight.w800)),
              if (release.notes.trim().isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(release.notes, style: TextStyle(color: ink)),
              ],
              const SizedBox(height: 10),
              Text('O Android abrirá a tela de instalação. Você precisará confirmar a atualização.', style: TextStyle(color: muted, fontSize: 12)),
            ],
          )),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Agora não')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Baixar atualização')),
          ],
        ),
      );
      if (accepted != true || !mounted) return;

      downloadingDialogOpen = true;
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            updateProgressState = setDialogState;
            return AlertDialog(
              backgroundColor: blush,
              title: Text('Baixando atualização', style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
              content: Column(mainAxisSize: MainAxisSize.min, children: [
                LinearProgressIndicator(value: progress, color: pink),
                const SizedBox(height: 12),
                Text(progress == null ? 'Conectando ao GitHub...' : '${(progress! * 100).round()}%',
                  style: TextStyle(color: muted)),
              ]),
            );
          },
        ),
      );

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
      if (mounted && checkingDialogOpen) {
        Navigator.of(context, rootNavigator: true).pop();
        checkingDialogOpen = false;
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível atualizar: $error')),
      );
    }
  }

  Future<void> _requestNotificationAccess() async {
    try {
      final androidPlugin = notifications.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final notificationsGranted = await androidPlugin?.requestNotificationsPermission();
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
                name: medication.name,
                amount: medication.amount,
                time: TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1])),
              );
              scheduledCount++;
            } catch (error, stack) {
              debugPrint('Não foi possível reagendar ${medication.name} às $time: $error');
              debugPrintStack(stackTrace: stack);
            }
          }
        }
      }
      if (!mounted) return;
      final allPermissions = notificationsGranted == true && exactGranted == true;
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: blush,
          title: Text(allPermissions ? 'Alarmes autorizados' : 'Falta uma autorização'),
          content: Text(
            allPermissions
                ? 'Permissões liberadas. $scheduledCount de ${store.totalDoseCount} horários foram programados com horário exato, som Miau e vibração. Faça um teste pelo botão de notificação de teste.'
                : 'Para os lembretes funcionarem pontualmente, habilite as duas permissões: notificações e “Alarmes e lembretes”. Se o Android abriu a tela especial, ative o acesso, volte ao Miau Remédios e toque novamente em “Ativar notificações e alarmes” para reprogramar os horários.',
            style: TextStyle(color: ink),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fechar'))],
        ),
      );
      await _refreshNotificationAccess();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível configurar os alarmes: $error')),
      );
    }
  }

  Future<void> _openSettings() async {
    final controller = TextEditingController(text: store.profileName);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (dialogContext, setDialogState) => AlertDialog(
        backgroundColor: blush,
        title: Text('Personalizar aplicativo'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: controller,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nome da pessoa'),
          ),
          const SizedBox(height: 18),
          Align(alignment: Alignment.centerLeft, child: Text('Aparência', style: TextStyle(fontWeight: FontWeight.w700, color: ink))),
          const SizedBox(height: 6),
          DropdownButtonFormField<String>(
            value: store.themePreference,
            decoration: const InputDecoration(labelText: 'Tema do aplicativo'),
            items: const [
              DropdownMenuItem(value: 'system', child: Text('Automático (seguir celular)')),
              DropdownMenuItem(value: 'light', child: Text('Claro')),
              DropdownMenuItem(value: 'dark', child: Text('Escuro')),
            ],
            onChanged: (value) { if (value != null) { store.setThemePreference(value); setDialogState(() {}); } },
          ),
          const SizedBox(height: 8),
          Align(alignment: Alignment.centerLeft, child: OutlinedButton.icon(
            onPressed: () {
              Navigator.pop(dialogContext);
              _checkForAppUpdates();
            },
            icon: const Icon(Icons.system_update_alt),
            label: const Text('Verificar atualizações'),
          )),
          const SizedBox(height: 8),
          Align(alignment: Alignment.centerLeft, child: OutlinedButton.icon(
            onPressed: _requestNotificationAccess,
            icon: const Icon(Icons.notifications_active_outlined),
            label: const Text('Ativar notificações e alarmes'),
          )),
          const SizedBox(height: 6),
          Align(alignment: Alignment.centerLeft, child: OutlinedButton.icon(
            onPressed: () async {
              try {
                await NotificationService.showTestNotification();
                if (dialogContext.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Notificação de teste enviada. Confira a barra de notificações.')),
                  );
                }
              } catch (error) {
                if (dialogContext.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Falha ao enviar notificação: $error')),
                  );
                }
              }
            },
            icon: const Icon(Icons.notification_important_outlined),
            label: const Text('Enviar notificação de teste'),
          )),
          const SizedBox(height: 12),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text('Cancelar')),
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
    final result = await showDialog<Medication>(
      context: context, builder: (_) => const MedicationDialog(),
    );
    if (result != null) {
      try {
        await store.add(result);
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Medicamento salvo, mas o alarme não foi programado: $error')),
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
      Text('Meus remédios', style: TextStyle(fontSize: 29, fontWeight: FontWeight.w800, color: ink)),
      Text('Organize seus medicamentos e horários.', style: TextStyle(color: muted)),
      const SizedBox(height: 20),
      if (store.items.isEmpty) const EmptyState(text: 'Você ainda não cadastrou medicamentos.'),
      ...store.items.map((m) => Card(
        color: surfaceColor, elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          leading: CircleAvatar(backgroundColor: blush, child: Icon(Icons.medication, color: pink)),
          title: Text(m.name, style: TextStyle(fontWeight: FontWeight.w800, color: ink)),
          subtitle: Text(
            '${m.amount} · ${m.times.join(' / ')}'
            '${m.note.isEmpty ? '' : '\n${m.note}'}'
            '${m.stockRemaining == null ? '\nEstoque não cadastrado' : '\nEstoque: ${m.stockLabel}'}'
            '${m.needsRestock ? ' · Comprar mais' : ''}',
            style: TextStyle(color: m.needsRestock ? deepPink : muted),
          ),
          isThreeLine: true,
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
              tooltip: 'Editar medicamento',
              icon: Icon(Icons.edit_outlined, color: pink),
              onPressed: () async {
                final updated = await showDialog<Medication>(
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
              final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
                title: Text('Excluir medicamento?'),
                content: Text('Deseja excluir ${m.name} e seu lembrete?'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Cancelar')),
                  FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Excluir')),
                ],
              ));
                if (ok == true) await store.delete(m);
              },
            ),
          ]),
        ),
      )),
      const SizedBox(height: 14),
      OutlinedButton.icon(onPressed: onAdd, icon: const Icon(Icons.add), label: Text('Adicionar medicamento')),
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
  String? validationError;

  @override
  void initState() {
    super.initState();
    final medication = widget.medication;
    name = TextEditingController(text: medication?.name ?? '');
    amount = TextEditingController(text: medication?.amount ?? '1 comprimido');
    note = TextEditingController(text: medication?.note ?? '');
    stockRemaining = TextEditingController(
      text: medication?.stockRemaining == null
          ? '' : formatQuantity(medication!.stockRemaining!),
    );
    stockUnit = TextEditingController(text: medication?.stockUnit ?? 'comprimidos');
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
    }).toList()..sort((a, b) => formatTimeOfDay(a).compareTo(formatTimeOfDay(b)));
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
    content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
      TextField(controller: name, textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(labelText: 'Nome do medicamento')),
      const SizedBox(height: 8),
      TextField(controller: amount,
        decoration: const InputDecoration(labelText: 'Dose (ex.: 1 comprimido ou 5 mL)')),
      const SizedBox(height: 8),
      TextField(controller: note, decoration: const InputDecoration(labelText: 'Observação (opcional)')),
      const SizedBox(height: 16),
      Align(alignment: Alignment.centerLeft, child: Text('Controle de estoque',
        style: TextStyle(color: deepPink, fontWeight: FontWeight.w800))),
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
        Expanded(child: TextField(
          controller: stockAlertAt,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Avisar quando restarem'),
        )),
        const SizedBox(width: 12),
        Expanded(child: TextField(
          controller: unitsPerDose,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Unidades por dose'),
        )),
      ]),
      const SizedBox(height: 4),
      Align(alignment: Alignment.centerLeft, child: Text(
        'Ao marcar uma dose como tomada, o estoque será reduzido automaticamente.',
        style: TextStyle(color: muted, fontSize: 12),
      )),
      const SizedBox(height: 12),
      Align(alignment: Alignment.centerLeft, child: Text('Horários diários',
        style: TextStyle(color: deepPink, fontWeight: FontWeight.w800))),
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
                existing != scheduled && formatTimeOfDay(existing) == formatted);
            if (duplicate) {
              setState(() => validationError = 'Esse horário já foi adicionado.');
              return;
            }
            setState(() {
              final index = times.indexOf(scheduled);
              if (index >= 0) times[index] = selected;
              times.sort((a, b) => formatTimeOfDay(a).compareTo(formatTimeOfDay(b)));
              validationError = null;
            });
          },
          onDeleted: times.length > 1 ? () => setState(() => times.remove(scheduled)) : null,
        )),
        ActionChip(
          avatar: Icon(Icons.add, color: pink),
          label: const Text('Adicionar horário'),
          onPressed: () async {
            final selected = await showTimePicker(
              context: context,
              initialTime: times.isEmpty ? const TimeOfDay(hour: 7, minute: 0) : times.last,
            );
            if (selected == null) return;
            final formatted = formatTimeOfDay(selected);
            if (times.any((existing) => formatTimeOfDay(existing) == formatted)) {
              setState(() => validationError = 'Esse horário já foi adicionado.');
              return;
            }
            setState(() {
              times.add(selected);
              times.sort((a, b) => formatTimeOfDay(a).compareTo(formatTimeOfDay(b)));
              validationError = null;
            });
          },
        ),
      ]),
      const SizedBox(height: 4),
      Text('Toque em um horário para alterá-lo ou use “Adicionar horário” para incluir outros.',
        style: TextStyle(color: muted, fontSize: 12)),
      if (validationError != null)
        Align(alignment: Alignment.centerLeft, child: Text(
          validationError!, style: TextStyle(color: Colors.red, fontSize: 12),
        )),
    ])),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text('Cancelar')),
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
            setState(() => validationError = 'Informe o nome e a dose do medicamento.');
            return;
          }
          if ((stockText.isNotEmpty && (stock == null || !stock.isFinite || stock < 0)) ||
              alert == null || !alert.isFinite || alert < 0 ||
              doseUnits == null || !doseUnits.isFinite || doseUnits <= 0 ||
              stockUnit.text.trim().isEmpty) {
            setState(() => validationError = 'Confira os valores do estoque e informe uma unidade válida.');
            return;
          }
          final previous = widget.medication;
          final id = previous?.id ??
              DateTime.now().microsecondsSinceEpoch.remainder(2147483647);
          Navigator.pop(context, Medication(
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
          ));
        },
        child: Text('Salvar'),
      ),
    ],
  );
}

class CatFace extends StatelessWidget {
  CatFace({super.key, this.size = 64, this.skinId, this.accessoryId});
  final double size;
  final String? skinId;
  final String? accessoryId;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: size, height: size,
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
      canvas.drawOval(Rect.fromCenter(center: Offset(19 * s, 51 * s), width: 12 * s, height: 21 * s), fill);
      canvas.drawOval(Rect.fromCenter(center: Offset(81 * s, 51 * s), width: 12 * s, height: 21 * s), fill);
      fill.color = headColor;
      canvas.drawCircle(Offset(19 * s, 51 * s), 3.5 * s, fill);
      canvas.drawCircle(Offset(81 * s, 51 * s), 3.5 * s, fill);
    } else if (skinId == 'maine_coon') {
      stroke.color = markingColor.withValues(alpha: 0.75);
      stroke.strokeWidth = 2.1 * s;
      final stripes = Path()
        ..moveTo(39 * s, 31 * s)..quadraticBezierTo(36 * s, 37 * s, 38 * s, 42 * s)
        ..moveTo(50 * s, 29 * s)..quadraticBezierTo(48 * s, 35 * s, 50 * s, 40 * s)
        ..moveTo(61 * s, 31 * s)..quadraticBezierTo(64 * s, 37 * s, 62 * s, 42 * s);
      canvas.drawPath(stripes, stroke);
    } else if (skinId == 'persian') {
      // Pelagem mais cheia sugerida por três curvas curtas nas bochechas.
      stroke.color = markingColor.withValues(alpha: 0.7);
      stroke.strokeWidth = 1.8 * s;
      final fluff = Path()
        ..moveTo(13 * s, 72 * s)..quadraticBezierTo(18 * s, 78 * s, 22 * s, 76 * s)
        ..moveTo(87 * s, 72 * s)..quadraticBezierTo(82 * s, 78 * s, 78 * s, 76 * s);
      canvas.drawPath(fluff, stroke);
    } else if (skinId == 'bengal') {
      fill.color = markingColor.withValues(alpha: 0.72);
      for (final spot in <Offset>[
        Offset(35 * s, 39 * s), Offset(50 * s, 35 * s), Offset(65 * s, 39 * s),
        Offset(23 * s, 57 * s), Offset(77 * s, 57 * s),
      ]) {
        canvas.drawOval(Rect.fromCenter(center: spot, width: 4.4 * s, height: 3.2 * s), fill);
      }
    } else if (skinId == 'scottish_fold') {
      // Pequenos vincos sugerem a orelha dobrada, sem alterar a silhueta-base.
      stroke.color = markingColor;
      stroke.strokeWidth = 2 * s;
      final folds = Path()
        ..moveTo(18 * s, 17 * s)..quadraticBezierTo(23 * s, 14 * s, 28 * s, 19 * s)
        ..moveTo(82 * s, 17 * s)..quadraticBezierTo(77 * s, 14 * s, 72 * s, 19 * s);
      canvas.drawPath(folds, stroke);
    }

    // Olhos, brilho, nariz, sorriso, bochechas e bigodes iguais ao mascote original.
    fill.color = eyeColor;
    canvas.drawOval(Rect.fromCenter(center: Offset(35 * s, 55 * s), width: 7 * s, height: 9 * s), fill);
    canvas.drawOval(Rect.fromCenter(center: Offset(65 * s, 55 * s), width: 7 * s, height: 9 * s), fill);
    fill.color = Colors.white;
    canvas.drawCircle(Offset(36.3 * s, 53.2 * s), 1.3 * s, fill);
    canvas.drawCircle(Offset(66.3 * s, 53.2 * s), 1.3 * s, fill);

    fill.color = cheekColor;
    canvas.drawOval(Rect.fromCenter(center: Offset(25 * s, 69 * s), width: 15 * s, height: 8 * s), fill);
    canvas.drawOval(Rect.fromCenter(center: Offset(75 * s, 69 * s), width: 15 * s, height: 8 * s), fill);

    stroke.color = whiskerColor;
    stroke.strokeWidth = 1.5 * s;
    final whiskers = Path()
      ..moveTo(15 * s, 61 * s)..lineTo(5 * s, 58 * s)
      ..moveTo(15 * s, 67 * s)..lineTo(4 * s, 68 * s)
      ..moveTo(85 * s, 61 * s)..lineTo(95 * s, 58 * s)
      ..moveTo(85 * s, 67 * s)..lineTo(96 * s, 68 * s);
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
        ..moveTo(29 * s, 23 * s)..quadraticBezierTo(19 * s, 13 * s, 18 * s, 25 * s)..quadraticBezierTo(22 * s, 33 * s, 30 * s, 27 * s)
        ..moveTo(31 * s, 23 * s)..quadraticBezierTo(40 * s, 13 * s, 42 * s, 25 * s)..quadraticBezierTo(38 * s, 33 * s, 30 * s, 27 * s);
      canvas.drawPath(bow, fill);
      canvas.drawCircle(Offset(30 * s, 25 * s), 3 * s, Paint()..color = const Color(0xFFB94779));
    } else if (accessoryId == 'flower_crown') {
      stroke.color = const Color(0xFF78A66B);
      stroke.strokeWidth = 2 * s;
      final stem = Path()..moveTo(25 * s, 34 * s)..quadraticBezierTo(50 * s, 12 * s, 75 * s, 34 * s);
      canvas.drawPath(stem, stroke);
      for (final center in <Offset>[Offset(31 * s, 27 * s), Offset(42 * s, 20 * s), Offset(55 * s, 20 * s), Offset(68 * s, 27 * s)]) {
        fill.color = const Color(0xFFFFD5E3);
        for (var i = 0; i < 5; i++) {
          final angle = i * 6.283185307179586 / 5;
          canvas.drawCircle(Offset(center.dx + 3 * s * math.cos(angle), center.dy + 3 * s * math.sin(angle)), 2.2 * s, fill);
        }
        fill.color = const Color(0xFFE8B64F);
        canvas.drawCircle(center, 1.6 * s, fill);
      }
    } else if (accessoryId == 'starry_theme') {
      stroke.color = const Color(0xFFE6B95C);
      stroke.strokeWidth = 1.8 * s;
      for (final point in <Offset>[Offset(10 * s, 42 * s), Offset(90 * s, 42 * s), Offset(50 * s, 8 * s)]) {
        canvas.drawLine(Offset(point.dx - 3 * s, point.dy), Offset(point.dx + 3 * s, point.dy), stroke);
        canvas.drawLine(Offset(point.dx, point.dy - 3 * s), Offset(point.dx, point.dy + 3 * s), stroke);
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
    decoration: BoxDecoration(color: surfaceColor, borderRadius: BorderRadius.circular(22)),
    child: Column(children: [
      CatFace(size: 70),
      const SizedBox(height: 10),
      Text(text, textAlign: TextAlign.center, style: TextStyle(color: muted)),
    ]),
  );
}

String formatQuantity(double value) =>
    value == value.roundToDouble()
        ? value.toInt().toString()
        : value.toString().replaceAll('.', ',');

extension FirstOrNull<E> on Iterable<E> {
  E? get firstOrNull => isEmpty ? null : first;
}
