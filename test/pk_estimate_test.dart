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
  test('ka reproduz o tempo até o pico documentado', () {
    for (final (tmax, half) in [
      (11.0, 13.0),
      (72.0, 120.0),
      (8.0, 120.0),
      (24.0, 168.0)
    ]) {
      final ka = absorptionRateFor(tmax, half);
      final ke = math.ln2 / half;
      expect(math.log(ka / ke) / (ka - ke), closeTo(tmax, 1e-6));
    }
    // Tempo até o pico impossível para a meia-vida: sem solução.
    expect(absorptionRateFor(500, 13).isNaN, isTrue);
  });

  test('uma dose: pico relativo 1,0 no Tmax e decaimento depois', () {
    final e = estimateRelativeExposure(
      pk: _pk,
      doses: [PkDose(_t0, 1)],
      from: _t0,
      to: _t0.add(const Duration(hours: 120)),
      step: const Duration(hours: 1),
    )!;
    PkPoint at(int h) => e.points[h];
    expect(at(0).low, 0);
    expect(at(11).low, closeTo(1, 1e-3));
    expect(at(11).high, closeTo(1, 1e-3)); // faixa degenerada (Tmax único)
    expect(at(10).low, lessThan(at(11).low));
    expect(at(12).low, lessThan(at(11).low));
    // Muito depois do pico, cai: a cada meia-vida, ~metade.
    expect(at(120).low, lessThan(0.01));
    expect(e.maxRelative, closeTo(1, 1e-3));
    expect(e.referenceAmount, 1);
  });

  test('faixa de Tmax: curva mínima e máxima diferem, pico 1,0 em cada', () {
    const pk = PenPk(
        halfLifeHours: 120,
        tmaxMinHours: 8,
        tmaxMaxHours: 72,
        bioavailabilityPercent: 80,
        quote: 'teste');
    final e = estimateRelativeExposure(
      pk: pk,
      doses: [PkDose(_t0, 5)],
      from: _t0,
      to: _t0.add(const Duration(days: 14)),
      step: const Duration(hours: 1),
    )!;
    // Em 8 h a curva de pico precoce está no máximo e a tardia ainda sobe.
    expect(e.points[8].low, closeTo(1, 1e-3));
    expect(e.points[8].high, lessThan(0.5));
    expect(e.points[72].high, closeTo(1, 1e-3));
  });

  test('superposição proporcional à dose informada', () {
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
        to: week,
        step: const Duration(hours: 12))!;
    final double = estimateRelativeExposure(
        pk: pk,
        doses: [PkDose(_t0, 1), PkDose(_t0, 1)],
        from: _t0,
        to: week,
        step: const Duration(hours: 12))!;
    for (var i = 0; i < single.points.length; i++) {
      expect(double.points[i].low, closeTo(2 * single.points[i].low, 1e-9));
    }
    // Dose maior vira a referência; a menor contribui proporcionalmente.
    final mixed = estimateRelativeExposure(
        pk: pk,
        doses: [PkDose(_t0, 2), PkDose(_t0, 1)],
        from: _t0,
        to: week,
        step: const Duration(hours: 12))!;
    expect(mixed.referenceAmount, 2);
    for (var i = 0; i < mixed.points.length; i++) {
      expect(mixed.points[i].low, closeTo(1.5 * single.points[i].low, 1e-9));
    }
    // Aplicação futura em relação ao ponto não contribui.
    final later = estimateRelativeExposure(
        pk: pk,
        doses: [PkDose(week, 1)],
        from: _t0,
        to: week,
        step: const Duration(hours: 12))!;
    expect(later.maxRelative, 0);
  });

  test('sem parâmetros adequados ou dados válidos, não há curva', () {
    final doses = [PkDose(_t0, 1)];
    final to = _t0.add(const Duration(days: 3));
    expect(estimateRelativeExposure(pk: null, doses: doses, from: _t0, to: to),
        isNull);
    // Wegovy: bula lida sem Tmax.
    final wegovy =
        penCatalog.firstWhere((p) => p.commercialName == 'Wegovy').pk;
    expect(wegovy!.supportsCurve, isFalse);
    expect(
        estimateRelativeExposure(pk: wegovy, doses: doses, from: _t0, to: to),
        isNull);
    // Sem doses, dose inválida, intervalo invertido.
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
    expect(estimateRelativeExposure(pk: _pk, doses: doses, from: to, to: _t0),
        isNull);
    // Tmax impossível para a meia-vida informada.
    const odd = PenPk(
        halfLifeHours: 5,
        tmaxMinHours: 100,
        tmaxMaxHours: 100,
        bioavailabilityPercent: 50,
        quote: 'x');
    expect(estimateRelativeExposure(pk: odd, doses: doses, from: _t0, to: to),
        isNull);
  });
}
