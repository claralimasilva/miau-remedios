part of '../main.dart';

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

  /// The default cat is always available, even when restored data lacks it.
  Future<void> equipSkin(String id) async {
    if (id != 'default' && !ownedSkins.contains(id)) return;
    equippedSkin = id;
    await _save();
  }

  /// Equips an owned accessory, or removes it with `'default'`.
  Future<void> equipItem(String id) async {
    if (id != 'default' && !ownedItems.contains(id)) return;
    equippedItem = id;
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
