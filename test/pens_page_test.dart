import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:remedios_da_clara/main.dart';
import 'package:remedios_da_clara/pens/line_chart.dart';
import 'package:remedios_da_clara/pens/pen_catalog.dart';
import 'package:remedios_da_clara/pens/pen_models.dart';
import 'package:remedios_da_clara/pens/pen_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _now = DateTime(2026, 12, 25, 12);

Future<PenStore> mount(WidgetTester tester,
    {Size size = const Size(420, 2400), double textScale = 1}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final diary = PenStore(now: () => _now);
  await tester.pumpWidget(MaterialApp(
    locale: const Locale('pt', 'BR'),
    supportedLocales: const [Locale('pt', 'BR')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: Scaffold(body: PensPage(diary: diary, now: () => _now)),
  ));
  await tester.pumpAndSettle();
  return diary;
}

Future<void> openSection(WidgetTester tester, String label) async {
  final chip = find.widgetWithText(ChoiceChip, label);
  // Em telas pequenas com texto grande a lista é preguiçosa: rola até o chip.
  await tester.scrollUntilVisible(chip, 120,
      scrollable: find.byType(Scrollable).first);
  await tester.ensureVisible(chip);
  await tester.pumpAndSettle();
  await tester.tap(chip);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));

  testWidgets('aviso permanente: sem cálculo de dose e sem sugestões',
      (tester) async {
    await mount(tester);
    expect(find.textContaining('não calcula doses'), findsOneWidget);
    expect(find.textContaining('não sugere ajustes ou trocas'), findsOneWidget);
    expect(
        find.text(
            'Nenhuma caneta cadastrada. Faça um cadastro personalizado ou escolha uma apresentação verificada, quando disponível.'),
        findsOneWidget);
  });

  testWidgets('catálogo separa grupos e não chama diabetes de peso',
      (tester) async {
    await mount(tester);
    await openSection(tester, 'Catálogo');
    expect(find.text('Controle de peso (bula lida)'), findsWidgets);
    expect(find.text('Diabetes tipo 2 (bula lida)'), findsWidgets);
    expect(find.text('Diabetes tipo 2 (a confirmar)'), findsWidgets);
    // Ozempic aparece sob diabetes com bula lida, não sob peso.
    await tester.enterText(
        find.byKey(const ValueKey('pens-search')), 'ozempic');
    await tester.pumpAndSettle();
    expect(
        find.text('Controle de peso (bula lida)'), findsOneWidget); // só o chip
    expect(
        find.byKey(ValueKey(
            'product-${penCatalog.firstWhere((p) => p.commercialName == 'Ozempic').id}')),
        findsOneWidget);
    await tester.enterText(
        find.byKey(const ValueKey('pens-search')), 'loryvia');
    await tester.pumpAndSettle();
    expect(find.text('Indicação não identificada'), findsWidgets);
    expect(find.text('Controle de peso (a confirmar)'),
        findsOneWidget); // só o chip
  });

  testWidgets('produto mostra registro, fonte e Ver bula oficial',
      (tester) async {
    await mount(tester);
    await openSection(tester, 'Catálogo');
    await tester.enterText(
        find.byKey(const ValueKey('pens-search')), 'saxenda');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Saxenda'));
    await tester.pumpAndSettle();
    expect(find.textContaining('1.1766.0032'), findsWidgets);
    expect(find.text('Ver bula oficial'), findsOneWidget);
    expect(find.text('Bula do fabricante'), findsOneWidget);
    expect(find.textContaining('Consultado em'), findsOneWidget);
    expect(find.textContaining(penCatalogConsultedOn), findsWidgets);
  });

  testWidgets('gate: bula por produto não libera apresentação individual',
      (tester) async {
    final blocked = penCatalog.firstWhere((p) => p.commercialName == 'Ozempic');
    expect(blocked.hasVerifiedIndication, isTrue);
    expect(blocked.isSelectable, isFalse);
    final diary = await mount(tester);
    await openSection(tester, 'Catálogo');
    await tester.enterText(
        find.byKey(const ValueKey('pens-search')), blocked.registrationNumber);
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('unverified-${blocked.id}')), findsOneWidget);
    expect(find.text('Não verificada'), findsOneWidget);
    await tester.tap(find.text(blocked.commercialName));
    await tester.pumpAndSettle();
    expect(find.textContaining('Indisponível para escolha'), findsOneWidget);
    expect(find.text('Usar'), findsNothing);
    expect(find.textContaining('Apresentação não verificada'), findsWidgets);
    final custom = find.text('Cadastrar como personalizada');
    expect(custom, findsOneWidget);
    await tester.ensureVisible(custom);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(custom.hitTestable(), 120,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    expect(custom.hitTestable(), findsOneWidget);
    await tester.tap(custom.hitTestable());
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('custom-name')), findsOneWidget);
    expect(
        find.textContaining(
            'Não há curva ilustrativa sem parâmetros de bula verificados'),
        findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('custom-save')));
    await tester.pumpAndSettle();
    expect(diary.pens.single.selection, isNull);
    expect(diary.applications, isEmpty);
    expect(find.textContaining('SIMULAÇÃO ILUSTRATIVA'), findsNothing);
  });

  testWidgets(
      'Mounjaro: busca por apresentação, salva sem aplicação e registra data',
      (tester) async {
    final diary = await mount(tester);
    await diary.addPen(customName: 'Caneta de teste anterior');
    await openSection(tester, 'Catálogo');
    final search = find.byKey(const ValueKey('pens-search'));
    await tester.enterText(search, 'Mounjaro 10 mg');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mounjaro'));
    await tester.pumpAndSettle();
    final ten = find.byKey(const ValueKey('presentation-p1126002020081'));
    expect(ten, findsOneWidget);
    expect(
        find.descendant(
            of: ten, matching: find.text('10 mg por caneta (0,5 mL)')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('presentation-p1126002020047')),
        findsNothing);
    await tester.enterText(search, 'Mounjaro 7,5');
    await tester.pumpAndSettle();
    final selected = find.byKey(const ValueKey('presentation-p1126002020063'));
    expect(selected, findsOneWidget);
    expect(
        find.descendant(
            of: selected, matching: find.text('7,5 mg por caneta (0,5 mL)')),
        findsOneWidget);
    expect(ten, findsNothing);
    final use = find.descendant(of: selected, matching: find.text('Usar'));
    await tester.ensureVisible(use);
    await tester.pumpAndSettle();
    await tester.tap(use);
    await tester.pumpAndSettle();
    expect(
        find.descendant(
            of: find.byType(AlertDialog),
            matching: find.textContaining('Concentração: 15 mg/mL')),
        findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('pens-confirm-use')));
    await tester.pumpAndSettle();
    final pen = diary.pens.last;
    expect(pen.catalogPresentationId, 'p1126002020063');
    expect(diary.applications, isEmpty);
    await diary.setStock(pen.id, 2, StockUnit.applications);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pens-register-saved')));
    await tester.pumpAndSettle();
    final dateTile = find.byKey(const ValueKey('app-date-time'));
    expect(dateTile, findsOneWidget);
    expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('app-dose')))
            .controller!
            .text,
        isEmpty);
    await tester.tap(dateTile);
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
        of: find.byType(DatePickerDialog), matching: find.text('24')));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
        of: find.byType(DatePickerDialog), matching: find.text('OK')));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
        of: find.byType(TimePickerDialog), matching: find.text('OK')));
    await tester.pumpAndSettle();
    expect(find.text('24/12/2026 12:00'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('app-dose')), '7,5');
    await tester.tap(find.byKey(const ValueKey('app-save')));
    await tester.pumpAndSettle();
    expect(diary.applications.single.penId, pen.id);
    expect(diary.applications.single.at, DateTime(2026, 12, 24, 12));
    expect(diary.penById(pen.id)!.stock, 1);
    expect(diary.pens.first.stock, isNull);
  });

  testWidgets(
      'Mounjaro concentração explícita permite só cadastro manual do 2-pack',
      (tester) async {
    final diary = await mount(tester);
    await openSection(tester, 'Catálogo');
    await tester.enterText(
        find.byKey(const ValueKey('pens-search')), 'Mounjaro 10 mg/mL');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mounjaro'));
    await tester.pumpAndSettle();
    final unverified =
        find.byKey(const ValueKey('presentation-p1126002020039'));
    expect(unverified, findsOneWidget);
    expect(find.descendant(of: unverified, matching: find.text('Usar')),
        findsNothing);
    final manual = find.descendant(
        of: unverified, matching: find.byTooltip('Cadastrar manualmente'));
    await tester.ensureVisible(manual);
    await tester.pumpAndSettle();
    await tester.tap(manual);
    await tester.pumpAndSettle();
    final draft = tester
        .widget<TextField>(find.byKey(const ValueKey('custom-presentation')));
    expect(draft.controller!.text, contains('10 MG/ML'));
    expect(draft.controller!.text, contains('CT 2'));
    await tester.tap(find.byKey(const ValueKey('custom-save')));
    await tester.pumpAndSettle();
    expect(diary.pens.single.selection, isNull);
    expect(diary.applications, isEmpty);
  });

  testWidgets('Saxenda: só embalagem de três sistemas pode ser cadastrada',
      (tester) async {
    final diary = await mount(tester);
    final p = penCatalog.firstWhere((p) => p.commercialName == 'Saxenda');
    await openSection(tester, 'Catálogo');
    await tester.enterText(
        find.byKey(const ValueKey('pens-search')), p.registrationNumber);
    await tester.pumpAndSettle();
    expect(find.text('Apresentações não verificadas'), findsOneWidget);
    await tester.tap(find.text(p.commercialName));
    await tester.pumpAndSettle();
    expect(find.text('Usar'), findsOneWidget);
    for (final code in ['1176600320016', '1176600320032']) {
      final blocked = find.byKey(ValueKey('presentation-p$code'));
      expect(find.descendant(of: blocked, matching: find.text('Usar')),
          findsNothing);
      expect(
          find.descendant(
              of: blocked,
              matching: find.textContaining('Apresentação não verificada')),
          findsOneWidget);
    }
    final allowed = find.descendant(
        of: find.byKey(const ValueKey('presentation-p1176600320024')),
        matching: find.text('Usar'));
    await tester.ensureVisible(allowed);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(allowed.hitTestable(), 120,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    expect(allowed.hitTestable(), findsOneWidget);
    await tester.tap(allowed.hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Usar esta apresentação?'), findsOneWidget);
    expect(diary.pens, isEmpty);
    await tester.tap(find.byKey(const ValueKey('pens-confirm-use')));
    await tester.pumpAndSettle();
    expect(diary.pens.single.selection?.presentation.id, 'p1176600320024');
    expect(diary.applications, isEmpty);
  });

  testWidgets('diabetes informado pela imprensa não é categoria confirmada',
      (tester) async {
    final blocked = penCatalog.firstWhere((p) =>
        p.group == PenGroup.diabetesReported && p.presentations.isNotEmpty);
    await mount(tester);
    await openSection(tester, 'Catálogo');
    await tester.enterText(
        find.byKey(const ValueKey('pens-search')), blocked.registrationNumber);
    await tester.pumpAndSettle();
    // O chip confirmado permanece, mas não há uma seção confirmada.
    expect(find.text('Diabetes tipo 2 (bula lida)'), findsOneWidget);
    expect(find.text('Diabetes tipo 2 (a confirmar)'), findsWidgets);
    expect(find.byKey(ValueKey('unverified-${blocked.id}')), findsOneWidget);
    await tester.tap(find.text(blocked.commercialName));
    await tester.pumpAndSettle();
    expect(find.textContaining('informação da imprensa, a confirmar'),
        findsWidgets);
    expect(find.text('Usar'), findsNothing);
    expect(find.text('Cadastrar como personalizada'), findsOneWidget);
  });

  testWidgets(
      'diário: registrar aplicação, sintoma e peso sem perder dados e curva ilustrativa independente',
      (tester) async {
    final diary = await mount(tester);
    final saxenda = penCatalog.firstWhere((p) => p.commercialName == 'Saxenda');
    final verifiedPr =
        saxenda.presentations.singleWhere((pr) => pr.id == 'p1176600320024');
    await diary.addPen(
        catalogProductId: saxenda.id, catalogPresentationId: verifiedPr.id);
    await tester.pumpAndSettle();
    expect(diary.pens, hasLength(1));
    expect(diary.pens.single.selection?.product.commercialName, 'Saxenda');

    final chart = find.byKey(
      ValueKey('pk-educational-${diary.pens.single.id}-tmax_unico'),
    );
    expect(chart, findsOneWidget);
    final before =
        tester.widget<MiauLineChart>(chart).points.map((p) => p.value).toList();

    // Aplicação: dose obrigatória.
    await tester.tap(find.byKey(const ValueKey('pens-register')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('app-save')));
    await tester.pumpAndSettle();
    expect(find.text('Informe a dose prescrita (maior que zero).'),
        findsOneWidget);
    expect(diary.applications, isEmpty);
    await tester.enterText(find.byKey(const ValueKey('app-dose')), '0,6');
    await tester.tap(find.byKey(const ValueKey('app-save')));
    await tester.pumpAndSettle();
    expect(diary.applications.single.doseAmount, 0.6);
    expect(diary.applications.single.doseUnit, 'mg');
    expect(diary.applications.single.site, InjectionSite.abdomen);

    expect(find.textContaining('SIMULAÇÃO ILUSTRATIVA'), findsOneWidget);
    expect(
        tester.widget<MiauLineChart>(chart).points.map((p) => p.value).toList(),
        before);

    await openSection(tester, 'Sintomas');
    await tester.tap(find.byKey(const ValueKey('symptom-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('symptom-save')));
    await tester.pumpAndSettle();
    expect(find.text('Informe o sintoma.'), findsOneWidget);
    await tester.enterText(
        find.byKey(const ValueKey('symptom-name')), 'Náusea');
    await tester.tap(find.byKey(const ValueKey('symptom-save')));
    await tester.pumpAndSettle();
    expect(diary.symptoms.single.name, 'Náusea');
    expect(diary.symptoms.single.intensity, 2);

    await openSection(tester, 'Peso e medidas');
    await tester.tap(find.byKey(const ValueKey('body-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('body-save')));
    await tester.pumpAndSettle();
    expect(find.text('Informe o peso ou uma medida.'), findsOneWidget);
    await tester.enterText(
        find.byKey(const ValueKey('body-Peso (kg)')), '81,5');
    await tester.tap(find.byKey(const ValueKey('body-save')));
    await tester.pumpAndSettle();
    expect(diary.body.single.weightKg, 81.5);
  });

  testWidgets('caneta personalizada sem parâmetros oficiais não mostra curva',
      (tester) async {
    final diary = await mount(tester);
    await diary.addPen(customName: 'Minha caneta');
    await diary.addApplication(
        penId: diary.pens.single.id,
        at: _now.subtract(const Duration(days: 2)),
        doseAmount: 1,
        doseUnit: 'mg',
        site: InjectionSite.abdomen);
    await tester.pumpAndSettle();
    expect(find.textContaining('Sem parâmetros de bula verificáveis'),
        findsOneWidget);
    expect(find.textContaining('SIMULAÇÃO ILUSTRATIVA'), findsNothing);
  });

  testWidgets(
      'Wegovy mostra só ilustração de meia-vida sem inventar tempo até pico',
      (tester) async {
    final diary = await mount(tester);
    final wegovy = penCatalog.firstWhere((p) => p.commercialName == 'Wegovy');
    final verifiedPr =
        wegovy.presentations.singleWhere((pr) => pr.id == 'p1176600390022');
    await diary.addPen(
        catalogProductId: wegovy.id, catalogPresentationId: verifiedPr.id);
    await diary.addApplication(
        penId: diary.pens.single.id,
        at: _now.subtract(const Duration(days: 2)),
        doseAmount: 0.25,
        doseUnit: 'mg',
        site: InjectionSite.abdomen);
    await tester.pumpAndSettle();
    expect(find.textContaining('não documenta o tempo até o pico'),
        findsOneWidget);
    final curve = find
        .byKey(ValueKey('pk-educational-${diary.pens.single.id}-half-life'));
    expect(curve, findsOneWidget);
    final values = tester.widget<MiauLineChart>(curve).points;
    expect(values.first.value, 1.0);
    expect(values[12].value, closeTo(0.5, 1e-9));
  });

  testWidgets(
      'excluir aplicação após troca de unidade avisa que estoque não muda',
      (tester) async {
    final diary = await mount(tester);
    final pen = await diary.addPen(customName: 'X');
    await diary.setStock(pen.id, 3, StockUnit.applications);
    await diary.addApplication(
        penId: pen.id,
        at: _now.subtract(const Duration(days: 1)),
        doseAmount: 1,
        doseUnit: 'mg',
        site: InjectionSite.abdomen);
    await diary.setStock(pen.id, 2, StockUnit.pens);
    await tester.pumpAndSettle();
    await openSection(tester, 'Aplicações');
    await tester.tap(find.byTooltip('Excluir aplicação'));
    await tester.pumpAndSettle();
    expect(find.textContaining('o estoque não será alterado'), findsOneWidget);
    await tester.tap(find.text('Excluir'));
    await tester.pumpAndSettle();
    expect(diary.applications, isEmpty);
    expect(diary.penById(pen.id)!.stock, 2);
  });

  testWidgets('excluir aplicação pede confirmação', (tester) async {
    final diary = await mount(tester);
    await diary.addPen(customName: 'X');
    await diary.addApplication(
        penId: diary.pens.single.id,
        at: _now.subtract(const Duration(days: 1)),
        doseAmount: 1,
        doseUnit: 'mg',
        site: InjectionSite.abdomen);
    await openSection(tester, 'Aplicações');
    await tester.tap(find.byTooltip('Excluir aplicação'));
    await tester.pumpAndSettle();
    expect(find.text('Excluir esta aplicação?'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(diary.applications, hasLength(1));
    await tester.tap(find.byTooltip('Excluir aplicação'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Excluir'));
    await tester.pumpAndSettle();
    expect(diary.applications, isEmpty);
  });

  testWidgets('dados ilegíveis: aviso e registros bloqueados', (tester) async {
    SharedPreferences.setMockInitialValues({PenStore.storageKey: '{quebrado'});
    tester.view.physicalSize = const Size(420, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final diary = PenStore(now: () => _now);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: PensPage(diary: diary, now: () => _now)),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('Não foi possível ler os dados salvos'),
        findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(PenStore.storageKey), '{quebrado');
  });

  for (final section in [
    'Resumo',
    'Aplicações',
    'Sintomas',
    'Peso e medidas',
    'Catálogo'
  ]) {
    testWidgets('320dp com texto 2x sem estouro: $section', (tester) async {
      final diary =
          await mount(tester, size: const Size(320, 640), textScale: 2);
      final p = penCatalog.firstWhere((e) => e.commercialName == 'Saxenda');
      final pr = p.presentations.singleWhere((e) => e.id == 'p1176600320024');
      await diary.addPen(catalogProductId: p.id, catalogPresentationId: pr.id);
      await diary.addApplication(
          penId: diary.pens.single.id,
          at: _now.subtract(const Duration(days: 2)),
          doseAmount: 0.6,
          doseUnit: 'mg',
          site: InjectionSite.thighRight,
          note: 'observação longa para testar quebra de linha no cartão');
      await diary.addSymptom(
          at: _now.subtract(const Duration(days: 1)),
          name: 'Reação no local da aplicação',
          intensity: 3);
      await diary.addSymptom(
          at: _now.subtract(const Duration(hours: 3)),
          name: 'Náusea',
          intensity: 2);
      for (final (days, kg) in [(10, 90.0), (3, 88.5)]) {
        await diary.addBody(
            date: _now.subtract(Duration(days: days)),
            weightKg: kg,
            waistCm: kg + 10);
      }
      await tester.pumpAndSettle();
      await openSection(tester, section);
      expect(tester.takeException(), isNull);
    });
  }
}
