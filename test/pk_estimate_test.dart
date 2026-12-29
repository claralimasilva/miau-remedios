import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:remedios_da_clara/pens/pen_catalog.dart';
import 'package:remedios_da_clara/pens/pk_estimate.dart';

const _pk = PenPk(
  halfLifeHours: 13,
  tmaxMinHours: 11,
  tmaxMaxHours: 11,
  bioavailabilityPercent: 55,
  quote: 'teste',
);

final _t0 = DateTime(2026, 12, 1, 8);

void main() {
  test('ka reproduz o tempo até o pico documentado, inclusive extremos', () {
    for (final (tmax, half) in [
      (11.0, 13.0),
      (72.0, 120.0),
      (8.0, 120.0),
      (24.0, 168.0),
      (0.01, 168.0), // absorção muito rápida exigindo expansão dinâmica de hi
    ]) {
      final ka = absorptionRateFor(tmax, half);
      final ke = math.ln2 / half;
      expect(ka.isFinite, isTrue, reason: 'tmax=$tmax half=$half');
      expect(ka, greaterThan(ke), reason: 'tmax=$tmax half=$half');
      expect(math.log(ka / ke) / (ka - ke), closeTo(tmax, 1e-5),
          reason: 'tmax=$tmax half=$half');
    }
    // Parâmetros inválidos ou Tmax impossível para a meia-vida: NaN.
    for (final (tmax, half) in [
      (500.0, 13.0),
      (0.0, 13.0),
      (-1.0, 13.0),
      (10.0, 0.0),
      (10.0, -5.0),
      (double.nan, 13.0),
      (double.infinity, 13.0),
      (10.0, double.nan),
      (10.0, double.infinity),
    ]) {
      expect(absorptionRateFor(tmax, half).isNaN, isTrue,
          reason: 'tmax=$tmax half=$half');
    }
  });

  test('uma dose: pico relativo 1,0 no Tmax e cenário único identificado', () {
    final e = estimateRelativeExposure(
      pk: _pk,
      doses: [PkDose(_t0, 1)],
      from: _t0,
      to: _t0.add(const Duration(hours: 120)),
      step: const Duration(hours: 1),
    )!;
    expect(e.isConfidenceInterval, isFalse);
    expect(e.scenarios, hasLength(1));
    expect(e.scenarios.single.id, 'tmax_unico');
    PkPoint at(int h) => e.points[h];
    expect(at(0).earlyPeak, 0);
    expect(at(0).latePeak, 0);
    expect(at(11).earlyPeak, closeTo(1, 1e-3));
    expect(at(11).latePeak, closeTo(1, 1e-3));
    expect(at(10).low, lessThan(at(11).low));
    expect(at(12).low, lessThan(at(11).low));
    expect(at(120).high, lessThan(0.01));
    expect(e.maxRelative, closeTo(1, 1e-3));
    expect(e.referenceAmount, 1);
  });

  test('cruzamento de curvas: sem inversão de low/high e cenários nomeados',
      () {
    for (final name in ['Mounjaro', 'Ozempic', 'Extensior', 'Victoza']) {
      final pk = penCatalog.firstWhere((p) => p.commercialName == name).pk!;
      final e = estimateRelativeExposure(
        pk: pk,
        doses: [PkDose(_t0, 1)],
        from: _t0,
        to: _t0.add(Duration(hours: (pk.halfLifeHours * 3).ceil())),
        step: const Duration(hours: 1),
      )!;
      expect(e.isConfidenceInterval, isFalse, reason: name);
      expect(e.scenarios.map((s) => s.id), ['pico_precoce', 'pico_tardio'],
          reason: name);

      var earlyAboveLate = false;
      var lateAboveEarly = false;
      for (final p in e.points) {
        expect(p.low, lessThanOrEqualTo(p.high), reason: '$name @ ${p.at}');
        expect(p.low, math.min(p.earlyPeak, p.latePeak),
            reason: '$name @ ${p.at}');
        expect(p.high, math.max(p.earlyPeak, p.latePeak),
            reason: '$name @ ${p.at}');
        if (p.earlyPeak > p.latePeak + 1e-4) earlyAboveLate = true;
        if (p.latePeak > p.earlyPeak + 1e-4) lateAboveEarly = true;
      }
      // Prova real de cruzamento entre os cenários extremos.
      expect(earlyAboveLate, isTrue, reason: '$name early > late');
      expect(lateAboveEarly, isTrue, reason: '$name late > early');
    }
  });

  test('doses registradas sintéticas: superposição, ordem e sem inversão', () {
    final week = _t0.add(const Duration(days: 7));
    const pk = PenPk(
        halfLifeHours: 168,
        tmaxMinHours: 24,
        tmaxMaxHours: 72,
        bioavailabilityPercent: 89,
        quote: 'teste');
    final single = estimateRelativeExposure(
        pk: pk,
        doses: [PkDose(_t0, 1)],
        from: _t0,
        to: week.add(const Duration(days: 7)),
        step: const Duration(hours: 12))!;
    final repeated = estimateRelativeExposure(
        pk: pk,
        doses: [PkDose(_t0, 1), PkDose(week, 1)],
        from: _t0,
        to: week.add(const Duration(days: 7)),
        step: const Duration(hours: 12))!;
    expect(repeated.referenceAmount, 1);
    for (final p in repeated.points) {
      expect(p.low, lessThanOrEqualTo(p.high));
      expect(p.earlyPeak, greaterThanOrEqualTo(0));
      expect(p.latePeak, greaterThanOrEqualTo(0));
    }
    // Após a segunda dose, o acúmulo supera uma única dose no mesmo instante.
    expect(repeated.points.last.earlyPeak,
        greaterThan(single.points.last.earlyPeak));
    expect(repeated.points.last.latePeak,
        greaterThan(single.points.last.latePeak));

    // Dose maior vira referência; a menor contribui proporcionalmente.
    final mixed = estimateRelativeExposure(
        pk: pk,
        doses: [PkDose(_t0, 2), PkDose(_t0, 1)],
        from: _t0,
        to: week,
        step: const Duration(hours: 12))!;
    expect(mixed.referenceAmount, 2);
    for (var i = 0; i < mixed.points.length; i++) {
      expect(mixed.points[i].earlyPeak,
          closeTo(1.5 * single.points[i].earlyPeak, 1e-9));
      expect(mixed.points[i].latePeak,
          closeTo(1.5 * single.points[i].latePeak, 1e-9));
    }
    // Aplicação futura em relação à janela não contribui.
    final later = estimateRelativeExposure(
        pk: pk,
        doses: [PkDose(week, 1)],
        from: _t0,
        to: week,
        step: const Duration(hours: 12))!;
    expect(later.maxRelative, 0);
  });

  test('sem parâmetros adequados ou limites válidos, não há curva', () {
    final doses = [PkDose(_t0, 1)];
    final to = _t0.add(const Duration(days: 3));
    expect(estimateRelativeExposure(pk: null, doses: doses, from: _t0, to: to),
        isNull);
    // Wegovy e Poviztra: bulas lidas sem Tmax.
    for (final name in ['Wegovy', 'Poviztra']) {
      final pk = penCatalog.firstWhere((p) => p.commercialName == name).pk!;
      expect(pk.supportsCurve, isFalse, reason: name);
      expect(estimateRelativeExposure(pk: pk, doses: doses, from: _t0, to: to),
          isNull,
          reason: name);
    }
    // Sem doses, dose inválida/não finita, intervalo invertido, step <= 0.
    expect(estimateRelativeExposure(pk: _pk, doses: [], from: _t0, to: to),
        isNull);
    expect(
        estimateRelativeExposure(
            pk: _pk, doses: [PkDose(_t0, 0)], from: _t0, to: to),
        isNull);
    expect(
        estimateRelativeExposure(
            pk: _pk, doses: [PkDose(_t0, -1)], from: _t0, to: to),
        isNull);
    expect(
        estimateRelativeExposure(
            pk: _pk, doses: [PkDose(_t0, double.nan)], from: _t0, to: to),
        isNull);
    expect(estimateRelativeExposure(pk: _pk, doses: doses, from: to, to: _t0),
        isNull);
    expect(
        estimateRelativeExposure(
            pk: _pk, doses: doses, from: _t0, to: to, step: Duration.zero),
        isNull);
    // Excesso de pontos (proteção contra passo minúsculo em janela longa).
    expect(
        estimateRelativeExposure(
            pk: _pk,
            doses: doses,
            from: _t0,
            to: _t0.add(const Duration(days: 10)),
            step: const Duration(seconds: 1)),
        isNull);
    // Biodisponibilidade inválida ou Tmax invertido/impossível.
    for (final odd in const [
      PenPk(
          halfLifeHours: 5,
          tmaxMinHours: 100,
          tmaxMaxHours: 100,
          bioavailabilityPercent: 50,
          quote: 'x'),
      PenPk(
          halfLifeHours: 13,
          tmaxMinHours: 12,
          tmaxMaxHours: 8,
          bioavailabilityPercent: 55,
          quote: 'x'),
      PenPk(
          halfLifeHours: 13,
          tmaxMinHours: 11,
          tmaxMaxHours: 11,
          bioavailabilityPercent: 120,
          quote: 'x'),
      PenPk(
          halfLifeHours: double.infinity,
          tmaxMinHours: 11,
          tmaxMaxHours: 11,
          bioavailabilityPercent: 55,
          quote: 'x'),
    ]) {
      expect(estimateRelativeExposure(pk: odd, doses: doses, from: _t0, to: to),
          isNull);
    }
  });

  test('aviso explicita que não é faixa de confiança nem orientação clínica',
      () {
    final text = pkIllustrativeDisclaimer.toLowerCase();
    expect(text, contains('não é faixa de confiança'));
    expect(text, contains('não é concentração real'));
    expect(text, contains('não prevê efeito individual'));
    expect(text, contains('não recomenda dose'));
    expect(text, contains('horário'));
  });
}
