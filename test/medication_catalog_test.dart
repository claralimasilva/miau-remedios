import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:remedios_da_clara/catalog/medication_catalog.dart';
import 'package:remedios_da_clara/main.dart';

void main() {
  test('pesquisa por nome comercial e princípio ativo sem acento', () {
    expect(searchMedicationCatalog('novalg').first.commercialName, 'Novalgina');
    expect(
      searchMedicationCatalog('DIPIRONA').first.commercialName,
      'Novalgina',
    );
    expect(
      searchMedicationCatalog('cetirizina').single.commercialName,
      'Zyrtec',
    );
    expect(searchMedicationCatalog('a'), isEmpty);
    expect(searchMedicationCatalog('inexistente'), isEmpty);
  });

  test('bula oficial aponta para o Bulário da Anvisa', () {
    final uri = searchMedicationCatalog('Puran').single.bulaUri;
    expect(uri.host, 'consultas.anvisa.gov.br');
    expect(uri.fragment, contains('Puran+T4'));
  });

  testWidgets('seleção preenche dados cadastrais, não a dose', (tester) async {
    await initializeDateFormatting('pt_BR');
    Medication? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await showDialog<Medication>(
              context: context,
              builder: (_) =>
                  MedicationDialog(readReservedAlarms: () async => 0),
            ),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.text('Ver bula oficial'), findsNothing);
    await tester.tap(find.text('Buscar no catálogo'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'dipirona');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Novalgina'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Comprimido · 1 g'));
    await tester.pumpAndSettle();
    expect(find.text('Ver bula oficial'), findsOneWidget);
    expect(find.text('Novalgina'), findsOneWidget);
    expect(find.textContaining('Dipirona monoidratada · 1 g'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.widgetWithText(TextField, 'Dose prescrita'))
          .controller!
          .text,
      isEmpty,
    );
    expect(result, isNull);
  });
}
