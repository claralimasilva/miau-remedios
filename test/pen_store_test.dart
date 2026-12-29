import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:remedios_da_clara/pens/pen_catalog.dart';
import 'package:remedios_da_clara/pens/pen_models.dart';
import 'package:remedios_da_clara/pens/pen_report.dart';
import 'package:remedios_da_clara/pens/pen_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

final _now = DateTime(2026, 12, 25, 12);

PenStore newStore() => PenStore(now: () => _now);

Future<PenStore> loaded([Map<String, Object> initial = const {}]) async {
  SharedPreferences.setMockInitialValues(initial);
  final s = newStore();
  await s.load();
  return s;
}

class _ControllablePrefsPlatform extends SharedPreferencesStorePlatform {
  _ControllablePrefsPlatform([Map<String, Object> initial = const {}])
      : _values = Map<String, Object>.of(initial);

  final Map<String, Object> _values;
  bool failNextSetString = false;
  bool throwOnNextSetString = false;
  Completer<void>? gate;

  @override
  Future<Map<String, Object>> getAll() async => Map<String, Object>.of(_values);

  @override
  Future<bool> clear() async {
    _values.clear();
    return true;
  }

  @override
  Future<bool> remove(String key) async {
    _values.remove(key);
    return true;
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (gate != null) await gate!.future;
    if (throwOnNextSetString) {
      throwOnNextSetString = false;
      throw StateError('Falha simulada de disco');
    }
    if (failNextSetString) {
      failNextSetString = false;
      return false;
    }
    _values[key] = value;
    return true;
  }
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
    expect(a.stockDeductedUnit, StockUnit.applications);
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
    // Aplicações não aceitam fração.
    await expectLater(
        s.setStock(pen.id, 1.5, StockUnit.applications), throwsArgumentError);
    // Canetas aceitam fração sem arredondamento na formatação.
    await s.setStock(pen.id, 1.25, StockUnit.pens);
    expect(formatStockNumber(s.penById(pen.id)!.stock!), '1,25');
    // Zero no estoque informado aparece como aviso.
    await s.setStock(pen.id, 0, StockUnit.pens);
    expect(s.outOfStock.single.id, pen.id);
  });

  test('excluir aplicação após troca de unidade não altera novo estoque',
      () async {
    final s = await loaded();
    final pen = await s.addPen(customName: 'X');
    await s.setStock(pen.id, 4, StockUnit.applications);
    final a = await s.addApplication(
        penId: pen.id,
        at: _now.subtract(const Duration(days: 1)),
        doseAmount: 1,
        doseUnit: 'mg',
        site: InjectionSite.abdomen);
    expect(s.penById(pen.id)!.stock, 3);

    // Troca de unidade para canetas.
    await s.setStock(pen.id, 2, StockUnit.pens);
    expect(a.canRestoreStockFor(s.penById(pen.id)), isFalse);
    await s.removeApplication(a.id);
    expect(s.penById(pen.id)!.stock, 2);
    expect(s.penById(pen.id)!.stockUnit, StockUnit.pens);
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

  test('gravação antes de carregar é bloqueada e tipo ilegível não é apagado',
      () async {
    SharedPreferences.setMockInitialValues({PenStore.storageKey: 42});
    final s = newStore();
    await expectLater(s.addPen(customName: 'Nova'), throwsStateError);
    final first = s.load();
    final second = s.load();
    expect(identical(first, second), isTrue);
    await first;
    expect(s.loadFailed, isTrue);
    expect(s.isLoaded, isTrue);
    expect(s.isLoading, isFalse);
    await expectLater(s.addPen(customName: 'Nova'), throwsStateError);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt(PenStore.storageKey), 42);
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

  test('versão desconhecida é preservada e bloqueia sobrescrita', () async {
    final raw = jsonEncode({
      'version': 99,
      'pens': [
        {'id': 1, 'customName': 'Futuro'}
      ],
      'applications': [],
      'symptoms': [],
      'body': [],
    });
    final s = await loaded({PenStore.storageKey: raw});
    expect(s.loadFailed, isTrue);
    expect(s.loadErrorMessage, contains('versão desconhecida'));
    expect(s.pens, isEmpty);
    await expectLater(s.addPen(customName: 'Nova'), throwsStateError);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(PenStore.storageKey), raw);
  });

  test('dados parciais/corrompidos preservam original e bloqueiam sobrescrita',
      () async {
    final good = PenApplication(
        id: 5,
        penId: 1,
        at: DateTime(2026, 12, 1),
        doseAmount: 1,
        doseUnit: 'mg',
        site: InjectionSite.abdomen);
    final raw = jsonEncode({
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
    });
    final s = await loaded({PenStore.storageKey: raw});
    expect(s.loadFailed, isTrue);
    expect(s.pens.single.name, 'A');
    expect(s.applications.single.id, 5);
    expect(s.symptoms, isEmpty);
    expect(s.body, isEmpty);
    await expectLater(s.addPen(customName: 'B'), throwsStateError);
    await expectLater(s.removeApplication(5), throwsStateError);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(PenStore.storageKey), raw);
  });

  test('estoque fracionário inconsistente em aplicações bloqueia sobrescrita',
      () async {
    final raw = jsonEncode({
      'version': 1,
      'pens': [
        {
          'id': 1,
          'customName': 'Legada',
          'stock': 0.5,
          'stockUnit': 'applications',
        }
      ],
      'applications': [],
      'symptoms': [],
      'body': [],
    });
    final s = await loaded({PenStore.storageKey: raw});
    expect(s.loadFailed, isTrue);
    await expectLater(s.setStock(1, 2, StockUnit.pens), throwsStateError);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(PenStore.storageKey), raw);
  });

  test('só notifica UI após confirmar gravação e faz rollback em falha',
      () async {
    final originalPlatform = SharedPreferencesStorePlatform.instance;
    final fake = _ControllablePrefsPlatform();
    SharedPreferencesStorePlatform.instance = fake;
    addTearDown(
        () => SharedPreferencesStorePlatform.instance = originalPlatform);

    final s = newStore();
    await s.load();
    var notifications = 0;
    s.addListener(() => notifications++);

    // Pausa gravação: não pode notificar antes de concluir.
    fake.gate = Completer<void>();
    final pending = s.addPen(customName: 'Confirmada');
    await Future<void>.delayed(Duration.zero);
    expect(notifications, 0);
    fake.gate!.complete();
    fake.gate = null;
    final created = await pending;
    expect(notifications, 1);
    expect(s.pens.single.id, created.id);

    // Falha retornando false: rollback e sem notificação.
    fake.failNextSetString = true;
    await expectLater(
        s.setStock(created.id, 3, StockUnit.applications), throwsStateError);
    expect(notifications, 1);
    expect(s.penById(created.id)!.stock, isNull);

    // Falha lançando exceção: rollback e sem notificação.
    fake.throwOnNextSetString = true;
    await expectLater(s.addPen(customName: 'Nao Salva'), throwsStateError);
    expect(notifications, 1);
    expect(s.pens, hasLength(1));
  });

  test('catálogo: PenStore bloqueia apresentações não verificadas', () async {
    final s = await loaded();
    final saxenda = penCatalog.firstWhere((e) => e.commercialName == 'Saxenda');
    final verifiedPr =
        saxenda.presentations.singleWhere((pr) => pr.id == 'p1176600320024');
    final unverifiedPr =
        saxenda.presentations.singleWhere((pr) => pr.id == 'p1176600320016');
    final mounjaro =
        penCatalog.firstWhere((e) => e.commercialName == 'Mounjaro');

    // Apresentações não verificadas são recusadas no PenStore.
    await expectLater(
      s.addPen(
          catalogProductId: saxenda.id, catalogPresentationId: unverifiedPr.id),
      throwsArgumentError,
    );
    await expectLater(
      s.addPen(
          catalogProductId: mounjaro.id,
          catalogPresentationId: mounjaro.presentations.first.id),
      throwsArgumentError,
    );
    await expectLater(
      s.addPen(catalogProductId: saxenda.id),
      throwsArgumentError,
    );
    await expectLater(
      s.addPen(
          catalogProductId: saxenda.id, catalogPresentationId: 'inventado'),
      throwsArgumentError,
    );
    expect(s.pens, isEmpty);

    // Apresentação verificada e personalizado funcionam normalmente.
    final linked = await s.addPen(
        catalogProductId: saxenda.id, catalogPresentationId: verifiedPr.id);
    expect(linked.isCustom, isFalse);
    expect(linked.name, 'Saxenda');
    expect(linked.ingredient, saxenda.activeIngredient);
    final custom = await s.addPen(customName: 'Outra', customIngredient: 'x');
    expect(custom.isCustom, isTrue);
    expect(custom.pk, isNull);
    // ID de apresentação adulterado em JSON lido: vira personalizada, sem nome do catálogo.
    final tampered = PenSetup.fromJson({
      ...linked.toJson(),
      'catalogPresentationId': 'inventado',
    })!;
    expect(tampered.isCustom, isTrue);
    expect(tampered.name, linked.customName);
  });

  test('Mounjaro 7,5 e 10 mg vinculam códigos distintos; não gravam aplicação',
      () async {
    final s = await loaded();
    final a = await s.addPen(
        catalogProductId: 'mounjaro-112600202',
        catalogPresentationId: 'p1126002020063');
    final b = await s.addPen(
        catalogProductId: 'mounjaro-112600202',
        catalogPresentationId: 'p1126002020081');
    expect(a.presentation, contains('7,5 mg por caneta'));
    expect(b.presentation, contains('10 mg por caneta'));
    expect(s.applications, isEmpty);
    expect(a.stock, isNull);
    expect(b.stock, isNull);
    await expectLater(
        s.addPen(
            catalogProductId: 'mounjaro-112600202',
            catalogPresentationId: 'p1126002020055'),
        throwsArgumentError);
    await s.setStock(a.id, 2, StockUnit.applications);
    final at = _now.subtract(const Duration(days: 3, hours: 1));
    await s.addApplication(
      penId: a.id,
      at: at,
      doseAmount: 7.5,
      doseUnit: 'mg',
      site: InjectionSite.abdomen,
    );
    final restored = newStore();
    await restored.load();
    expect(restored.applications.single.at, at);
    expect(restored.applications.single.penId, a.id);
    expect(restored.penById(a.id)!.stock, 1);
    expect(restored.penById(b.id)!.stock, isNull);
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
      final p = penCatalog.firstWhere((e) => e.commercialName == 'Saxenda');
      final pr = p.presentations.singleWhere((e) => e.id == 'p1176600320024');
      final s = await loaded();
      final pen =
          await s.addPen(catalogProductId: p.id, catalogPresentationId: pr.id);
      await s.addApplication(
          penId: pen.id,
          at: DateTime(2026, 12, 20, 21, 30),
          doseAmount: 0.6,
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
      expect(csv, contains('0,6 mg'));
      expect(csv, contains('Braço direito'));
      expect(csv, contains('Náusea'));
      expect(csv, contains('90,5'));
      expect(csv, contains('Registro 1.1766.0032'));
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
