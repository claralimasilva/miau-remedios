/// Pequeno catálogo offline conferido em bulas publicadas pelos fabricantes.
/// Não é uma exportação integral do registro Anvisa. Consulte a embalagem,
/// a bula correspondente e a prescrição. Não contém posologia.
library;

import '../models/medication_form_kind.dart';

const medicationCatalogVersion = '2026.12-verificado-1';
const medicationCatalogVerifiedOn = '2026-12-25';

class CatalogPresentation {
  const CatalogPresentation({
    required this.id,
    required this.form,
    required this.description,
    required this.concentration,
    required this.sourceUrl,
  });

  /// Identificador interno estável, não é um registro nem número de bula.
  final String id;
  final CatalogForm form;
  final String description;
  final String concentration;
  final String sourceUrl;
  String get label => '$description · $concentration';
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

  /// Portal oficial de consulta. Não afirma que selecionou uma bula exata.
  Uri get bulaUri => Uri(
      scheme: 'https',
      host: 'consultas.anvisa.gov.br',
      path: '/',
      fragment: '/bulario/');
}

/// Só aceita IDs presentes no catálogo e coerentes com nome e forma gravados.
/// Nunca utiliza URL, concentração ou princípio ativo recebido de backup.
typedef CatalogSelection = ({
  CatalogEntry entry,
  CatalogPresentation presentation
});

CatalogSelection? findCatalogSelection(Object? id,
    {required String name, required String formName}) {
  if (id is! String) return null;
  for (final entry in medicationCatalog) {
    if (entry.commercialName != name) continue;
    for (final presentation in entry.presentations) {
      if (presentation.id == id && presentation.form.name == formName) {
        return (entry: entry, presentation: presentation);
      }
    }
  }
  return null;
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

const _novalginaLeaflet =
    'https://www.novalgina.com.br/produtos/adulto/1g-comprimido/bula';
const _tylenolLeaflet =
    'https://assets.ctfassets.net/g574hlexgjps/6fOqHJM8PvnmZPGdJH3Z7Z/59811a273217e5a799358d3193c691ff/593446_ePIL_Approved_Artwork_Original_file.pdf';
const _advilLeaflet =
    'https://www.advil.com.br/content/dam/cf-consumer-healthcare/advil/pt_BR/pdfs/bula-advil-2025.pdf';

const medicationCatalog = <CatalogEntry>[
  CatalogEntry(
    commercialName: 'Novalgina',
    activeIngredient: 'Dipirona monoidratada',
    presentations: [
      CatalogPresentation(
          id: 'novalgina-tablet-500mg',
          form: CatalogForm.tablet,
          description: 'Comprimido simples',
          concentration: '500 mg',
          sourceUrl: _novalginaLeaflet),
      CatalogPresentation(
          id: 'novalgina-tablet-1g',
          form: CatalogForm.tablet,
          description: 'Comprimido simples',
          concentration: '1 g',
          sourceUrl: _novalginaLeaflet),
    ],
  ),
  CatalogEntry(
    commercialName: 'Tylenol',
    activeIngredient: 'Paracetamol',
    presentations: [
      CatalogPresentation(
          id: 'tylenol-coated-tablet-500mg',
          form: CatalogForm.tablet,
          description: 'Comprimido revestido',
          concentration: '500 mg',
          sourceUrl: _tylenolLeaflet),
      CatalogPresentation(
          id: 'tylenol-coated-tablet-750mg',
          form: CatalogForm.tablet,
          description: 'Comprimido revestido',
          concentration: '750 mg',
          sourceUrl: _tylenolLeaflet),
    ],
  ),
  CatalogEntry(
    commercialName: 'Advil',
    activeIngredient: 'Ibuprofeno',
    presentations: [
      CatalogPresentation(
          id: 'advil-soft-capsule-400mg',
          form: CatalogForm.capsule,
          description: 'Cápsula mole',
          concentration: '400 mg',
          sourceUrl: _advilLeaflet),
    ],
  ),
];
