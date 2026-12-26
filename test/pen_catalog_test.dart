import 'package:flutter_test/flutter_test.dart';
import 'package:remedios_da_clara/pens/pen_catalog.dart';

PenProduct product(String name) =>
    penCatalog.firstWhere((p) => p.commercialName == name);

void main() {
  test('integridade: IDs, registro, fonte e apresentações', () {
    final ids = penCatalog.map((p) => p.id).toList();
    expect(ids.toSet(), hasLength(ids.length));
    final presentationIds = [
      for (final p in penCatalog) ...p.presentations.map((e) => e.id)
    ];
    expect(presentationIds.toSet(), hasLength(presentationIds.length));
    expect(presentationIds, isNotEmpty);
    for (final p in penCatalog) {
      expect(p.registrationNumber, matches(RegExp(r'^1\.\d{4}\.\d{4}$')),
          reason: p.id);
      expect(p.holder, isNotEmpty, reason: p.id);
      for (final pr in p.presentations) {
        expect(pr.registrationCode, matches(RegExp(r'^\d{13}$')));
        // O código da apresentação pertence a este registro.
        expect(pr.registrationCode.substring(0, 9),
            p.registrationNumber.replaceAll('.', ''),
            reason: pr.id);
        expect(pr.cmedDescription, isNotEmpty);
      }
      if (p.evidence != PenEvidence.none) {
        expect(Uri.parse(p.indicationSourceUrl).scheme, 'https', reason: p.id);
        expect(p.indicationSourceLabel, isNotEmpty);
      }
    }
  });

  test('só é "controle de peso confirmado" com bula lida e link da bula', () {
    final confirmed =
        penCatalog.where((p) => p.group == PenGroup.weightConfirmed).toList();
    expect(confirmed.map((p) => p.commercialName),
        containsAll(['Wegovy', 'Poviztra', 'Saxenda', 'Mounjaro']));
    for (final p in confirmed) {
      expect(p.evidence, PenEvidence.leaflet);
      expect(p.leafletUrl, startsWith('https://'));
      expect(p.hasWeightIndication, isTrue);
    }
    // Reportagem nunca vira "confirmado".
    for (final p in penCatalog.where((p) => p.evidence == PenEvidence.press)) {
      expect(p.group, isNot(PenGroup.weightConfirmed));
    }
    // Sem fonte da indicação, nunca aparece como controle de peso.
    for (final p in penCatalog.where((p) => p.evidence == PenEvidence.none)) {
      expect(p.indications, isEmpty, reason: p.id);
      expect(p.group, PenGroup.unclassified);
    }
  });

  test('indicações separadas: diabetes não é apresentado como emagrecedor', () {
    for (final name in ['Ozempic', 'Extensior', 'Victoza']) {
      final p = product(name);
      expect(p.hasWeightIndication, isFalse, reason: name);
      expect(p.group, PenGroup.diabetesOnly);
    }
    expect(product('Mounjaro').indications, {
      PenIndication.weightControl,
      PenIndication.type2Diabetes,
    });
    expect(product('Semaclique').group, PenGroup.diabetesReported);
    expect(product('Lirux').group, PenGroup.diabetesReported);
    // Mesmo princípio ativo, indicações diferentes: nada é inferido.
    expect(product('Loryvia').group, PenGroup.unclassified);
    expect(product('Yluméc').group, PenGroup.unclassified);
    expect(product('Mounjaro Multidose').group, PenGroup.unclassified);
    // Dois registros de Ozivy, com indicações diferentes.
    final ozivy = penCatalog.where((p) => p.commercialName == 'Ozivy').toList();
    expect(ozivy, hasLength(2));
    expect(ozivy.where((p) => p.hasWeightIndication), hasLength(1));
    expect(ozivy.singleWhere((p) => p.hasWeightIndication).registrationNumber,
        '1.0235.1493');
  });

  test('sete fontes por produto, apenas seis apresentações comprovadas', () {
    final verified = penCatalog.where((p) => p.hasVerifiedIndication);
    expect(
      verified.map((p) => p.commercialName),
      unorderedEquals([
        'Mounjaro',
        'Poviztra',
        'Saxenda',
        'Wegovy',
        'Extensior',
        'Ozempic',
        'Victoza',
      ]),
    );
    const expected = <String, Set<String>>{
      'saxenda-117660032': {'p1176600320024'},
      'wegovy-117660039': {
        'p1176600390022',
        'p1176600390049',
        'p1176600390065',
        'p1176600390081',
        'p1176600390103',
      },
    };
    final selectable = <String>{};
    for (final p in penCatalog) {
      expect(p.isSelectable, expected.containsKey(p.id), reason: p.id);
      for (final pr in p.presentations) {
        final allowed = expected[p.id]?.contains(pr.id) ?? false;
        expect(p.canSelectPresentation(pr), allowed, reason: pr.id);
        if (p.canSelectPresentation(pr)) selectable.add(pr.id);
      }
    }
    expect(selectable, unorderedEquals(expected.values.expand((ids) => ids)));
    expect(selectable, hasLength(6));
    final saxenda = product('Saxenda');
    for (final code in ['1176600320016', '1176600320032']) {
      final pr =
          saxenda.presentations.singleWhere((p) => p.registrationCode == code);
      expect(saxenda.canSelectPresentation(pr), isFalse);
    }
    expect(saxenda.canSelectPresentation(product('Wegovy').presentations.first),
        isFalse);
    for (final p in penCatalog.where((p) => !p.hasVerifiedIndication)) {
      expect(p.group, isNot(PenGroup.weightConfirmed), reason: p.id);
      expect(p.group, isNot(PenGroup.diabetesOnly), reason: p.id);
      if (p.evidence == PenEvidence.press) {
        expect(p.indicationText, contains('a confirmar'), reason: p.id);
        expect(p.group.title, contains('a confirmar'), reason: p.id);
      } else {
        expect(p.indicationText, 'Indicação não identificada', reason: p.id);
      }
    }
  });

  test('volumes sem evidência individual não podem ser escolhidos', () {
    for (final (name, codes) in [
      ('Extensior', ['1176600430016', '1176600430032']),
      ('Ozempic', ['1176600360042', '1176600360069']),
    ]) {
      final p = product(name);
      expect(p.hasVerifiedIndication, isTrue);
      for (final code in codes) {
        final pr =
            p.presentations.singleWhere((pr) => pr.registrationCode == code);
        expect(p.canSelectPresentation(pr), isFalse, reason: code);
      }
      expect(p.canSelectPresentation(product('Saxenda').presentations.first),
          isFalse);
    }
  });

  test('catálogo contém registros recentes de 2026 e só registros ativos', () {
    final names = penCatalog.map((p) => p.commercialName).toSet();
    expect(
        names,
        containsAll([
          'Moduclick',
          'Ozivy',
          'Lyrza',
          'Wylovol',
          'Mounjaro Multidose',
          'Olire'
        ]));
    expect(product('Moduclick').registrationFinalized, '30/11/2026');
    expect(penCatalogConsultedOn, '25/12/2026');
  });

  test('parâmetros farmacocinéticos só nos produtos com bula lida', () {
    for (final p in penCatalog.where((p) => p.pk != null)) {
      expect(p.evidence, PenEvidence.leaflet, reason: p.id);
      expect(p.pk!.quote, isNotEmpty);
    }
    expect(product('Saxenda').pk!.supportsCurve, isTrue);
    expect(product('Mounjaro').pk!.supportsCurve, isTrue);
    // A bula lida de Wegovy não traz Tmax: não há curva.
    expect(product('Wegovy').pk!.supportsCurve, isFalse);
    expect(product('Lyrza').pk, isNull);
  });

  test('busca ignora acentos e aceita nome, ativo, empresa e registro', () {
    expect(searchPenCatalog('yluméc').map((p) => p.commercialName), ['Yluméc']);
    expect(searchPenCatalog('YLUMEC'), hasLength(1));
    expect(searchPenCatalog('tirzepatida').map((p) => p.commercialName),
        containsAll(['Mounjaro', 'Mounjaro Multidose']));
    expect(searchPenCatalog('1.1766.0039').single.commercialName, 'Wegovy');
    expect(searchPenCatalog('117660039').single.commercialName, 'Wegovy');
    expect(searchPenCatalog('novo nordisk'), isNotEmpty);
    expect(searchPenCatalog('inexistente-xyz'), isEmpty);
    expect(searchPenCatalog('', group: PenGroup.weightConfirmed).length,
        penCatalog.where((p) => p.group == PenGroup.weightConfirmed).length);
  });

  test('seleção só resolve IDs coerentes; dados adulterados não vinculam', () {
    final p = product('Saxenda');
    final pr = p.presentations.first;
    expect(findPenSelection(p.id, pr.id)?.product.commercialName, 'Saxenda');
    expect(findPenSelection(p.id, 'p0000000000000'), isNull);
    expect(findPenSelection('inventado', pr.id), isNull);
    // Apresentação de outro produto com o ID deste produto.
    final other = product('Wegovy').presentations.first;
    expect(findPenSelection(p.id, other.id), isNull);
    expect(findPenSelection(null, null), isNull);
    expect(findPenSelection({'url': 'x'}, 1), isNull);
    expect(p.bulaUri.host, 'consultas.anvisa.gov.br');
  });
}
