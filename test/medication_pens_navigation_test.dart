import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:remedios_da_clara/main.dart';
import 'package:remedios_da_clara/pens/pen_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<PenStore> mount(
  WidgetTester tester, {
  Object? raw,
  Future<void> Function()? onMedication,
}) async {
  SharedPreferences.setMockInitialValues({
    if (raw != null) PenStore.storageKey: raw,
  });
  tester.view.physicalSize = const Size(420, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final diary = PenStore();
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      bottomNavigationBar: MiauMedicationNavigationBar(
        selectedIndex: 1,
        onDestinationSelected: (_) {},
      ),
      body: Builder(
        builder: (context) => MedicationList(
          diary: diary,
          onAdd: () => openMedicationAddMenu(
            context,
            diary: diary,
            addMedication: onMedication ?? () async {},
          ),
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return diary;
}

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));

  testWidgets('primeiro cadastro abre catálogo e depois aparece Canetas',
      (tester) async {
    final diary = await mount(tester);
    final section = find.byKey(const ValueKey('medications-pens-section'));
    expect(section, findsNothing);
    expect(find.byType(NavigationDestination), findsNWidgets(3));
    expect(find.text('Início'), findsOneWidget);
    expect(find.text('Remédios'), findsOneWidget);
    expect(find.text('Histórico'), findsOneWidget);
    expect(find.text('Canetas'), findsNothing);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Adicionar'));
    await tester.pumpAndSettle();
    expect(find.text('Medicamento'), findsOneWidget);
    await tester.tap(find.text('Caneta'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pens-custom')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('pens-custom')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('custom-name')), 'Minha caneta');
    await tester.tap(find.byKey(const ValueKey('custom-save')));
    await tester.pumpAndSettle();
    expect(diary.pens.single.name, 'Minha caneta');
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(section, findsOneWidget);
    await tester.tap(section);
    await tester.pumpAndSettle();
    expect(find.text('Minha caneta'), findsWidgets);
  });

  testWidgets(
      'menu preserva cadastro de medicamento e cancelar não cria caneta',
      (tester) async {
    var medicationCalls = 0;
    final diary = await mount(tester, onMedication: () async {
      medicationCalls++;
    });
    final add = find.widgetWithText(OutlinedButton, 'Adicionar');
    await tester.tap(add);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Medicamento'));
    await tester.pumpAndSettle();
    expect(medicationCalls, 1);
    expect(diary.pens, isEmpty);
    await tester.tap(add);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.text('O que deseja adicionar?'), findsNothing);
    expect(medicationCalls, 1);
    expect(diary.pens, isEmpty);
  });

  testWidgets('dados ilegíveis não escondem acesso nem permitem sobrescrever',
      (tester) async {
    final diary = await mount(tester, raw: 'corrompido');
    expect(diary.loadFailed, isTrue);
    expect(find.text('Recuperar dados das canetas'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('medications-pens-section')));
    await tester.pumpAndSettle();
    expect(find.text('Tentar ler novamente'), findsOneWidget);
    await tester.tap(find.text('Tentar ler novamente'));
    await tester.pumpAndSettle();
    expect(diary.loadFailed, isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(PenStore.storageKey), 'corrompido');
  });
}
