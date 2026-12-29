/// Registros do diário de canetas. Todos os valores são informados pela
/// pessoa; o app não calcula, sugere ou ajusta doses.
library;

import 'pen_catalog.dart';

enum InjectionSite {
  abdomen('Abdômen'),
  thighLeft('Coxa esquerda'),
  thighRight('Coxa direita'),
  armLeft('Braço esquerdo'),
  armRight('Braço direito'),
  other('Outro local');

  const InjectionSite(this.label);
  final String label;

  static InjectionSite? fromName(Object? name) {
    for (final site in values) {
      if (site.name == name) return site;
    }
    return null;
  }
}

/// Sintomas mais comuns para toque rápido; a pessoa pode digitar outro.
const symptomSuggestions = <String>[
  'Náusea',
  'Vômito',
  'Diarreia',
  'Constipação',
  'Refluxo',
  'Dor abdominal',
  'Cansaço',
  'Dor de cabeça',
  'Tontura',
  'Reação no local da aplicação',
];

const intensityLabels = <int, String>{
  1: 'Muito leve',
  2: 'Leve',
  3: 'Moderada',
  4: 'Forte',
  5: 'Muito forte',
};

/// Unidade de estoque informada pela pessoa.
enum StockUnit {
  pens('caneta(s)'),
  applications('aplicação(ões)');

  const StockUnit(this.label);
  final String label;

  static StockUnit? fromName(Object? name) {
    for (final unit in values) {
      if (unit.name == name) return unit;
    }
    return null;
  }
}

/// Formata quantidade de estoque sem arredondar valores fracionários.
String formatStockNumber(double value) {
  if (value == value.roundToDouble()) return value.toStringAsFixed(0);
  final text = value.toStringAsFixed(6).replaceFirst(RegExp(r'0+$'), '');
  return text.replaceFirst(RegExp(r'\.$'), '').replaceAll('.', ',');
}

double? _num(Object? v) => v is num && v.isFinite ? v.toDouble() : null;

DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v) : null;

String? _optionalString(Map raw, String key) {
  if (!raw.containsKey(key) || raw[key] == null) return '';
  return raw[key] is String ? raw[key] as String : null;
}

/// A caneta em uso pela pessoa: uma apresentação do catálogo ou cadastro
/// personalizado. O vínculo com o catálogo só vale com IDs coerentes.
class PenSetup {
  PenSetup({
    required this.id,
    this.catalogProductId,
    this.catalogPresentationId,
    this.customName = '',
    this.customIngredient = '',
    this.customPresentation = '',
    this.stock,
    this.stockUnit = StockUnit.pens,
  });

  final int id;
  final String? catalogProductId;
  final String? catalogPresentationId;
  final String customName;
  final String customIngredient;
  final String customPresentation;

  /// Quantidade informada pela pessoa; nunca calculada pelo app, exceto a
  /// baixa de 1 por aplicação quando a unidade é "aplicações".
  double? stock;
  StockUnit stockUnit;

  PenCatalogSelection? get selection =>
      findPenSelection(catalogProductId, catalogPresentationId);

  bool get isCustom => selection == null;

  String get name => selection?.product.commercialName ?? customName;

  String get ingredient =>
      selection?.product.activeIngredient ?? customIngredient;

  String get presentation =>
      selection?.presentation.label ?? customPresentation;

  PenPk? get pk => selection?.product.pk;

  PenSetup copy() => PenSetup(
        id: id,
        catalogProductId: catalogProductId,
        catalogPresentationId: catalogPresentationId,
        customName: customName,
        customIngredient: customIngredient,
        customPresentation: customPresentation,
        stock: stock,
        stockUnit: stockUnit,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        if (catalogProductId != null) 'catalogProductId': catalogProductId,
        if (catalogPresentationId != null)
          'catalogPresentationId': catalogPresentationId,
        // O nome personalizado fica gravado mesmo com vínculo: se o catálogo
        // mudar, a caneta continua identificável.
        'customName': customName,
        'customIngredient': customIngredient,
        'customPresentation': customPresentation,
        if (stock != null) 'stock': stock,
        'stockUnit': stockUnit.name,
      };

  static PenSetup? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    if (id is! int) return null;
    final customName = _optionalString(raw, 'customName');
    final customIngredient = _optionalString(raw, 'customIngredient');
    final customPresentation = _optionalString(raw, 'customPresentation');
    if (customName == null ||
        customIngredient == null ||
        customPresentation == null) {
      return null;
    }
    if (raw.containsKey('catalogProductId') &&
        raw['catalogProductId'] != null &&
        raw['catalogProductId'] is! String) {
      return null;
    }
    if (raw.containsKey('catalogPresentationId') &&
        raw['catalogPresentationId'] != null &&
        raw['catalogPresentationId'] is! String) {
      return null;
    }
    StockUnit stockUnit = StockUnit.pens;
    if (raw.containsKey('stockUnit') && raw['stockUnit'] != null) {
      final parsedUnit = StockUnit.fromName(raw['stockUnit']);
      if (parsedUnit == null) return null;
      stockUnit = parsedUnit;
    }
    double? stock;
    if (raw.containsKey('stock') && raw['stock'] != null) {
      final parsedStock = _num(raw['stock']);
      if (parsedStock == null || parsedStock < 0) return null;
      if (stockUnit == StockUnit.applications &&
          parsedStock != parsedStock.roundToDouble()) {
        return null;
      }
      stock = parsedStock;
    }
    return PenSetup(
      id: id,
      catalogProductId: raw['catalogProductId'] as String?,
      catalogPresentationId: raw['catalogPresentationId'] as String?,
      customName: customName,
      customIngredient: customIngredient,
      customPresentation: customPresentation,
      stock: stock,
      stockUnit: stockUnit,
    );
  }
}

/// Aplicação efetivamente realizada, com a dose prescrita informada.
class PenApplication {
  PenApplication({
    required this.id,
    required this.penId,
    required this.at,
    required this.doseAmount,
    required this.doseUnit,
    required this.site,
    this.note = '',
    this.stockDeducted = 0,
    this.stockDeductedUnit,
  });

  final int id;
  final int penId;
  final DateTime at;

  /// Dose prescrita, como informada pela pessoa.
  final double doseAmount;
  final String doseUnit;
  final InjectionSite site;
  final String note;

  /// Baixa de estoque feita ao registrar, para desfazer ao excluir apenas se
  /// a unidade de estoque ainda for a mesma.
  final double stockDeducted;
  final StockUnit? stockDeductedUnit;

  bool canRestoreStockFor(PenSetup? pen) =>
      pen != null &&
      stockDeducted > 0 &&
      stockDeductedUnit != null &&
      pen.stockUnit == stockDeductedUnit &&
      pen.stock != null;

  String get doseLabel {
    final n = doseAmount == doseAmount.roundToDouble()
        ? doseAmount.toStringAsFixed(0)
        : doseAmount.toString().replaceAll('.', ',');
    return '$n $doseUnit';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'penId': penId,
        'at': at.toIso8601String(),
        'doseAmount': doseAmount,
        'doseUnit': doseUnit,
        'site': site.name,
        'note': note,
        if (stockDeducted != 0) 'stockDeducted': stockDeducted,
        if (stockDeducted != 0 && stockDeductedUnit != null)
          'stockDeductedUnit': stockDeductedUnit!.name,
      };

  static PenApplication? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'], penId = raw['penId'];
    final at = _date(raw['at']);
    final amount = _num(raw['doseAmount']);
    final site = InjectionSite.fromName(raw['site']);
    final unit = raw['doseUnit'];
    final note = _optionalString(raw, 'note');
    if (id is! int ||
        penId is! int ||
        at == null ||
        amount == null ||
        amount <= 0 ||
        site == null ||
        unit is! String ||
        unit.trim().isEmpty ||
        note == null) {
      return null;
    }
    double stockDeducted = 0;
    if (raw.containsKey('stockDeducted') && raw['stockDeducted'] != null) {
      final parsed = _num(raw['stockDeducted']);
      if (parsed == null || parsed < 0) return null;
      stockDeducted = parsed;
    }
    StockUnit? stockDeductedUnit;
    if (raw.containsKey('stockDeductedUnit') &&
        raw['stockDeductedUnit'] != null) {
      stockDeductedUnit = StockUnit.fromName(raw['stockDeductedUnit']);
      if (stockDeductedUnit == null) return null;
    } else if (stockDeducted > 0) {
      // Compatibilidade com registros v1 antigos, quando só aplicações eram baixadas.
      stockDeductedUnit = StockUnit.applications;
    }
    return PenApplication(
      id: id,
      penId: penId,
      at: at,
      doseAmount: amount,
      doseUnit: unit,
      site: site,
      note: note,
      stockDeducted: stockDeducted,
      stockDeductedUnit: stockDeducted > 0 ? stockDeductedUnit : null,
    );
  }
}

class PenSymptom {
  PenSymptom({
    required this.id,
    required this.at,
    required this.name,
    required this.intensity,
    this.note = '',
  });

  final int id;
  final DateTime at;
  final String name;

  /// 1 (muito leve) a 5 (muito forte).
  final int intensity;
  final String note;

  Map<String, dynamic> toJson() => {
        'id': id,
        'at': at.toIso8601String(),
        'name': name,
        'intensity': intensity,
        'note': note,
      };

  static PenSymptom? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'], intensity = raw['intensity'];
    final at = _date(raw['at']);
    final name = raw['name'];
    final note = _optionalString(raw, 'note');
    if (id is! int ||
        at == null ||
        name is! String ||
        name.trim().isEmpty ||
        intensity is! int ||
        intensity < 1 ||
        intensity > 5 ||
        note == null) {
      return null;
    }
    return PenSymptom(
      id: id,
      at: at,
      name: name,
      intensity: intensity,
      note: note,
    );
  }
}

/// Peso e medidas de um dia. Qualquer campo pode ficar vazio.
class BodyEntry {
  BodyEntry({
    required this.id,
    required this.date,
    this.weightKg,
    this.waistCm,
    this.hipCm,
    this.abdomenCm,
    this.armCm,
    this.thighCm,
  });

  final int id;
  final DateTime date;
  final double? weightKg;
  final double? waistCm;
  final double? hipCm;
  final double? abdomenCm;
  final double? armCm;
  final double? thighCm;

  static const minWeightKg = 20.0, maxWeightKg = 400.0;
  static const minCm = 10.0, maxCm = 300.0;

  bool get isEmpty =>
      weightKg == null &&
      waistCm == null &&
      hipCm == null &&
      abdomenCm == null &&
      armCm == null &&
      thighCm == null;

  Map<String, dynamic> toJson() => {
        'id': id,
        'date': date.toIso8601String(),
        if (weightKg != null) 'weightKg': weightKg,
        if (waistCm != null) 'waistCm': waistCm,
        if (hipCm != null) 'hipCm': hipCm,
        if (abdomenCm != null) 'abdomenCm': abdomenCm,
        if (armCm != null) 'armCm': armCm,
        if (thighCm != null) 'thighCm': thighCm,
      };

  static BodyEntry? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final date = _date(raw['date']);
    if (id is! int || date == null) return null;
    (bool ok, double? value) ranged(String key, double lo, double hi) {
      if (!raw.containsKey(key) || raw[key] == null) return (true, null);
      final v = _num(raw[key]);
      if (v == null || v < lo || v > hi) return (false, null);
      return (true, v);
    }

    final weight = ranged('weightKg', minWeightKg, maxWeightKg);
    final waist = ranged('waistCm', minCm, maxCm);
    final hip = ranged('hipCm', minCm, maxCm);
    final abdomen = ranged('abdomenCm', minCm, maxCm);
    final arm = ranged('armCm', minCm, maxCm);
    final thigh = ranged('thighCm', minCm, maxCm);
    if (!weight.$1 ||
        !waist.$1 ||
        !hip.$1 ||
        !abdomen.$1 ||
        !arm.$1 ||
        !thigh.$1) {
      return null;
    }

    final entry = BodyEntry(
      id: id,
      date: date,
      weightKg: weight.$2,
      waistCm: waist.$2,
      hipCm: hip.$2,
      abdomenCm: abdomen.$2,
      armCm: arm.$2,
      thighCm: thigh.$2,
    );
    return entry.isEmpty ? null : entry;
  }
}
