part of '../main.dart';

class MedicationStore extends ChangeNotifier {
  static const medicationsKey = 'medications_v1';
  static const _key = medicationsKey;
  static const _historyKey = 'dose_history_v1';

  /// Next days' doses, already computed, for the home-screen widget. The
  /// widget only reads this: it never recomputes schedules in Kotlin.
  static const widgetOccurrencesKey = 'widget_occurrences_v1';
  static const widgetDays = 7;
  static const _profileKey = 'profile_name_v1';
  static const _themeKey = 'theme_preference_v1';
  static const _coinsKey = 'miau_coins_v1';
  static const _ownedKey = 'miau_owned_items_v1';
  static const _equippedKey = 'miau_equipped_item_v1';
  static const _ownedSkinsKey = 'miau_owned_skins_v1';
  static const _equippedSkinKey = 'miau_equipped_skin_v1';
  static const adHocUnlinkedMedicationId = -1;
  final List<Medication> items = [];
  final List<DoseRecord> history = [];
  SerialDoseActions _persistence = SerialDoseActions();
  static const _doseStorage = MethodChannel('miau_remedios/dose_storage');
  Future<void>? _doseWrite;
  @visibleForTesting
  bool useNativeDoseStorageForTest = false;

  @visibleForTesting
  void resetPersistenceForTest() {
    _persistence = SerialDoseActions();
    _doseWrite = null;
    useNativeDoseStorageForTest = false;
  }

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
    if (_doseWrite != null) await _doseWrite;
    if (!['system', 'light', 'dark'].contains(value)) return;
    themePreference = value;
    await _persistence.run(() async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_themeKey, value);
    });
    notifyListeners();
    await _refreshMedicationWidget();
  }

  Future<void> setProfileName(String value) async {
    if (_doseWrite != null) await _doseWrite;
    final cleaned = value.trim();
    if (cleaned.isEmpty) return;
    profileName = cleaned;
    await _persistence.run(() async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_profileKey, cleaned);
    });
    notifyListeners();
    await _refreshMedicationWidget();
  }

  Future<void> load() async {
    await _persistence.run(() async {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.reload(); // Lê também alterações feitas pelo widget nativo.
        profileName = prefs.getString(_profileKey) ?? '';
        defaultReminderMode =
            ReminderMode.fromStorage(prefs.getString('default_reminder_mode'));
        themePreference = prefs.getString(_themeKey) ?? 'system';
        coins = prefs.getInt(_coinsKey) ?? 0;
        ownedItems = (prefs.getStringList(_ownedKey) ?? ['default']).toSet();
        ownedSkins =
            (prefs.getStringList(_ownedSkinsKey) ?? ['default']).toSet();
        // IDs desconhecidos ou não comprados voltam ao padrão para exibição;
        // as compras em ownedItems/ownedSkins são mantidas.
        equippedItem =
            displayableAccessory(prefs.getString(_equippedKey), ownedItems);
        equippedSkin =
            displayableSkin(prefs.getString(_equippedSkinKey), ownedSkins);
        var historyNeedsPersistence = false;
        final rawHistory = prefs.getString(_historyKey);
        if (rawHistory != null) {
          final decodedHistory = (jsonDecode(rawHistory) as List)
              .map(
                  (entry) => DoseRecord.fromJson(entry as Map<String, dynamic>))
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
          final recordedDays = {
            for (final record in history)
              if (!record.isAdHoc) (record.medicationId, record.dateKey)
          };
          for (final medication in items) {
            final oldDate = medication.takenDate;
            if (medication.taken &&
                oldDate != null &&
                recordedDays.add((medication.id, oldDate))) {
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

          final index = DoseHistoryIndex(history);
          for (final medication in items) {
            _refreshTakenToday(medication, index: index);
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
    });
    notifyListeners();
    // Recria os alarmes ao abrir o app, inclusive após reinicialização do aparelho.
    await reconcileAlarms();
    isLoaded = true;
    await _persistence.run(() async {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
            widgetOccurrencesKey, widgetOccurrencesJson(DateTime.now()));
      } catch (_) {
        debugPrint('Não foi possível atualizar os dados do widget.');
      }
    });
    await _refreshMedicationWidget();
    await NotificationService.processPendingResponse();
  }

  Future<void> _save({bool strict = false}) async {
    final normalizedHistory = deduplicateDoseRecords(history);
    history
      ..clear()
      ..addAll(normalizedHistory);
    // Capture one coherent state before yielding. A later save cannot
    // interleave its preference writes with this one.
    final snapshot = <String, Object>{
      _key: jsonEncode(items.map((e) => e.toJson()).toList()),
      _historyKey: jsonEncode(history.map((e) => e.toJson()).toList()),
      _profileKey: profileName,
      _themeKey: themePreference,
      _coinsKey: coins,
      _ownedKey: ownedItems.toList(),
      _equippedKey: equippedItem,
      _ownedSkinsKey: ownedSkins.toList(),
      _equippedSkinKey: equippedSkin,
      widgetOccurrencesKey: widgetOccurrencesJson(DateTime.now()),
    };
    await _persistence.run(() async {
      final prefs = await SharedPreferences.getInstance();
      for (final entry in snapshot.entries) {
        final value = entry.value;
        final saved = await switch (value) {
          String v => prefs.setString(entry.key, v),
          int v => prefs.setInt(entry.key, v),
          List<String> v => prefs.setStringList(entry.key, v),
          _ => throw StateError('Tipo de preferência inválido.'),
        };
        if (!saved && strict) {
          throw StateError('Não foi possível salvar todos os dados.');
        }
      }
    });
    notifyListeners();
    await _refreshMedicationWidget();
  }

  // The Android widget and Dart app share these legacy preference keys.
  // A dose is acknowledged only when the native owner commits them together.
  // Keep the candidate out of the live store until durable confirmation.
  Future<bool> _commitDoseChange(bool Function() change,
      {bool reconcile = true}) async {
    // Queue distinct doses instead of rejecting a legitimate concurrent tap.
    // Identity validation runs inside the queue, so duplicates remain no-ops.
    var changed = false;
    final task = _persistence.run(() async {
      final prefs = await SharedPreferences.getInstance();
      final expected = <String, Object?>{
        _key: prefs.getString(_key),
        _historyKey: prefs.getString(_historyKey),
        _coinsKey: prefs.getInt(_coinsKey),
      };
      final beforeHistory = List<DoseRecord>.of(history);
      final beforeCoins = coins;
      final beforeStates = {
        for (final item in items)
          item: (
            stock: item.stockRemaining,
            taken: item.taken,
            date: item.takenDate
          ),
      };
      late List<DoseRecord> afterHistory;
      late int afterCoins;
      late Map<Medication, ({double? stock, bool taken, String? date})>
          afterStates;
      late Map<String, Object> candidate;
      try {
        if (!change()) return;
        afterHistory = deduplicateDoseRecords(history);
        afterCoins = coins;
        afterStates = {
          for (final item in items)
            item: (
              stock: item.stockRemaining,
              taken: item.taken,
              date: item.takenDate
            ),
        };
        candidate = {
          _key: jsonEncode(items.map((e) => e.toJson()).toList()),
          _historyKey: jsonEncode(afterHistory.map((e) => e.toJson()).toList()),
          _coinsKey: afterCoins,
          widgetOccurrencesKey: widgetOccurrencesJson(DateTime.now()),
        };
      } finally {
        history
          ..clear()
          ..addAll(beforeHistory);
        coins = beforeCoins;
        for (final entry in beforeStates.entries) {
          entry.key.stockRemaining = entry.value.stock;
          entry.key.taken = entry.value.taken;
          entry.key.takenDate = entry.value.date;
        }
      }
      if (useNativeDoseStorageForTest || (!kIsWeb && Platform.isAndroid)) {
        final committed = await _doseStorage.invokeMethod<bool>('commit', {
          'expected': expected,
          'candidate': candidate,
        });
        if (committed != true) {
          throw StateError('Dados alterados ou gravação não confirmada.');
        }
        try {
          await prefs.reload();
        } catch (_) {
          debugPrint('Não foi possível atualizar o cache de preferências.');
        }
      } else {
        // Non-Android test/desktop storage has no native Android transaction.
        // Restore successful writes on failure and never acknowledge a partial save.
        final previous = {
          ...expected,
          widgetOccurrencesKey: prefs.getString(widgetOccurrencesKey),
        };
        final written = <String>[];
        try {
          for (final entry in candidate.entries) {
            final saved = entry.value is int
                ? await prefs.setInt(entry.key, entry.value as int)
                : await prefs.setString(entry.key, entry.value as String);
            if (!saved) throw StateError('Não foi possível salvar a dose.');
            written.add(entry.key);
          }
        } catch (_) {
          for (final key in written.reversed) {
            final value = previous[key];
            final restored = value == null
                ? await prefs.remove(key)
                : value is int
                    ? await prefs.setInt(key, value)
                    : await prefs.setString(key, value as String);
            if (!restored) {
              throw StateError(
                  'Gravação não confirmada; revise os dados locais.');
            }
          }
          await prefs.reload();
          rethrow;
        }
      }
      history
        ..clear()
        ..addAll(afterHistory);
      coins = afterCoins;
      for (final entry in afterStates.entries) {
        entry.key.stockRemaining = entry.value.stock;
        entry.key.taken = entry.value.taken;
        entry.key.takenDate = entry.value.date;
      }
      changed = true;
    });
    final pending =
        task.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    _doseWrite = pending;
    try {
      await task;
    } finally {
      // An earlier operation must not clear a later queued write's guard.
      if (identical(_doseWrite, pending)) _doseWrite = null;
    }
    if (changed) {
      notifyListeners();
      await _refreshMedicationWidget();
      if (reconcile) await reconcileAlarms();
    }
    return changed;
  }

  Future<void> add(Medication medication) async {
    if (_doseWrite != null) await _doseWrite;
    items.add(medication);
    await _save();
    await reconcileAlarms(strict: true);
  }

  bool get hasLegacyContinuousHistory => history.any((record) =>
      !record.isAdHoc &&
      record.occurrenceUtc == null &&
      items.any((med) =>
          med.id == record.medicationId &&
          med.schedules
                  .versionOn(DateTime.parse(record.dateKey))
                  ?.isContinuous ==
              true));

  bool _legacyConflict(int id, String day, String time, int? utc) =>
      utc != null &&
      history.any((record) =>
          !record.isAdHoc &&
          record.medicationId == id &&
          record.occurrenceUtc == null &&
          record.dateKey == day &&
          record.scheduledTime == time);

  Future<bool> recordDose(
    Medication medication,
    DateTime takenAt, {
    String? scheduledTime,
    String? scheduledDateKey,
    int? occurrenceUtc,
  }) =>
      _commitDoseChange(() {
        final date = scheduledDateKey ?? doseDateKey(takenAt);
        final doseSlot =
            scheduledTime ?? formatTimeOfDay(TimeOfDay.fromDateTime(takenAt));
        if (_legacyConflict(medication.id, date, doseSlot, occurrenceUtc)) {
          return false;
        }
        final identity =
            doseIdentity(medication.id, date, doseSlot, occurrenceUtc);
        final hasTakenRecord = history.any((record) =>
            record.identity == identity && record.status == 'taken');
        if (hasTakenRecord) return false;
        history.removeWhere((record) => record.identity == identity);

        // Toda tomada confirmada pelo usuário, inclusive quando registrada
        // depois da meia-noite, recebe moedas. O histórico impede duplicidade.
        // Uso eventual não rende moedas: sem agenda, viraria moeda ilimitada.
        final historicalSchedule =
            medication.schedules.versionOn(DateTime.parse(date))?.schedule;
        final awardedCoins =
            !(historicalSchedule?.isAsNeeded ?? medication.isAsNeeded);
        final today = doseDateKey(DateTime.now());
        // Registros retroativos documentam uma tomada passada, mas não podem
        // descontar do estoque atual do aparelho.
        final consumed =
            doseDateKey(takenAt) == today && medication.stockRemaining != null
                ? medication.unitsPerDose
                : 0.0;
        if (consumed > 0 && medication.stockRemaining != null) {
          medication.stockRemaining = (medication.stockRemaining! - consumed)
              .clamp(0.0, 1e12)
              .toDouble();
        }
        if (awardedCoins) coins += 5;

        history.add(DoseRecord(
          medicationId: medication.id,
          medicationName: medication.name,
          amount: medication.amount,
          scheduledTime: doseSlot,
          dateKey: date,
          takenAt: takenAt,
          occurrenceUtc: occurrenceUtc,
          coinsAwarded: awardedCoins,
          stockConsumed: consumed,
        ));
        history.sort((a, b) {
          final dateOrder = b.dateKey.compareTo(a.dateKey);
          if (dateOrder != 0) return dateOrder;
          return (b.takenAt ?? DateTime(1970))
              .compareTo(a.takenAt ?? DateTime(1970));
        });

        if (date == today) _refreshTakenToday(medication);
        return true;
      });

  String generateAdHocId([DateTime? now]) {
    final random = math.Random.secure();
    final suffix = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    return '${(now ?? DateTime.now()).microsecondsSinceEpoch}_$suffix';
  }

  bool _adHocStockUnitMatches(Medication medication, String unit) =>
      medication.stockUnit.trim().isNotEmpty &&
      medication.stockUnit.trim().toLowerCase() == unit.trim().toLowerCase();

  void _validateAdHocStock(
    Medication? medication,
    String unit,
    double doseValue, {
    double restoredStock = 0,
  }) {
    final remaining = medication?.stockRemaining;
    if (medication == null ||
        remaining == null ||
        !_adHocStockUnitMatches(medication, unit) ||
        !remaining.isFinite ||
        remaining + restoredStock < doseValue) {
      throw StateError('Unidade ou quantidade incompatível com o estoque.');
    }
  }

  /// Records a single occasional (ad-hoc) dose without creating a recurring
  /// medication or scheduling alarms. Stock is only deducted when linked to an
  /// existing medication with stock AND [deductStock] is explicitly true.
  Future<bool> recordAdHocDose({
    required String medicationName,
    required double doseValue,
    required String doseUnit,
    required DateTime takenAt,
    int? linkedMedicationId,
    String? reason,
    String? note,
    bool deductStock = false,
    String? adHocId,
  }) =>
      _commitDoseChange(() {
        final name = medicationName.trim();
        final unit = doseUnit.trim();
        if (name.isEmpty ||
            unit.isEmpty ||
            !doseValue.isFinite ||
            doseValue <= 0) {
          throw ArgumentError('Informe nome, dose maior que zero e unidade.');
        }
        final cleanedReason = reason?.trim();
        final cleanedNote = note?.trim();
        final id = (adHocId != null && adHocId.trim().isNotEmpty)
            ? adHocId.trim()
            : generateAdHocId(takenAt);
        if (history.any((record) => record.isAdHoc && record.adHocId == id)) {
          return false;
        }

        final linked = linkedMedicationId == null
            ? null
            : items.where((item) => item.id == linkedMedicationId).firstOrNull;
        if (deductStock) {
          _validateAdHocStock(linked, unit, doseValue);
        }
        var consumed = 0.0;
        if (deductStock && linked != null && linked.stockRemaining != null) {
          consumed = math
              .min(doseValue, linked.stockRemaining!)
              .clamp(0.0, 1e12)
              .toDouble();
          linked.stockRemaining =
              (linked.stockRemaining! - consumed).clamp(0.0, 1e12).toDouble();
        }

        final record = DoseRecord(
          medicationId: linked?.id ?? adHocUnlinkedMedicationId,
          medicationName: name,
          amount: '${formatQuantity(doseValue)} $unit',
          scheduledTime: formatTimeOfDay(TimeOfDay.fromDateTime(takenAt)),
          dateKey: doseDateKey(takenAt),
          takenAt: takenAt,
          coinsAwarded: false,
          stockConsumed: consumed,
          status: 'taken',
          isAdHoc: true,
          adHocId: id,
          reason: (cleanedReason == null || cleanedReason.isEmpty)
              ? null
              : cleanedReason,
          note:
              (cleanedNote == null || cleanedNote.isEmpty) ? null : cleanedNote,
          doseValue: doseValue,
          doseUnit: unit,
        );

        history.add(record);
        return true;
      }, reconcile: false);

  /// Updates an existing ad-hoc dose without touching scheduled doses,
  /// treatments, or alarms. Adjusts stock only when explicitly requested.
  Future<bool> updateAdHocDose({
    required DoseRecord original,
    required String medicationName,
    required double doseValue,
    required String doseUnit,
    required DateTime takenAt,
    int? linkedMedicationId,
    String? reason,
    String? note,
    bool deductStock = false,
  }) =>
      _commitDoseChange(() {
        if (!original.isAdHoc || original.adHocId == null) return false;
        final name = medicationName.trim();
        final unit = doseUnit.trim();
        if (name.isEmpty ||
            unit.isEmpty ||
            !doseValue.isFinite ||
            doseValue <= 0) {
          throw ArgumentError('Informe nome, dose maior que zero e unidade.');
        }
        final index = history.indexWhere(
            (item) => item.isAdHoc && item.adHocId == original.adHocId);
        if (index < 0) return false;

        final previousRecord = history[index];
        final previousLinked =
            previousRecord.medicationId == adHocUnlinkedMedicationId
                ? null
                : items
                    .where((item) => item.id == previousRecord.medicationId)
                    .firstOrNull;
        final nextLinked = linkedMedicationId == null
            ? null
            : items.where((item) => item.id == linkedMedicationId).firstOrNull;

        if (deductStock) {
          _validateAdHocStock(
            nextLinked,
            unit,
            doseValue,
            restoredStock:
                nextLinked == previousLinked ? previousRecord.stockConsumed : 0,
          );
        }
        if (previousLinked != null &&
            previousLinked.stockRemaining != null &&
            previousRecord.stockConsumed > 0) {
          previousLinked.stockRemaining =
              (previousLinked.stockRemaining! + previousRecord.stockConsumed)
                  .clamp(0.0, 1e12)
                  .toDouble();
        }

        var consumed = 0.0;
        if (deductStock &&
            nextLinked != null &&
            nextLinked.stockRemaining != null) {
          consumed = math
              .min(doseValue, nextLinked.stockRemaining!)
              .clamp(0.0, 1e12)
              .toDouble();
          nextLinked.stockRemaining = (nextLinked.stockRemaining! - consumed)
              .clamp(0.0, 1e12)
              .toDouble();
        }

        final cleanedReason = reason?.trim();
        final cleanedNote = note?.trim();
        history[index] = DoseRecord(
          medicationId: nextLinked?.id ?? adHocUnlinkedMedicationId,
          medicationName: name,
          amount: '${formatQuantity(doseValue)} $unit',
          scheduledTime: formatTimeOfDay(TimeOfDay.fromDateTime(takenAt)),
          dateKey: doseDateKey(takenAt),
          takenAt: takenAt,
          coinsAwarded: false,
          stockConsumed: consumed,
          status: 'taken',
          isAdHoc: true,
          adHocId: previousRecord.adHocId,
          reason: (cleanedReason == null || cleanedReason.isEmpty)
              ? null
              : cleanedReason,
          note:
              (cleanedNote == null || cleanedNote.isEmpty) ? null : cleanedNote,
          doseValue: doseValue,
          doseUnit: unit,
        );

        return true;
      }, reconcile: false);

  Future<bool> setDoseStatus(Medication medication, String scheduledTime,
          String dateKey, String status,
          {int? occurrenceUtc}) =>
      _commitDoseChange(() {
        if (!['skipped', 'missed'].contains(status)) return false;
        if (_legacyConflict(
            medication.id, dateKey, scheduledTime, occurrenceUtc)) {
          return false;
        }
        final identity =
            doseIdentity(medication.id, dateKey, scheduledTime, occurrenceUtc);
        final hasTakenRecord = history.any((record) =>
            record.identity == identity && record.status == 'taken');
        if (hasTakenRecord) return false;
        history.removeWhere((record) => record.identity == identity);
        history.add(DoseRecord(
          medicationId: medication.id,
          medicationName: medication.name,
          amount: medication.amount,
          scheduledTime: scheduledTime,
          dateKey: dateKey,
          occurrenceUtc: occurrenceUtc,
          status: status,
        ));
        history.sort((a, b) => b.dateKey.compareTo(a.dateKey));
        return true;
      });

  Future<bool> skipDose(
          Medication medication, String scheduledTime, String dateKey,
          {int? occurrenceUtc}) =>
      setDoseStatus(medication, scheduledTime, dateKey, 'skipped',
          occurrenceUtc: occurrenceUtc);

  Future<void> snoozeDose(
      Medication medication, String scheduledTime, String dateKey, int minutes,
      {int? occurrenceUtc}) async {
    if (![5, 10, 15, 30].contains(minutes)) return;
    final current = items.where((m) => m.id == medication.id).firstOrNull;
    final date = DateTime.tryParse(dateKey);
    if (current == null ||
        date == null ||
        !current.hasOccurrence(dateKey, scheduledTime, occurrenceUtc) ||
        recordFor(current, date, scheduledTime, occurrenceUtc: occurrenceUtc) !=
            null) {
      throw const SnoozeFailure(SnoozeFailureKind.notPending);
    }
    await NotificationService.scheduleSnooze(
        current, scheduledTime, dateKey, minutes,
        occurrenceUtc: occurrenceUtc);
  }

  ReminderMode defaultReminderMode = ReminderMode.miau;

  Future<void> setDefaultReminderMode(ReminderMode value) async {
    await _persistence.run(() async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('default_reminder_mode', value.name);
      defaultReminderMode = value;
    });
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
    final occurrenceUtc = data['occurrenceUtc'] as int?;
    if (!medication.hasOccurrence(dateKey, scheduledTime, occurrenceUtc)) {
      return;
    }
    if (response.actionId == 'miau_dose_taken') {
      await recordDose(
        medication,
        DateTime.now(),
        scheduledTime: scheduledTime,
        scheduledDateKey: dateKey,
        occurrenceUtc: occurrenceUtc,
      );
    } else if (response.actionId == 'miau_dose_skipped') {
      await skipDose(medication, scheduledTime, dateKey,
          occurrenceUtc: occurrenceUtc);
    } else if (response.actionId == 'miau_dose_missed') {
      await setDoseStatus(medication, scheduledTime, dateKey, 'missed',
          occurrenceUtc: occurrenceUtc);
    } else if (response.actionId == 'miau_dose_snooze') {
      await snoozeDose(medication, scheduledTime, dateKey, 15,
          occurrenceUtc: occurrenceUtc);
    }
  }

  Future<void> removeDoseRecord(DoseRecord record) async {
    await _commitDoseChange(() {
      final index = history.indexWhere((item) =>
          item.identity == record.identity && item.takenAt == record.takenAt);
      if (index < 0) return false;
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

      if (!removed.isAdHoc &&
          medication != null &&
          removed.dateKey == doseDateKey(DateTime.now())) {
        _refreshTakenToday(medication);
      }
      return true;
    }, reconcile: !record.isAdHoc);
  }

  Future<void> updateDoseTime(DoseRecord record, DateTime takenAt) async {
    if (record.isAdHoc) throw StateError('Use a edição de dose avulsa.');
    if (_doseWrite != null) await _doseWrite;
    final index = history.indexWhere((item) =>
        item.identity == record.identity && item.takenAt == record.takenAt);
    if (index < 0) return;
    final original = history[index];
    history[index] = DoseRecord(
      medicationId: original.medicationId,
      medicationName: original.medicationName,
      amount: original.amount,
      scheduledTime: original.scheduledTime,
      dateKey: original.dateKey,
      takenAt: takenAt,
      occurrenceUtc: original.occurrenceUtc,
      coinsAwarded: original.coinsAwarded,
      stockConsumed: original.stockConsumed,
      status: original.status,
    );
    await _save();
  }

  DoseRecord? recordFor(
      Medication medication, DateTime date, String scheduledTime,
      {int? occurrenceUtc}) {
    final key = doseIdentity(
        medication.id, doseDateKey(date), scheduledTime, occurrenceUtc);
    return history.where((record) => record.identity == key).firstOrNull;
  }

  Future<void> update(Medication medication) async {
    if (_doseWrite != null) await _doseWrite;
    final index = items.indexWhere((item) => item.id == medication.id);
    if (index < 0) return;
    items[index] = medication;
    _refreshTakenToday(medication);
    await _save();
    await reconcileAlarms(strict: true);
  }

  Future<bool> buyItem(String id, int price) async {
    if (_doseWrite != null) await _doseWrite;
    if (id == 'flower_crown') return false;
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
    if (_doseWrite != null) await _doseWrite;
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
    if (_doseWrite != null) await _doseWrite;
    if (id != 'default' && !ownedSkins.contains(id)) return;
    equippedSkin = id;
    await _save();
  }

  /// Equips an owned accessory, or removes it with `'default'`.
  Future<void> equipItem(String id) async {
    if (_doseWrite != null) await _doseWrite;
    if (id == 'flower_crown') return;
    if (id != 'default' && !ownedItems.contains(id)) return;
    equippedItem = id;
    await _save();
  }

  /// Brings the scheduled alarms in line with the current data. Failures are
  /// reported through [NotificationService.lastPlan] and, with [strict],
  /// rethrown so the screen that changed a medication can warn the user.
  Future<void> reconcileAlarms({bool strict = false}) async {
    try {
      await NotificationService.reconcile(items, history);
    } catch (_) {
      debugPrint('Falha ao atualizar os lembretes.');
      if (strict) rethrow;
    }
  }

  List<Medication> get lowStockItems =>
      items.where((item) => item.needsRestock).toList();

  Future<void> delete(Medication medication) async {
    if (_doseWrite != null) await _doseWrite;
    items.removeWhere((e) => e.id == medication.id);
    await _save();
    await reconcileAlarms();
  }

  /// `taken` means every dose expected today was taken; a day without
  /// expected doses (pause, other weekday, as-needed) is never "taken".
  void _refreshTakenToday(Medication medication, {DoseHistoryIndex? index}) {
    final now = DateTime.now();
    final today = doseDateKey(now);
    final slots = medication.slotsOn(now);
    final lookup = index ?? DoseHistoryIndex(history);
    final all = slots.isNotEmpty &&
        slots.every((slot) => lookup.isTaken(medication.id, today, slot.time,
            occurrenceUtc: slot.occurrenceUtc));
    medication.taken = all;
    medication.takenDate = all ? today : null;
  }

  /// Doses expected today, per each medication's schedule.
  List<({Medication medication, String time, int? occurrenceUtc})> dosesOn(
          DateTime day) =>
      [
        for (final medication in items)
          for (final slot in medication.slotsOn(day))
            (
              medication: medication,
              time: slot.time,
              occurrenceUtc: slot.occurrenceUtc
            ),
      ];

  /// Doses of the next [widgetDays] days for the widget, with the alarm IDs
  /// it must cancel when a dose is marked there.
  String widgetOccurrencesJson(DateTime now) {
    final days = <String, List<Map<String, Object?>>>{};
    for (var offset = 0; offset < widgetDays; offset++) {
      final day = DateTime(now.year, now.month, now.day + offset);
      final key = doseDateKey(day);
      final doses = dosesOn(day);
      final counts = <int, bool>{};
      final repeats = <int, bool>{};
      days[key] = [
        for (final dose in doses)
          {
            'medicationId': dose.medication.id,
            'time': dose.time,
            if (dose.occurrenceUtc != null) 'occurrenceUtc': dose.occurrenceUtc,
            'name': dose.medication.name,
            'amount': dose.medication.amount,
            'counts': counts.putIfAbsent(dose.medication.id,
                () => dose.medication.schedules.countsOn(day)),
            'cancelIds': [
              for (final stage in const [1, 6, 24])
                followUpAlarmId(dose.medication.id, dose.time, key, stage,
                    occurrenceUtc: dose.occurrenceUtc),
              snoozeAlarmId(dose.medication.id, dose.time, key,
                  occurrenceUtc: dose.occurrenceUtc),
              if (!repeats.putIfAbsent(dose.medication.id,
                  () => dose.medication.schedules.repeatsDailyFrom(day)))
                occurrenceAlarmId(dose.medication.id, key, dose.time,
                    occurrenceUtc: dose.occurrenceUtc),
            ],
          }
      ]..sort((a, b) => (a['time'] as String).compareTo(b['time'] as String));
    }
    return jsonEncode({
      'version': 1,
      'generatedAt': now.toIso8601String(),
      'zone': localAlarmLocation.name,
      'days': days,
    });
  }

  /// Next expected dose strictly after [now], looking up to a year ahead.
  ({Medication medication, DateTime day, String time})? nextOccurrence(
      DateTime now) {
    for (var offset = 0; offset <= 366; offset++) {
      final day = DateTime(now.year, now.month, now.day + offset);
      ({Medication medication, DateTime day, String time})? best;
      DateTime? bestInstant;
      for (final medication in items) {
        for (final slot in medication.slotsOn(day)) {
          final time = slot.time;
          final instant = scheduledInstant(day, time, slot.occurrenceUtc);
          if (!instant.isAfter(now)) continue;
          if (bestInstant == null || instant.isBefore(bestInstant)) {
            best = (medication: medication, day: day, time: time);
            bestInstant = instant;
          }
        }
      }
      if (best != null) return best;
    }
    return null;
  }

  /// Whether a record counts for adherence: only days the schedule in force
  /// expected doses. Records of deleted medications keep counting.
  bool countsForAdherence(DoseRecord record) {
    if (record.isAdHoc) return false;
    final medication =
        items.where((item) => item.id == record.medicationId).firstOrNull;
    if (medication == null) return true;
    return medication.schedules.countsOn(DateTime.parse(record.dateKey));
  }

  int get takenCount {
    final now = DateTime.now();
    final today = doseDateKey(now);
    final index = DoseHistoryIndex(history);
    return dosesOn(now)
        .where((dose) => index.isTaken(dose.medication.id, today, dose.time,
            occurrenceUtc: dose.occurrenceUtc))
        .length;
  }

  int get totalDoseCount => dosesOn(DateTime.now()).length;

  Map<String, dynamic> createBackupData() => {
        'format': 'miau-remedios-backup',
        // v4 adds independent ad-hoc identities; legacy v1/v2/v3 restore.
        'schemaVersion': HealthSnapshot.currentSchemaVersion,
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
    if (_doseWrite != null) await _doseWrite;
    if (data['format'] != 'miau-remedios-backup' ||
        !const [1, 2, 3, HealthSnapshot.currentSchemaVersion]
            .contains(data['schemaVersion']) ||
        data['medications'] is! List ||
        data['history'] is! List) {
      throw const FormatException(
          'Este arquivo não é um backup válido do Miau Remédios.');
    }
    final restoredItems = (data['medications'] as List)
        .map((entry) => Medication.fromJson(
            Map<String, dynamic>.from(entry as Map),
            strictSchedules: true))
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
    equippedItem = displayableAccessory(restoredEquippedItem, ownedItems);
    ownedSkins = restoredOwnedSkins;
    equippedSkin = displayableSkin(restoredEquippedSkin, ownedSkins);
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
    // Reconciliation keeps valid alarms and snoozes; it never cancels all.
    try {
      await NotificationService.reconcile(items, history);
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
