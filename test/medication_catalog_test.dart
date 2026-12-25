import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:remedios_da_clara/catalog/medication_catalog.dart';
import 'package:remedios_da_clara/main.dart';

typedef ReadMedication = Medication? Function();

Future<ReadMedication> mountDialog(WidgetTester tester,
    {Medication? medication}) async {
  Medication? result;
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
            child: TextButton(
          onPressed: () async => result = await showDialog<Medication>(
            context: context,
            builder: (_) => MedicationDialog(
                medication: medication, readReservedAlarms: () async => 0),
          ),
          child: const Text('abrir'),
        )),
      ),
    ),
  ));
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
  return () => result;
}

Future<void> selectPresentation(
    WidgetTester tester, String query, String name, String presentation,
    {bool confirm = true}) async {
  final search = find.text('Buscar no catálogo');
  await tester.ensureVisible(search);
  await tester.tap(search);
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const ValueKey('catalog-search')), query);
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text(name));
  await tester.tap(find.text(name));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text(presentation));
  await tester.tap(find.text(presentation));
  await tester.pumpAndSettle();
  final action = find.text(confirm ? 'Usar apresentação' : 'Cancelar').last;
  await tester.ensureVisible(action);
  await tester.tap(action);
  await tester.pumpAndSettle();
}

String fieldText(WidgetTester tester, String label) => tester
    .widget<TextField>(find.widgetWithText(TextField, label))
    .controller!
    .text;

Future<void> save(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Salvar'));
  await tester.tap(find.text('Salvar'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));

  test('catálogo inclui somente fontes verificadas e busca offline', () {
    expect(medicationCatalog.map((e) => e.commercialName),
        ['Novalgina', 'Tylenol', 'Advil']);
    final presentations =
        medicationCatalog.expand((e) => e.presentations).toList();
    expect(presentations, hasLength(5));
    expect(presentations.map((p) => p.id).toSet(), hasLength(5));
    for (final p in presentations) {
      expect(Uri.parse(p.sourceUrl).scheme, 'https');
      expect(p.sourceUrl, isNotEmpty);
    }
    expect(searchMedicationCatalog('novalg').first.commercialName, 'Novalgina');
    expect(
        searchMedicationCatalog('DIPIRONA').first.commercialName, 'Novalgina');
    expect(
        searchMedicationCatalog('ibuprofêno').single.commercialName, 'Advil');
    expect(searchMedicationCatalog('cetirizina'), isEmpty);
    expect(searchMedicationCatalog('a'), isEmpty);
    final uri = medicationCatalog.first.bulaUri;
    expect(uri.scheme, 'https');
    expect(uri.host, 'consultas.anvisa.gov.br');
    expect(uri.fragment, '/bulario/');
  });

  test(
      'metadata persiste com identidade correta; legado e payload adulterado não vinculam',
      () {
    final med = Medication(
        id: 1,
        name: 'Novalgina',
        amount: 'conforme prescrição',
        time: '08:00',
        note: 'observação',
        form: MedicationForm.tablet,
        catalogPresentationId: 'novalgina-tablet-1g');
    final json = med.toJson();
    expect(json['catalogPresentationId'], 'novalgina-tablet-1g');
    final restored = Medication.fromJson(json);
    expect(restored.catalogSelection?.presentation.concentration, '1 g');
    expect(restored.withSchedules(restored.schedules).catalogPresentationId,
        med.catalogPresentationId);
    expect(restored.amount, med.amount);
    expect(restored.times, med.times);
    expect(restored.note, med.note);
    final legacy = Map<String, dynamic>.of(json)
      ..remove('catalogPresentationId');
    expect(Medication.fromJson(legacy).catalogSelection, isNull);
    expect(
        Medication.fromJson({...json, 'name': 'Outro remédio'})
            .catalogSelection,
        isNull);
    expect(Medication.fromJson({...json, 'form': 'drops'}).catalogSelection,
        isNull);
    expect(
        Medication.fromJson({...json, 'catalogPresentationId': 'inventado'})
            .catalogSelection,
        isNull);
    expect(
        Medication.fromJson({
          ...json,
          'catalogPresentationId': {'url': 'https://example.invalid'}
        }).catalogSelection,
        isNull);
  });

  testWidgets(
      'selecionar preserva dose e observação; troca pede confirmação; reabrir e editar desvincula',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    addTearDown(tester.view.resetPhysicalSize);
    final result = await mountDialog(tester);
    expect(find.text('Consultar bulário da Anvisa'), findsNothing);
    await tester.enterText(find.widgetWithText(TextField, 'Dose prescrita'),
        'dose que já informei');
    await tester.enterText(
        find.widgetWithText(TextField, 'Observação (opcional)'), 'minha nota');
    await selectPresentation(
        tester, 'dipirona', 'Novalgina', 'Comprimido simples · 1 g');
    expect(fieldText(tester, 'Nome do medicamento'), 'Novalgina');
    expect(fieldText(tester, 'Dose prescrita'), 'dose que já informei');
    expect(fieldText(tester, 'Observação (opcional)'), 'minha nota');
    expect(find.text('Consultar bulário da Anvisa'), findsOneWidget);
    await selectPresentation(
        tester, 'paracetamol', 'Tylenol', 'Comprimido revestido · 500 mg',
        confirm: false);
    expect(fieldText(tester, 'Nome do medicamento'), 'Novalgina');
    expect(fieldText(tester, 'Dose prescrita'), 'dose que já informei');
    await save(tester);
    final saved = result();
    expect(saved, isNotNull);
    expect(saved!.catalogPresentationId, 'novalgina-tablet-1g');
    expect(saved.times, ['07:00']);
    expect(saved.note, 'minha nota');
    final reopened = await mountDialog(tester,
        medication: Medication.fromJson(saved.toJson()));
    expect(find.text('Consultar bulário da Anvisa'), findsOneWidget);
    expect(find.byKey(const ValueKey('catalog-presentation')), findsOneWidget);
    await tester.enterText(
        find.widgetWithText(TextField, 'Nome do medicamento'), 'Personalizado');
    await tester.pumpAndSettle();
    expect(find.text('Consultar bulário da Anvisa'), findsNothing);
    await save(tester);
    expect(reopened()?.catalogPresentationId, isNull);
    expect(reopened()?.amount, saved.amount);
    expect(reopened()?.note, saved.note);
  });

  testWidgets('desvincular explicitamente preserva prescrição e agenda',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    addTearDown(tester.view.resetPhysicalSize);
    final med = Medication(
        id: 1,
        name: 'Advil',
        amount: 'dose informada',
        time: '08:00',
        note: 'nota',
        form: MedicationForm.capsule,
        catalogPresentationId: 'advil-soft-capsule-400mg');
    final result = await mountDialog(tester, medication: med);
    await tester.tap(find.text('Desvincular do catálogo'));
    await tester.pumpAndSettle();
    expect(find.text('Consultar bulário da Anvisa'), findsNothing);
    await save(tester);
    expect(result(), isNotNull);
    expect(result()!.catalogPresentationId, isNull);
    expect(result()!.name, med.name);
    expect(result()!.amount, med.amount);
    expect(result()!.times, med.times);
    expect(result()!.note, med.note);
  });

  testWidgets('alterar manualmente a forma desvincula o produto',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    addTearDown(tester.view.resetPhysicalSize);
    final med = Medication(
        id: 1,
        name: 'Advil',
        amount: 'dose informada',
        time: '08:00',
        note: 'nota',
        form: MedicationForm.capsule,
        catalogPresentationId: 'advil-soft-capsule-400mg');
    final result = await mountDialog(tester, medication: med);
    final form = find.byType(DropdownButtonFormField<MedicationForm>);
    await tester.ensureVisible(form);
    await tester.tap(form);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Comprimido').last);
    await tester.pumpAndSettle();
    expect(find.text('Consultar bulário da Anvisa'), findsNothing);
    await save(tester);
    expect(result()?.form, MedicationForm.tablet);
    expect(result()?.catalogPresentationId, isNull);
    expect(result()?.amount, med.amount);
    expect(result()?.times, med.times);
  });

  testWidgets(
      'cadastro personalizado continua e catálogo é rolável a 320dp com texto 2x',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await mountDialog(tester);
    final search = find.text('Buscar no catálogo');
    await tester.ensureVisible(search);
    await tester.tap(search);
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('catalog-search')), 'inexistente');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.textContaining('Nada encontrado'));
    expect(find.textContaining('Nada encontrado'), findsOneWidget);
    await tester.tap(find.text('Cancelar').last);
    await tester.pumpAndSettle();
    expect(find.text('Consultar bulário da Anvisa'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
