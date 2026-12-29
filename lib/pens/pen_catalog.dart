/// Catálogo offline de canetas injetáveis (semaglutida, liraglutida e
/// tirzepatida) registradas na Anvisa. Os dados vêm de
/// `pen_catalog_data.dart`, gerado por `scripts/gerar_catalogo_canetas.py`.
///
/// Não contém posologia, escalonamento nem equivalência entre canetas.
/// A indicação só é tratada como confirmada quando uma bula do fabricante foi
/// lida; reportagens que citam a Anvisa ficam sinalizadas "a confirmar".
/// Nada é inferido pelo princípio ativo.
library;

part 'pen_catalog_data.dart';

/// Data em que registros e apresentações foram consultados.
const penCatalogConsultedOn = '25/12/2026';

const penCatalogConsultedIso = '2026-12-25';

const penCmedSourceUrl =
    'https://www.gov.br/anvisa/pt-br/assuntos/medicamentos/cmed/precos';
const penAnvisaDataUrl =
    'https://dados.anvisa.gov.br/dados/DADOS_ABERTOS_MEDICAMENTOS.csv';
const penRegistrySearchUrl =
    'https://www.gov.br/anvisa/pt-br/sistemas/consulta-a-registro-de-medicamentos';
const penBularioUrl = 'https://consultas.anvisa.gov.br/#/bulario/';

/// Apenas pares de IDs de produto/apresentação com evidência individual
/// documentada da bula oficial, conforme a correspondência comercial
/// registrada em docs/canetas.md. Não é um código CMED impresso na bula.
/// Registro CMED sozinho, bula de outro volume e link genérico não bastam.
const _verifiedPresentationIds = <String, Set<String>>{
  'mounjaro-112600202': {
    'p1126002020020',
    'p1126002020047',
    'p1126002020063',
    'p1126002020081',
    'p1126002020101',
    'p1126002020128',
  },
  'saxenda-117660032': {'p1176600320024'},
  'wegovy-117660039': {
    'p1176600390022',
    'p1176600390049',
    'p1176600390065',
    'p1176600390081',
    'p1176600390103',
  },
};

// Identidade comercial da apresentação, não uma dose recomendada. A
// concentração e a embalagem também precisam corresponder à CMED existente.
const _mounjaroSingleUse = <String, (String, String)>{
  'p1126002020020': ('2,5', '5'),
  'p1126002020047': ('5', '10'),
  'p1126002020063': ('7,5', '15'),
  'p1126002020081': ('10', '20'),
  'p1126002020101': ('12,5', '25'),
  'p1126002020128': ('15', '30'),
};

enum PenIndication { weightControl, type2Diabetes }

/// Qualidade da fonte da indicação.
enum PenEvidence {
  /// Bula profissional do fabricante lida (texto da seção Indicações).
  leaflet,

  /// Reportagem que cita a Anvisa; confirmar no Bulário.
  press,

  /// Nenhuma fonte consultada informa a indicação.
  none,
}

enum PenGroup {
  /// Controle de peso confirmado em bula lida.
  weightConfirmed,

  /// Controle de peso informado por reportagem: a confirmar no Bulário.
  weightReported,

  /// Diabetes tipo 2 identificado na bula lida.
  diabetesOnly,

  /// Diabetes tipo 2 informado pela imprensa, sem bula conferida.
  diabetesReported,

  /// Registrada, mas sem indicação identificada.
  unclassified,
}

extension PenGroupText on PenGroup {
  String get title => switch (this) {
        PenGroup.weightConfirmed => 'Controle de peso (bula lida)',
        PenGroup.weightReported => 'Controle de peso (a confirmar)',
        PenGroup.diabetesOnly => 'Diabetes tipo 2 (bula lida)',
        PenGroup.diabetesReported => 'Diabetes tipo 2 (a confirmar)',
        PenGroup.unclassified => 'Indicação não identificada',
      };

  String get explanation => switch (this) {
        PenGroup.weightConfirmed =>
          'A bula profissional do fabricante foi lida e cita controle de peso.',
        PenGroup.weightReported =>
          'A imprensa informa controle de peso; não foi confirmado em bula. Consulte o Bulário.',
        PenGroup.diabetesOnly =>
          'A bula profissional lida cita diabetes tipo 2, sem confirmação de controle de peso nesta classificação.',
        PenGroup.diabetesReported =>
          'A imprensa informa diabetes tipo 2; não foi confirmado em bula. Consulte o Bulário.',
        PenGroup.unclassified =>
          'A indicação não está confirmada nas fontes consultadas. Consulte o Bulário.',
      };
}

/// Parâmetros farmacocinéticos transcritos da bula profissional.
class PenPk {
  const PenPk({
    required this.halfLifeHours,
    required this.bioavailabilityPercent,
    required this.quote,
    this.tmaxMinHours,
    this.tmaxMaxHours,
  });

  final double halfLifeHours;
  final double? tmaxMinHours;
  final double? tmaxMaxHours;
  final double bioavailabilityPercent;

  /// Trecho (parafraseado fielmente) e seção da bula.
  final String quote;

  /// A curva só existe com meia-vida, biodisponibilidade e tempo até o pico
  /// finitos e dentro de limites válidos.
  bool get supportsCurve =>
      halfLifeHours.isFinite &&
      halfLifeHours > 0 &&
      bioavailabilityPercent.isFinite &&
      bioavailabilityPercent > 0 &&
      bioavailabilityPercent <= 100 &&
      tmaxMinHours != null &&
      tmaxMaxHours != null &&
      tmaxMinHours!.isFinite &&
      tmaxMaxHours!.isFinite &&
      tmaxMinHours! > 0 &&
      tmaxMaxHours! >= tmaxMinHours!;
}

class PenPresentation {
  const PenPresentation({
    required this.id,
    required this.registrationCode,
    required this.concentration,
    required this.cmedDescription,
  });

  /// Identificador estável: "p" + código de registro da apresentação (13 dígitos).
  final String id;

  /// Código de registro da apresentação (lista CMED).
  final String registrationCode;
  final String concentration;

  /// Texto da lista CMED, com as abreviações oficiais.
  final String cmedDescription;

  /// Quantidade declarada na bula por caneta de uso único, exclusivamente
  /// para os seis códigos cuja embalagem foi conferida individualmente.
  String? get mounjaroStrength {
    final pair = _mounjaroSingleUse[id];
    if (pair == null ||
        registrationCode != id.substring(1) ||
        concentration != '${pair.$2} mg/mL' ||
        cmedDescription !=
            '${pair.$2} MG/ML SOL INJ SC CT 4 SER PREENC VD TRANS X 0,5 ML + 4 CAN APLIC') {
      return null;
    }
    return pair.$1;
  }

  String get displayTitle => mounjaroStrength == null
      ? (concentration.isEmpty ? cmedDescription : concentration)
      : '$mounjaroStrength mg por caneta (0,5 mL)';

  /// Conserva a concentração e distingue a quantidade por caneta.
  String get label => mounjaroStrength == null
      ? cmedDescription
      : '$displayTitle · Concentração: $concentration · 4 canetas';
}

class PenProduct {
  const PenProduct({
    required this.id,
    required this.commercialName,
    required this.activeIngredient,
    required this.holder,
    required this.category,
    required this.registrationNumber,
    required this.registrationFinalized,
    required this.registrationValidUntil,
    required this.indications,
    required this.evidence,
    required this.indicationSourceUrl,
    required this.indicationSourceLabel,
    required this.presentations,
    this.leafletUrl,
    this.note,
    this.pk,
  });

  final String id;
  final String commercialName;
  final String activeIngredient;
  final String holder;
  final String category;

  /// Número de registro (formato 1.XXXX.XXXX).
  final String registrationNumber;
  final String registrationFinalized;
  final String registrationValidUntil;
  final Set<PenIndication> indications;
  final PenEvidence evidence;
  final String indicationSourceUrl;
  final String indicationSourceLabel;
  final String? leafletUrl;
  final String? note;
  final PenPk? pk;
  final List<PenPresentation> presentations;

  bool get hasWeightIndication =>
      indications.contains(PenIndication.weightControl);
  bool get hasDiabetesIndication =>
      indications.contains(PenIndication.type2Diabetes);

  /// Evidência da indicação por produto, não da apresentação individual.
  bool get hasVerifiedIndication {
    final uri = Uri.tryParse(leafletUrl ?? '');
    return evidence == PenEvidence.leaflet &&
        uri != null &&
        uri.scheme == 'https' &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty;
  }

  /// Gate de novos cadastros: exige o par exato e a apresentação do produto.
  bool canSelectPresentation(PenPresentation presentation) =>
      hasVerifiedIndication &&
      presentations.contains(presentation) &&
      (_verifiedPresentationIds[id]?.contains(presentation.id) ?? false) &&
      (id != 'mounjaro-112600202' || presentation.mounjaroStrength != null);

  bool get isSelectable => presentations.any(canSelectPresentation);

  PenGroup get group {
    if (indications.isEmpty ||
        (!hasVerifiedIndication && evidence != PenEvidence.press)) {
      return PenGroup.unclassified;
    }
    if (hasWeightIndication) {
      return hasVerifiedIndication
          ? PenGroup.weightConfirmed
          : PenGroup.weightReported;
    }
    if (hasDiabetesIndication) {
      return hasVerifiedIndication
          ? PenGroup.diabetesOnly
          : PenGroup.diabetesReported;
    }
    return PenGroup.unclassified;
  }

  String get indicationText {
    if (group == PenGroup.unclassified) return 'Indicação não identificada';
    final text = [
      if (hasWeightIndication) 'Controle de peso',
      if (hasDiabetesIndication) 'Diabetes tipo 2',
    ].join(' e ');
    return hasVerifiedIndication
        ? text
        : '$text (informação da imprensa, a confirmar)';
  }

  /// Portal oficial de consulta. Não afirma ter aberto a bula exata:
  /// a pessoa pesquisa pelo nome e compara apresentação e fabricante.
  Uri get bulaUri => Uri.parse(penBularioUrl);
}

/// Seleção resolvida a partir de IDs gravados. Nunca usa texto vindo de
/// backup: só IDs existentes no catálogo e coerentes entre si.
typedef PenCatalogSelection = ({
  PenProduct product,
  PenPresentation presentation
});

PenCatalogSelection? findPenSelection(Object? productId, Object? presentationId,
    {List<PenProduct> catalog = penCatalog}) {
  if (productId is! String || presentationId is! String) return null;
  for (final product in catalog) {
    if (product.id != productId) continue;
    for (final presentation in product.presentations) {
      if (presentation.id == presentationId) {
        return (product: product, presentation: presentation);
      }
    }
  }
  return null;
}

PenProduct? findPenProduct(Object? productId,
    {List<PenProduct> catalog = penCatalog}) {
  if (productId is! String) return null;
  for (final product in catalog) {
    if (product.id == productId) return product;
  }
  return null;
}

String foldText(String text) {
  const from = 'áàâãäéèêëíìîïóòôõöúùûüçñ';
  const to = 'aaaaaeeeeiiiiooooouuuucn';
  final out = StringBuffer();
  for (final ch in text.toLowerCase().trim().split('')) {
    final i = from.indexOf(ch);
    out.write(i >= 0 ? to[i] : ch);
  }
  return out.toString();
}

// Uma busca numérica pelo Mounjaro usa a apresentação em mg por caneta,
// exceto quando a pessoa escreve explicitamente mg/mL.
RegExpMatch? _mounjaroPresentationQuery(String query) => RegExp(
      r'^mounjaro\s+(\d+(?:[.,]\d+)?)(?:\s*(mg(?:\s*/\s*ml)?))?$',
    ).firstMatch(foldText(query));

List<PenPresentation> matchingPenPresentations(
    PenProduct product, String query) {
  final match = _mounjaroPresentationQuery(query);
  if (match == null) return product.presentations;
  if (product.id != 'mounjaro-112600202') return const [];
  final value = match[1]!.replaceAll('.', ',');
  final isConcentration = (match[2] ?? '').contains('/');
  return [
    for (final presentation in product.presentations)
      if (isConcentration
          ? presentation.concentration == '$value mg/mL'
          : presentation.mounjaroStrength == value)
        presentation,
  ];
}

/// Busca por nome comercial, princípio ativo, empresa, registro ou
/// apresentação Mounjaro com quantidade explicitamente informada.
List<PenProduct> searchPenCatalog(
  String query, {
  PenGroup? group,
  List<PenProduct> catalog = penCatalog,
}) {
  final q = foldText(query);
  final presentationQuery = _mounjaroPresentationQuery(query);
  return [
    for (final product in catalog)
      if ((group == null || product.group == group) &&
          (presentationQuery != null
              ? matchingPenPresentations(product, query).isNotEmpty
              : q.length < 2 ||
                  [
                    product.commercialName,
                    product.activeIngredient,
                    product.holder,
                    product.registrationNumber,
                    product.registrationNumber.replaceAll('.', ''),
                  ].any((field) => foldText(field).contains(q))))
        product,
  ];
}
