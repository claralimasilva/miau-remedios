import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pen_catalog.dart';
import 'pen_models.dart';

/// Diário de canetas, em armazenamento local e em chave própria
/// (`pen_diary_v1`): não toca nos medicamentos, histórico de doses, moedas
/// nem em qualquer outra preferência existente. Nunca é enviado a servidor.
class PenStore extends ChangeNotifier {
  PenStore({this.now = DateTime.now});

  static const storageKey = 'pen_diary_v1';
  static const schemaVersion = 1;

  final DateTime Function() now;
  final List<PenSetup> pens = [];
  final List<PenApplication> applications = [];
  final List<PenSymptom> symptoms = [];
  final List<BodyEntry> body = [];
  bool isLoaded = false;

  /// Verdadeiro quando havia dados gravados que não puderam ser lidos com
  /// segurança (JSON inválido, versão desconhecida ou registros parciais/
  /// corrompidos). Nesse caso o app não grava por cima: o conteúdo original
  /// fica preservado.
  bool loadFailed = false;

  /// Motivo resumido quando [loadFailed] é verdadeiro.
  String? loadErrorMessage;

  int _lastId = 0;
  Future<void> _writes = Future.value();

  int _newId() {
    final id = now().microsecondsSinceEpoch;
    _lastId = id > _lastId ? id : _lastId + 1;
    return _lastId;
  }

  Future<void>? _loading;
  bool get isLoading => _loading != null;

  Future<void> load() => _loading ??= _loadSafely().whenComplete(() {
        _loading = null;
        notifyListeners();
      });

  Future<void> _loadSafely() async {
    try {
      await _load();
    } catch (_) {
      loadFailed = true;
      isLoaded = true;
      loadErrorMessage =
          'Não foi possível acessar os dados das canetas. Nada foi apagado ou alterado; '
          'por segurança, edições ficam bloqueadas até a leitura funcionar.';
      notifyListeners();
    }
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    pens.clear();
    applications.clear();
    symptoms.clear();
    body.clear();
    loadFailed = false;
    loadErrorMessage = null;
    final raw = prefs.getString(storageKey);
    if (raw != null) {
      try {
        final data = jsonDecode(raw);
        if (data is! Map) throw const FormatException('formato');
        final version = data['version'];
        if (version is! int || version != schemaVersion) {
          loadFailed = true;
          loadErrorMessage =
              'Os dados salvos das canetas estão em uma versão desconhecida ou incompatível. '
              'Nada foi apagado ou alterado; por segurança, edições ficam bloqueadas.';
        } else {
          var partial = false;
          List<T> rows<T>(
            String key,
            T? Function(Object?) parse,
            int Function(T) idOf,
          ) {
            if (!data.containsKey(key) || data[key] == null) {
              partial = true;
              return const [];
            }
            final rawList = data[key];
            if (rawList is! List) {
              partial = true;
              return const [];
            }
            final seenIds = <int>{};
            final parsed = <T>[];
            for (final row in rawList) {
              final value = parse(row);
              if (value == null) {
                partial = true;
                continue;
              }
              final id = idOf(value);
              if (!seenIds.add(id)) {
                partial = true;
                continue;
              }
              parsed.add(value);
            }
            return parsed;
          }

          pens.addAll(rows('pens', PenSetup.fromJson, (e) => e.id));
          applications.addAll(
              rows('applications', PenApplication.fromJson, (e) => e.id));
          symptoms.addAll(rows('symptoms', PenSymptom.fromJson, (e) => e.id));
          body.addAll(rows('body', BodyEntry.fromJson, (e) => e.id));
          for (final id in [
            ...pens.map((e) => e.id),
            ...applications.map((e) => e.id),
            ...symptoms.map((e) => e.id),
            ...body.map((e) => e.id),
          ]) {
            if (id > _lastId) _lastId = id;
          }
          if (partial) {
            loadFailed = true;
            loadErrorMessage =
                'Alguns dados salvos das canetas estão incompletos ou corrompidos. '
                'Os registros válidos aparecem apenas para leitura; nada foi sobrescrito e edições ficam bloqueadas.';
            debugPrint(
                'Diário de canetas parcialmente ilegível; dados originais preservados.');
          }
        }
      } catch (_) {
        pens.clear();
        applications.clear();
        symptoms.clear();
        body.clear();
        loadFailed = true;
        loadErrorMessage =
            'Não foi possível ler os dados salvos das canetas. Nada foi apagado ou alterado; '
            'por segurança, novos registros ficam bloqueados até a leitura funcionar.';
        debugPrint('Diário de canetas ilegível; dados originais preservados.');
      }
    }
    _sort();
    isLoaded = true;
    notifyListeners();
  }

  void _sort() {
    applications.sort((a, b) => b.at.compareTo(a.at));
    symptoms.sort((a, b) => b.at.compareTo(a.at));
    body.sort((a, b) => b.date.compareTo(a.date));
  }

  /// Não deixa alterar nem sobrescrever dados salvos que não foram lidos.
  void _ensureWritable() {
    if (!isLoaded || isLoading || loadFailed) {
      throw StateError(loadErrorMessage ??
          'Os dados salvos das canetas não puderam ser lidos. Nada foi alterado.');
    }
  }

  String _encodePayload() => jsonEncode({
        'version': schemaVersion,
        'pens': pens.map((e) => e.toJson()).toList(),
        'applications': applications.map((e) => e.toJson()).toList(),
        'symptoms': symptoms.map((e) => e.toJson()).toList(),
        'body': body.map((e) => e.toJson()).toList(),
      });

  Future<void> _saveNow() async {
    final payload = _encodePayload();
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setString(storageKey, payload)) {
      throw StateError('Não foi possível salvar os dados das canetas.');
    }
  }

  /// Executa a alteração de forma serializada e só atualiza a interface
  /// depois que a gravação local for confirmada. Em falha, restaura o estado
  /// anterior em memória.
  Future<T> _runWrite<T>(T Function() mutate, {bool notify = true}) {
    final completer = Completer<T>();
    _writes = _writes.catchError((_) {}).then((_) async {
      final prevPens = [for (final p in pens) p.copy()];
      final prevApps = List<PenApplication>.of(applications);
      final prevSymptoms = List<PenSymptom>.of(symptoms);
      final prevBody = List<BodyEntry>.of(body);
      final prevLastId = _lastId;
      try {
        _ensureWritable();
        final result = mutate();
        _sort();
        await _saveNow();
        if (notify) notifyListeners();
        completer.complete(result);
      } catch (e, st) {
        pens
          ..clear()
          ..addAll(prevPens);
        applications
          ..clear()
          ..addAll(prevApps);
        symptoms
          ..clear()
          ..addAll(prevSymptoms);
        body
          ..clear()
          ..addAll(prevBody);
        _lastId = prevLastId;
        completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  PenSetup? penById(int id) => pens.where((p) => p.id == id).firstOrNull;

  Future<PenSetup> addPen({
    String? catalogProductId,
    String? catalogPresentationId,
    String customName = '',
    String customIngredient = '',
    String customPresentation = '',
  }) {
    return _runWrite(() {
      final hasCatalogRef =
          catalogProductId != null || catalogPresentationId != null;
      if (hasCatalogRef) {
        final selection =
            findPenSelection(catalogProductId, catalogPresentationId);
        if (selection == null) {
          throw ArgumentError('Apresentação do catálogo não encontrada.');
        }
        if (!selection.product.canSelectPresentation(selection.presentation)) {
          throw ArgumentError(
              'Esta apresentação não está verificada para cadastro pelo catálogo. Use o cadastro personalizado.');
        }
      }
      final pen = PenSetup(
        id: _newId(),
        catalogProductId: catalogProductId,
        catalogPresentationId: catalogPresentationId,
        customName: customName.trim(),
        customIngredient: customIngredient.trim(),
        customPresentation: customPresentation.trim(),
      );
      if (pen.name.trim().isEmpty) {
        throw ArgumentError('Informe o nome da caneta.');
      }
      pens.add(pen);
      return pen;
    });
  }

  Future<void> setStock(int penId, double? stock, StockUnit unit) {
    return _runWrite(() {
      final pen = penById(penId);
      if (pen == null) {
        throw ArgumentError('Caneta não encontrada.');
      }
      if (stock != null && (stock < 0 || !stock.isFinite)) {
        throw ArgumentError('O estoque não pode ser negativo.');
      }
      if (unit == StockUnit.applications &&
          stock != null &&
          stock != stock.roundToDouble()) {
        throw ArgumentError(
            'Para aplicações, informe um número inteiro (sem fração).');
      }
      pen.stock = stock;
      pen.stockUnit = unit;
    });
  }

  /// Exclui a caneta e seus registros de aplicação. Sintomas e medidas são da
  /// pessoa, não da caneta, e permanecem.
  Future<void> removePen(int penId) {
    return _runWrite(() {
      pens.removeWhere((p) => p.id == penId);
      applications.removeWhere((a) => a.penId == penId);
    });
  }

  Future<PenApplication> addApplication({
    required int penId,
    required DateTime at,
    required double doseAmount,
    required String doseUnit,
    required InjectionSite site,
    String note = '',
  }) {
    return _runWrite(() {
      final pen = penById(penId);
      if (pen == null) throw ArgumentError('Caneta não encontrada.');
      if (!doseAmount.isFinite || doseAmount <= 0) {
        throw ArgumentError('Informe a dose prescrita.');
      }
      if (doseUnit.trim().isEmpty) {
        throw ArgumentError('Informe a unidade da dose.');
      }
      if (at.isAfter(now())) {
        throw ArgumentError('A aplicação não pode estar no futuro.');
      }
      var deducted = 0.0;
      StockUnit? deductedUnit;
      if (pen.stockUnit == StockUnit.applications &&
          pen.stock != null &&
          pen.stock! >= 1) {
        deducted = 1;
        deductedUnit = StockUnit.applications;
        pen.stock = pen.stock! - 1;
      }
      final application = PenApplication(
        id: _newId(),
        penId: penId,
        at: at,
        doseAmount: doseAmount,
        doseUnit: doseUnit.trim(),
        site: site,
        note: note.trim(),
        stockDeducted: deducted,
        stockDeductedUnit: deductedUnit,
      );
      applications.add(application);
      return application;
    });
  }

  Future<void> removeApplication(int id) {
    return _runWrite(() {
      final index = applications.indexWhere((a) => a.id == id);
      if (index < 0) return;
      final removed = applications.removeAt(index);
      final pen = penById(removed.penId);
      if (removed.canRestoreStockFor(pen)) {
        pen!.stock = pen.stock! + removed.stockDeducted;
      }
    });
  }

  Future<PenSymptom> addSymptom({
    required DateTime at,
    required String name,
    required int intensity,
    String note = '',
  }) {
    return _runWrite(() {
      if (name.trim().isEmpty) throw ArgumentError('Informe o sintoma.');
      if (intensity < 1 || intensity > 5) {
        throw ArgumentError('Escolha a intensidade.');
      }
      if (at.isAfter(now())) {
        throw ArgumentError('O sintoma não pode estar no futuro.');
      }
      final symptom = PenSymptom(
          id: _newId(),
          at: at,
          name: name.trim(),
          intensity: intensity,
          note: note.trim());
      symptoms.add(symptom);
      return symptom;
    });
  }

  Future<void> removeSymptom(int id) {
    return _runWrite(() {
      symptoms.removeWhere((s) => s.id == id);
    });
  }

  Future<BodyEntry> addBody({
    required DateTime date,
    double? weightKg,
    double? waistCm,
    double? hipCm,
    double? abdomenCm,
    double? armCm,
    double? thighCm,
  }) {
    return _runWrite(() {
      void check(double? v, double lo, double hi, String label) {
        if (v != null && !(v >= lo && v <= hi)) {
          throw ArgumentError('$label fora do intervalo possível.');
        }
      }

      check(weightKg, BodyEntry.minWeightKg, BodyEntry.maxWeightKg, 'Peso');
      for (final (v, label) in [
        (waistCm, 'Cintura'),
        (hipCm, 'Quadril'),
        (abdomenCm, 'Abdômen'),
        (armCm, 'Braço'),
        (thighCm, 'Coxa'),
      ]) {
        check(v, BodyEntry.minCm, BodyEntry.maxCm, label);
      }
      if (date.isAfter(now())) {
        throw ArgumentError('A data não pode estar no futuro.');
      }
      final entry = BodyEntry(
        id: _newId(),
        date: date,
        weightKg: weightKg,
        waistCm: waistCm,
        hipCm: hipCm,
        abdomenCm: abdomenCm,
        armCm: armCm,
        thighCm: thighCm,
      );
      if (entry.isEmpty) throw ArgumentError('Informe o peso ou uma medida.');
      body.add(entry);
      return entry;
    });
  }

  Future<void> removeBody(int id) {
    return _runWrite(() {
      body.removeWhere((b) => b.id == id);
    });
  }

  /// Estoque abaixo de um limiar informado pela pessoa não existe: o app só
  /// avisa quando o estoque informado chegou a zero.
  List<PenSetup> get outOfStock =>
      pens.where((p) => p.stock != null && p.stock! <= 0).toList();
}

final penStore = PenStore();
