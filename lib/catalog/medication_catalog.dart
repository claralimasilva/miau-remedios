/// Catálogo oficial de medicamentos (etapa 1).
///
/// Fonte: Bulário Eletrônico e dados abertos de medicamentos da Anvisa
/// (https://consultas.anvisa.gov.br/#/bulario/ e
/// https://dados.gov.br/dados/conjuntos-dados/medicamentos-registrados-no-brasil).
/// A Anvisa não oferece uma API estruturada e estável para consulta direta
/// pelo app, e raspar o portal em massa está fora de questão. Por isso esta
/// etapa usa um catálogo inicial versionado (`medicationCatalogVersion`),
/// com um conjunto pequeno e conferível de medicamentos comuns. Veja
/// `docs/catalogo-medicamentos.md`.
///
/// O catálogo só descreve o produto (nome, princípio ativo, apresentação,
/// concentração). Dose, frequência e duração NUNCA vêm daqui: pertencem à
/// prescrição e são definidas pelo usuário.
library;

import '../models/medication_form_kind.dart';

const medicationCatalogVersion = '2026.12-inicial';

class CatalogPresentation {
  const CatalogPresentation({required this.form, required this.concentration});

  final CatalogForm form;

  /// Concentração como na bula, p. ex. `500 mg`.
  final String concentration;

  String get label => '${form.label} · $concentration';
}

class CatalogEntry {
  const CatalogEntry({
    required this.commercialName,
    required this.activeIngredient,
    required this.presentations,
  });

  final String commercialName;
  final String activeIngredient;
  final List<CatalogPresentation> presentations;

  /// Busca oficial no Bulário Eletrônico da Anvisa pelo nome comercial.
  /// É um link de consulta, não um identificador inventado de bula.
  Uri get bulaUri => Uri(
        scheme: 'https',
        host: 'consultas.anvisa.gov.br',
        path: '/',
        fragment:
            '/bulario/q/?nomeProduto=${Uri.encodeQueryComponent(commercialName)}',
      );
}

String _fold(String text) {
  const from = 'áàâãäéèêëíìîïóòôõöúùûüçñ';
  const to = 'aaaaaeeeeiiiiooooouuuucn';
  final lower = text.toLowerCase().trim();
  final out = StringBuffer();
  for (final rune in lower.runes) {
    final ch = String.fromCharCode(rune);
    final i = from.indexOf(ch);
    out.write(i >= 0 ? to[i] : ch);
  }
  return out.toString();
}

/// Pesquisa por nome comercial ou princípio ativo, sem acento e sem
/// diferenciar maiúsculas. Prefixos vêm antes de trechos internos.
List<CatalogEntry> searchMedicationCatalog(
  String query, {
  List<CatalogEntry> catalog = medicationCatalog,
}) {
  final q = _fold(query);
  if (q.length < 2) return const [];
  final starts = <CatalogEntry>[];
  final contains = <CatalogEntry>[];
  for (final entry in catalog) {
    final fields = [_fold(entry.commercialName), _fold(entry.activeIngredient)];
    if (fields.any((f) => f.startsWith(q))) {
      starts.add(entry);
    } else if (fields.any((f) => f.contains(q))) {
      contains.add(entry);
    }
  }
  return [...starts, ...contains];
}

const _tablet = CatalogForm.tablet;
const _drops = CatalogForm.drops;
const _liquid = CatalogForm.liquid;
const _capsule = CatalogForm.capsule;

const medicationCatalog = <CatalogEntry>[
  CatalogEntry(
    commercialName: 'Novalgina',
    activeIngredient: 'Dipirona monoidratada',
    presentations: [
      CatalogPresentation(form: _tablet, concentration: '500 mg'),
      CatalogPresentation(form: _tablet, concentration: '1 g'),
      CatalogPresentation(form: _drops, concentration: '500 mg/mL'),
    ],
  ),
  CatalogEntry(
    commercialName: 'Tylenol',
    activeIngredient: 'Paracetamol',
    presentations: [
      CatalogPresentation(form: _tablet, concentration: '500 mg'),
      CatalogPresentation(form: _tablet, concentration: '750 mg'),
      CatalogPresentation(form: _drops, concentration: '200 mg/mL'),
    ],
  ),
  CatalogEntry(
    commercialName: 'Advil',
    activeIngredient: 'Ibuprofeno',
    presentations: [
      CatalogPresentation(form: _capsule, concentration: '400 mg'),
      CatalogPresentation(form: _tablet, concentration: '200 mg'),
    ],
  ),
  CatalogEntry(
    commercialName: 'Puran T4',
    activeIngredient: 'Levotiroxina sódica',
    presentations: [
      CatalogPresentation(form: _tablet, concentration: '25 mcg'),
      CatalogPresentation(form: _tablet, concentration: '50 mcg'),
      CatalogPresentation(form: _tablet, concentration: '100 mcg'),
    ],
  ),
  CatalogEntry(
    commercialName: 'Glifage',
    activeIngredient: 'Cloridrato de metformina',
    presentations: [
      CatalogPresentation(form: _tablet, concentration: '500 mg'),
      CatalogPresentation(form: _tablet, concentration: '850 mg'),
    ],
  ),
  CatalogEntry(
    commercialName: 'Losartana potássica',
    activeIngredient: 'Losartana potássica',
    presentations: [CatalogPresentation(form: _tablet, concentration: '50 mg')],
  ),
  CatalogEntry(
    commercialName: 'Amoxil',
    activeIngredient: 'Amoxicilina',
    presentations: [
      CatalogPresentation(form: _capsule, concentration: '500 mg'),
      CatalogPresentation(form: _liquid, concentration: '250 mg/5 mL'),
    ],
  ),
  CatalogEntry(
    commercialName: 'Losec',
    activeIngredient: 'Omeprazol',
    presentations: [
      CatalogPresentation(form: _capsule, concentration: '20 mg'),
    ],
  ),
  CatalogEntry(
    commercialName: 'Zyrtec',
    activeIngredient: 'Cloridrato de cetirizina',
    presentations: [
      CatalogPresentation(form: _tablet, concentration: '10 mg'),
      CatalogPresentation(form: _drops, concentration: '10 mg/mL'),
    ],
  ),
  CatalogEntry(
    commercialName: 'Vitamina D3',
    activeIngredient: 'Colecalciferol',
    presentations: [
      CatalogPresentation(form: _drops, concentration: '200 UI/gota'),
      CatalogPresentation(form: _capsule, concentration: '2.000 UI'),
    ],
  ),
];
