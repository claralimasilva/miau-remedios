import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  /// Verdadeiro quando havia dados gravados que não foi possível ler. Nesse
  /// caso o app não grava por cima: o conteúdo original fica preservado.
  bool loadFailed = false;

  int _lastId = 0;
  Future<void> _writes = Future.value();

  int _newId() {
    final id = now().microsecondsSinceEpoch;
    _lastId = id > _lastId ? id : _lastId + 1;
    return _lastId;
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    pens.clear();
    applications.clear();
    symptoms.clear();
    body.clear();
    loadFailed = false;
    final raw = prefs.getString(storageKey);
    if (raw != null) {
      try {
        final data = jsonDecode(raw);
        if (data is! Map) throw const FormatException('formato');
        List<T> rows<T>(String key, T? Function(Object?) parse) => [
              for (final row in (data[key] is List ? data[key] as List : []))
                if (parse(row) case final T value) value,
            ];
        pens.addAll(rows('pens', PenSetup.fromJson));
        applications.addAll(rows('applications', PenApplication.fromJson));
        symptoms.addAll(rows('symptoms', PenSymptom.fromJson));
        body.addAll(rows('body', BodyEntry.fromJson));
        for (final id in [
          ...pens.map((e) => e.id),
          ...applications.map((e) => e.id),
          ...symptoms.map((e) => e.id),
          ...body.map((e) => e.id),
        ]) {
          if (id > _lastId) _lastId = id;
        }
      } catch (_) {
        pens.clear();
        applications.clear();
        symptoms.clear();
        body.clear();
        loadFailed = true;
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
    if (loadFailed) {
      throw StateError(
          'Os dados salvos das canetas não puderam ser lidos. Nada foi alterado.');
    }
  }

  Future<void> _save() {
    final payload = jsonEncode({
      'version': schemaVersion,
      'pens': pens.map((e) => e.toJson()).toList(),
      'applications': applications.map((e) => e.toJson()).toList(),
      'symptoms': symptoms.map((e) => e.toJson()).toList(),
      'body': body.map((e) => e.toJson()).toList(),
    });
    _writes = _writes.catchError((_) {}).then((_) async {
      final prefs = await SharedPreferences.getInstance();
      if (!await prefs.setString(storageKey, payload)) {
        throw StateError('Não foi possível salvar os dados das canetas.');
      }
    });
    return _writes;
  }

  Future<void> _commit() async {
    _sort();
    notifyListeners();
    await _save();
  }

  PenSetup? penById(int id) => pens.where((p) => p.id == id).firstOrNull;

  Future<PenSetup> addPen({
    String? catalogProductId,
    String? catalogPresentationId,
    String customName = '',
    String customIngredient = '',
    String customPresentation = '',
  }) async {
    _ensureWritable();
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
    await _commit();
    return pen;
  }

  Future<void> setStock(int penId, double? stock, StockUnit unit) async {
    _ensureWritable();
    final pen = penById(penId);
    if (pen == null) return;
    if (stock != null && (stock < 0 || !stock.isFinite)) {
      throw ArgumentError('O estoque não pode ser negativo.');
    }
    pen.stock = stock;
    pen.stockUnit = unit;
    await _commit();
  }

  /// Exclui a caneta e seus registros de aplicação. Sintomas e medidas são da
  /// pessoa, não da caneta, e permanecem.
  Future<void> removePen(int penId) async {
    _ensureWritable();
    pens.removeWhere((p) => p.id == penId);
    applications.removeWhere((a) => a.penId == penId);
    await _commit();
  }

  Future<PenApplication> addApplication({
    required int penId,
    required DateTime at,
    required double doseAmount,
    required String doseUnit,
    required InjectionSite site,
    String note = '',
  }) async {
    _ensureWritable();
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
    if (pen.stockUnit == StockUnit.applications &&
        pen.stock != null &&
        pen.stock! > 0) {
      deducted = 1;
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
    );
    applications.add(application);
    await _commit();
    return application;
  }

  Future<void> removeApplication(int id) async {
    _ensureWritable();
    final index = applications.indexWhere((a) => a.id == id);
    if (index < 0) return;
    final removed = applications.removeAt(index);
    final pen = penById(removed.penId);
    if (pen != null && removed.stockDeducted > 0 && pen.stock != null) {
      pen.stock = pen.stock! + removed.stockDeducted;
    }
    await _commit();
  }

  Future<PenSymptom> addSymptom({
    required DateTime at,
    required String name,
    required int intensity,
    String note = '',
  }) async {
    _ensureWritable();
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
    await _commit();
    return symptom;
  }

  Future<void> removeSymptom(int id) async {
    _ensureWritable();
    symptoms.removeWhere((s) => s.id == id);
    await _commit();
  }

  Future<BodyEntry> addBody({
    required DateTime date,
    double? weightKg,
    double? waistCm,
    double? hipCm,
    double? abdomenCm,
    double? armCm,
    double? thighCm,
  }) async {
    _ensureWritable();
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
    await _commit();
    return entry;
  }

  Future<void> removeBody(int id) async {
    _ensureWritable();
    body.removeWhere((b) => b.id == id);
    await _commit();
  }

  /// Estoque abaixo de um limiar informado pela pessoa não existe: o app só
  /// avisa quando o estoque informado chegou a zero.
  List<PenSetup> get outOfStock =>
      pens.where((p) => p.stock != null && p.stock! <= 0).toList();
}

final penStore = PenStore();
