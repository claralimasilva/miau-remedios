import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:remedios_da_clara/pens/pen_catalog.dart';
import 'package:remedios_da_clara/pens/pen_models.dart';
import 'package:remedios_da_clara/pens/pen_report.dart';
import 'package:remedios_da_clara/pens/pen_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _now = DateTime(2026, 12, 25, 12);

PenStore newStore() => PenStore(now: () => _now);

Future<PenStore> loaded([Map<String, Object> initial = const {}]) async {
  SharedPreferences.setMockInitialValues(initial);
  final s = newStore();
  await s.load();
  return s;
}

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));

  test('registra aplicação com dose informada, data, hora e local', () async {
    final s = await loaded();
    final pen = await s.addPen(customName: 'Minha caneta');
    final at = DateTime(2026, 12, 20, 21, 30);
    final a = await s.addApplication(
        penId: pen.id,
        at: at,
        doseAmount: 0.5,
        doseUnit: 'mg',
        site: InjectionSite.thighLeft,
        note: ' sem intercorrências ');
    expect(a.doseLabel, '0,5 mg');
    expect(a.note, 'sem intercorrências');
    final reloaded = newStore();
    await reloaded.load();
    expect(reloaded.applications.single.at, at);
    expect(reloaded.applications.single.site, InjectionSite.thighLeft);
    expect(reloaded.applications.single.doseAmount, 0.5);
    expect(reloaded.pens.single.name, 'Minha caneta');
  });

  test('valida: dose, unidade, futuro, caneta inexistente', () async {
    final s = await loaded();
    final pen = await s.addPen(customName: 'X');
    Future<void> add(
            {double dose = 1, String unit = 'mg', DateTime? at, int? id}) =>
        s.addApplication(
            penId: id ?? pen.id,
            at: at ?? _now.subtract(const Duration(hours: 1)),
            doseAmount: dose,
            doseUnit: unit,
            site: InjectionSite.abdomen);
    await expectLater(add(dose: 0), throwsArgumentError);
    await expectLater(add(dose: -1), throwsArgumentError);
    await expectLater(add(dose: double.nan), throwsArgumentError);
    await expectLater(add(unit: ' '), throwsArgumentError);
    await expectLater(
        add(at: _now.add(const Duration(minutes: 1))), throwsArgumentError);
    await expectLater(add(id: 999), throwsArgumentError);
    expect(s.applications, isEmpty);
    await expectLater(s.addPen(), throwsArgumentError);
  });

  test(
      'estoque em aplicações desconta 1 e devolve ao excluir; em canetas não mexe',
      () async {
    final s = await loaded();
    final pen = await s.addPen(customName: 'X');
    await s.setStock(pen.id, 3, StockUnit.applications);
    final a = await s.addApplication(
        penId: pen.id,
        at: _now.subtract(const Duration(days: 1)),
        doseAmount: 1,
        doseUnit: 'mg',
        site: InjectionSite.abdomen);
    expect(s.penById(pen.id)!.stock, 2);
    await s.removeApplication(a.id);
    expect(s.penById(pen.id)!.stock, 3);

    await s.setStock(pen.id, 2, StockUnit.pens);
    await s.addApplication(
        penId: pen.id,
        at: _now.subtract(const Duration(days: 1)),
        doseAmount: 1,
        doseUnit: 'mg',
        site: InjectionSite.abdomen);
    expect(s.penById(pen.id)!.stock, 2);
    await expectLater(
        s.setStock(pen.id, -1, StockUnit.pens), throwsArgumentError);
    // Zero no estoque informado aparece como aviso.
    await s.setStock(pen.id, 0, StockUnit.pens);
    expect(s.outOfStock.single.id, pen.id);
  });

  test('sintomas: intensidade 1 a 5; peso e medidas com limites', () async {
    final s = await loaded();
    final at = _now.subtract(const Duration(hours: 2));
    await s.addSymptom(at: at, name: ' Náusea ', intensity: 3);
    expect(s.symptoms.single.name, 'Náusea');
    await expectLater(
        s.addSymptom(at: at, name: 'x', intensity: 0), throwsArgumentError);
    await expectLater(
        s.addSymptom(at: at, name: 'x', intensity: 6), throwsArgumentError);
    await expectLater(
        s.addSymptom(at: at, name: ' ', intensity: 2), throwsArgumentError);
    await expectLater(
        s.addSymptom(
            at: _now.add(const Duration(days: 1)), name: 'x', intensity: 2),
        throwsArgumentError);

    await s.addBody(date: at, weightKg: 82.4, waistCm: 91);
    expect(s.body.single.weightKg, 82.4);
    await expectLater(s.addBody(date: at), throwsArgumentError);
    await expectLater(s.addBody(date: at, weightKg: 5), throwsArgumentError);
    await expectLater(s.addBody(date: at, waistCm: 1000), throwsArgumentError);
    expect(s.body, hasLength(1));
  });

  test('não toca nas outras preferências nem apaga dados existentes', () async {
    final s = await loaded({
      'medications_v1': '[{"id":1}]',
      'dose_history_v1': '[]',
      'miau_coins_v1': 40,
      'profile_name_v1': 'Clara',
    });
    final pen = await s.addPen(customName: 'X');
    await s.removePen(pen.id);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('medications_v1'), '[{"id":1}]');
    expect(prefs.getString('dose_history_v1'), '[]');
    expect(prefs.getInt('miau_coins_v1'), 40);
    expect(prefs.getString('profile_name_v1'), 'Clara');
    expect(
        prefs.getKeys(), containsAll(['medications_v1', PenStore.storageKey]));
  });

  test('dados ilegíveis são preservados: nada é sobrescrito', () async {
    final s = await loaded({PenStore.storageKey: '{quebrado'});
    expect(s.loadFailed, isTrue);
    expect(s.pens, isEmpty);
    await expectLater(s.addPen(customName: 'X'), throwsStateError);
    await expectLater(
        s.addSymptom(at: _now, name: 'x', intensity: 1), throwsStateError);
    expect(s.pens, isEmpty);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(PenStore.storageKey), '{quebrado');
  });

  test('linhas inválidas são ignoradas; as válidas permanecem', () async {
    final good = PenApplication(
        id: 5,
        penId: 1,
        at: DateTime(2026, 12, 1),
        doseAmount: 1,
        doseUnit: 'mg',
        site: InjectionSite.abdomen);
    final s = await loaded({
      PenStore.storageKey: jsonEncode({
        'version': 1,
        'pens': [
          {'id': 1, 'customName': 'A'},
          {'id': 'x'},
          'lixo',
        ],
        'applications': [
          good.toJson(),
          {...good.toJson(), 'id': 6, 'doseAmount': -2},
          {...good.toJson(), 'id': 7, 'site': 'desconhecido'},
          {...good.toJson(), 'id': 8, 'at': 'ontem'},
        ],
        'symptoms': [
          {
            'id': 1,
            'at': '2026-12-01T10:00:00',
            'name': 'Náusea',
            'intensity': 9
          },
        ],
        'body': [
          {'id': 2, 'date': '2026-12-01T00:00:00', 'weightKg': 1.0},
        ],
      })
    });
    expect(s.loadFailed, isFalse);
    expect(s.pens.single.name, 'A');
    expect(s.applications.single.id, 5);
    expect(s.symptoms, isEmpty);
    expect(s.body, isEmpty);
  });

  test('catálogo: vínculo só com IDs coerentes; personalizado preservado',
      () async {
    final p = penCatalog.firstWhere((e) => e.commercialName == 'Saxenda');
    final pr = p.presentations.first;
    final s = await loaded();
    final linked =
        await s.addPen(catalogProductId: p.id, catalogPresentationId: pr.id);
    expect(linked.isCustom, isFalse);
    expect(linked.name, 'Saxenda');
    expect(linked.ingredient, p.activeIngredient);
    final custom = await s.addPen(customName: 'Outra', customIngredient: 'x');
    expect(custom.isCustom, isTrue);
    expect(custom.pk, isNull);
    // ID de apresentação adulterado: vira personalizada, sem nome do catálogo.
    final tampered = PenSetup.fromJson({
      ...linked.toJson(),
      'catalogPresentationId': 'inventado',
    })!;
    expect(tampered.isCustom, isTrue);
    expect(tampered.name, linked.customName);
  });

  test('excluir caneta remove suas aplicações, não sintomas nem medidas',
      () async {
    final s = await loaded();
    final pen = await s.addPen(customName: 'X');
    final other = await s.addPen(customName: 'Y');
    for (final id in [pen.id, other.id]) {
      await s.addApplication(
          penId: id,
          at: _now.subtract(const Duration(days: 1)),
          doseAmount: 1,
          doseUnit: 'mg',
          site: InjectionSite.abdomen);
    }
    await s.addSymptom(
        at: _now.subtract(const Duration(hours: 1)), name: 'x', intensity: 1);
    await s.addBody(
        date: _now.subtract(const Duration(hours: 1)), weightKg: 80);
    await s.removePen(pen.id);
    expect(s.applications.single.penId, other.id);
    expect(s.symptoms, hasLength(1));
    expect(s.body, hasLength(1));
  });

  group('relatório', () {
    test('CSV traz o que foi registrado, fontes e aviso; neutraliza fórmulas',
        () async {
      final p = penCatalog.firstWhere((e) => e.commercialName == 'Mounjaro');
      final s = await loaded();
      final pen = await s.addPen(
          catalogProductId: p.id,
          catalogPresentationId: p.presentations.first.id);
      await s.addApplication(
          penId: pen.id,
          at: DateTime(2026, 12, 20, 21, 30),
          doseAmount: 5,
          doseUnit: 'mg',
          site: InjectionSite.armRight,
          note: '=cmd');
      await s.addSymptom(
          at: DateTime(2026, 12, 21, 8), name: 'Náusea', intensity: 2);
      await s.addBody(
          date: DateTime(2026, 12, 22), weightKg: 90.5, waistCm: 100);
      final bytes =
          buildPenReportCsv(PenReportData.fromStore(s, generatedAt: _now));
      expect(bytes.take(3), [0xEF, 0xBB, 0xBF]); // BOM UTF-8 para planilhas
      final csv = utf8.decode(bytes);
      expect(csv, contains('20/12/2026'));
      expect(csv, contains('21:30'));
      expect(csv, contains('5 mg'));
      expect(csv, contains('Braço direito'));
      expect(csv, contains('Náusea'));
      expect(csv, contains('90,5'));
      expect(csv, contains('Registro 1.1260.0202'));
      expect(csv, contains('consultado em 25/12/2026'));
      expect(csv, contains('não calcula, recomenda nem ajusta'));
      expect(csv, contains('"\'=cmd"'));
      expect(csv, isNot(contains('"=cmd"')));
    });

    test('período recorta aplicações, sintomas e medidas', () async {
      final s = await loaded();
      final pen = await s.addPen(customName: 'X');
      for (final d in [1, 40]) {
        await s.addApplication(
            penId: pen.id,
            at: _now.subtract(Duration(days: d)),
            doseAmount: 1,
            doseUnit: 'mg',
            site: InjectionSite.abdomen);
      }
      final data = PenReportData.fromStore(s,
          generatedAt: _now,
          from: _now.subtract(const Duration(days: 29)),
          to: _now);
      expect(data.applications, hasLength(1));
      expect(PenReportData.fromStore(s, generatedAt: _now).applications,
          hasLength(2));
    });

    test('PDF é gerado', () async {
      final s = await loaded();
      final pen = await s.addPen(customName: 'X');
      await s.addApplication(
          penId: pen.id,
          at: _now.subtract(const Duration(days: 1)),
          doseAmount: 1,
          doseUnit: 'mg',
          site: InjectionSite.abdomen);
      final bytes = await buildPenReportPdf(
          PenReportData.fromStore(s, generatedAt: _now));
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    });
  });
}
