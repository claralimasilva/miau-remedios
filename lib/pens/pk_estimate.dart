/// Estimativa ILUSTRATIVA e RELATIVA de exposição após aplicações registradas.
///
/// NÃO é concentração medida no sangue, NÃO é faixa de confiança, NÃO prevê
/// efeito individual e NÃO recomenda dose nem horário de aplicação.
///
/// Usa um modelo simplificado de um compartimento com absorção de primeira
/// ordem e parâmetros documentados na bula (meia-vida e tempo até o pico).
/// Como as curvas com `tmaxMinHours` e `tmaxMaxHours` se cruzam ao longo do
/// tempo, e não há prova de envelope completo para valores intermediários de
/// `Tmax` ou múltiplas doses, os resultados são expostos como **cenários
/// extremos identificados** (`earlyPeak` e `latePeak`), nunca como intervalo
/// de confiança.
///
/// O cálculo individual permanece desativado até validação clínica.
/// A interface pode exibir um cenário genérico de uma unidade abstrata,
/// sem usar registros do diário.
library;

import 'dart:math' as math;

import 'pen_catalog.dart';

const pkIllustrativeDisclaimer =
    'Estimativa ilustrativa relativa dos cenários extremos de tempo até o pico '
    'documentados na bula. Não é faixa de confiança, não é concentração real '
    'no sangue, não prevê efeito individual e não recomenda dose nem horário '
    'de aplicação. Desativada até validação clínica documentada.';

const pkMaxEstimatePoints = 100000;

class PkDose {
  const PkDose(this.at, this.amount);
  final DateTime at;

  /// Dose informada pela pessoa, em qualquer unidade única (ex.: mg).
  final double amount;
}

class PkPoint {
  const PkPoint({
    required this.at,
    required this.earlyPeak,
    required this.latePeak,
  })  : assert(earlyPeak >= 0),
        assert(latePeak >= 0);

  final DateTime at;

  /// Cenário com o menor tempo até o pico documentado (`tmaxMinHours`).
  final double earlyPeak;

  /// Cenário com o maior tempo até o pico documentado (`tmaxMaxHours`).
  final double latePeak;

  /// Menor valor entre os dois cenários extremos neste instante (nunca
  /// invertido). Não representa limite inferior garantido para todos os
  /// valores intermediários de Tmax.
  double get low => math.min(earlyPeak, latePeak);

  /// Maior valor entre os dois cenários extremos neste instante (nunca
  /// invertido). Não representa limite superior garantido para todos os
  /// valores intermediários de Tmax.
  double get high => math.max(earlyPeak, latePeak);
}

class PkScenario {
  const PkScenario({
    required this.id,
    required this.label,
    required this.tmaxHours,
    required this.absorptionRatePerHour,
  });

  final String id;
  final String label;
  final double tmaxHours;
  final double absorptionRatePerHour;
}

class PkEstimate {
  const PkEstimate({
    required this.points,
    required this.referenceAmount,
    required this.halfLifeHours,
    required this.scenarios,
    this.isConfidenceInterval = false,
  });

  final List<PkPoint> points;

  /// 1,0 equivale ao pico de uma única aplicação com esta dose em cada
  /// cenário normalizado.
  final double referenceAmount;

  final double halfLifeHours;

  /// Cenários calculados explicitamente (extremos de Tmax da bula).
  final List<PkScenario> scenarios;

  /// Sempre `false`: os extremos de Tmax não formam faixa de confiança nem
  /// envelope comprovado para todo Tmax intermediário.
  final bool isConfidenceInterval;

  double get maxRelative => points.fold(0.0, (m, p) => math.max(m, p.high));
}

/// Taxa de absorção `ka` (1/h) tal que o pico ocorre em [tmaxHours], dada a
/// taxa de eliminação `ke`. Resolve `ln(ka/ke)/(ka-ke) = tmax` por bisseção
/// com expansão dinâmica do limite superior e verificação de convergência.
/// Devolve `double.nan` se os parâmetros forem inválidos ou sem solução.
double absorptionRateFor(double tmaxHours, double halfLifeHours) {
  if (!tmaxHours.isFinite ||
      !halfLifeHours.isFinite ||
      tmaxHours <= 0 ||
      halfLifeHours <= 0) {
    return double.nan;
  }
  final ke = math.ln2 / halfLifeHours;
  if (!ke.isFinite || ke <= 0) return double.nan;
  // O pico tende a 1/ke quando ka -> ke; tmax >= 1/ke não tem solução real.
  final maxPossibleTmax = 1 / ke;
  if (!maxPossibleTmax.isFinite || tmaxHours >= maxPossibleTmax) {
    return double.nan;
  }

  double f(double ka) => math.log(ka / ke) / (ka - ke) - tmaxHours;

  final loStart = ke * (1 + 1e-12);
  if (!loStart.isFinite || loStart <= ke) return double.nan;
  var lo = loStart;
  final fLo = f(lo);
  if (!fLo.isFinite || fLo < 0) return double.nan;

  var hi = ke * 2;
  var expanded = false;
  for (var i = 0; i < 100; i++) {
    if (!hi.isFinite) return double.nan;
    final fHi = f(hi);
    if (!fHi.isFinite) return double.nan;
    if (fHi <= 0) {
      expanded = true;
      break;
    }
    hi *= 2;
  }
  if (!expanded) return double.nan;

  for (var i = 0; i < 200; i++) {
    final mid = (lo + hi) / 2;
    if (mid == lo || mid == hi) break;
    final fMid = f(mid);
    if (!fMid.isFinite) return double.nan;
    // tmax diminui conforme ka cresce.
    if (fMid > 0) {
      lo = mid;
    } else {
      hi = mid;
    }
  }
  final ka = (lo + hi) / 2;
  final residual = f(ka);
  final tolerance = math.max(1e-6, tmaxHours * 1e-6);
  if (!ka.isFinite ||
      ka <= ke ||
      !residual.isFinite ||
      residual.abs() > tolerance) {
    return double.nan;
  }
  return ka;
}

double _unit(double t, double ka, double ke) {
  if (t <= 0 || !t.isFinite) return 0;
  final value = ka / (ka - ke) * (math.exp(-ke * t) - math.exp(-ka * t));
  if (!value.isFinite) return double.nan;
  // Evita ruído negativo minúsculo de ponto flutuante próximo de t = 0.
  return value < 0 ? 0 : value;
}

/// Pico de uma dose unitária (em unidades do modelo).
double _unitPeak(double ka, double ke) {
  final tPeak = math.log(ka / ke) / (ka - ke);
  return _unit(tPeak, ka, ke);
}

String _formatHours(double hours) {
  final rounded = hours == hours.roundToDouble()
      ? hours.toStringAsFixed(0)
      : hours.toStringAsFixed(1).replaceAll('.', ',');
  return '$rounded h';
}

/// Devolve `null` quando não há parâmetros válidos na bula, doses válidas,
/// intervalo/passo válidos ou convergência numérica. Nunca preenche parâmetros
/// ausentes nem devolve faixa invertida.
PkEstimate? estimateRelativeExposure({
  required PenPk? pk,
  required List<PkDose> doses,
  required DateTime from,
  required DateTime to,
  Duration step = const Duration(hours: 6),
}) {
  if (pk == null || !pk.supportsCurve || doses.isEmpty) return null;
  if (step <= Duration.zero || !to.isAfter(from)) return null;
  if (doses.any((d) => !d.amount.isFinite || d.amount <= 0)) return null;

  final spanMicros = to.difference(from).inMicroseconds;
  final stepMicros = step.inMicroseconds;
  if (stepMicros <= 0 || spanMicros < 0) return null;
  final estimatedPoints = (spanMicros ~/ stepMicros) + 1;
  if (estimatedPoints > pkMaxEstimatePoints) return null;

  final tmaxMin = pk.tmaxMinHours!;
  final tmaxMax = pk.tmaxMaxHours!;
  final kaEarly = absorptionRateFor(tmaxMin, pk.halfLifeHours);
  final kaLate = absorptionRateFor(tmaxMax, pk.halfLifeHours);
  if (!kaEarly.isFinite || !kaLate.isFinite) return null;

  final ke = math.ln2 / pk.halfLifeHours;
  if (!ke.isFinite || ke <= 0) return null;

  final reference = doses.map((d) => d.amount).reduce(math.max);
  if (!reference.isFinite || reference <= 0) return null;

  final peakEarly = _unitPeak(kaEarly, ke);
  final peakLate = _unitPeak(kaLate, ke);
  if (!peakEarly.isFinite ||
      peakEarly <= 0 ||
      !peakLate.isFinite ||
      peakLate <= 0) {
    return null;
  }

  final points = <PkPoint>[];
  for (var at = from; !at.isAfter(to); at = at.add(step)) {
    var early = 0.0;
    var late = 0.0;
    for (final dose in doses) {
      final t =
          at.difference(dose.at).inMicroseconds / Duration.microsecondsPerHour;
      if (t <= 0) continue;
      final share = dose.amount / reference;
      final uEarly = _unit(t, kaEarly, ke);
      final uLate = _unit(t, kaLate, ke);
      if (!uEarly.isFinite || !uLate.isFinite) return null;
      early += share * uEarly / peakEarly;
      late += share * uLate / peakLate;
    }
    if (!early.isFinite || !late.isFinite || early < 0 || late < 0) {
      return null;
    }
    points.add(PkPoint(at: at, earlyPeak: early, latePeak: late));
  }

  final scenarios = tmaxMin == tmaxMax
      ? <PkScenario>[
          PkScenario(
            id: 'tmax_unico',
            label: 'Cenário de pico em ${_formatHours(tmaxMin)}',
            tmaxHours: tmaxMin,
            absorptionRatePerHour: kaEarly,
          ),
        ]
      : <PkScenario>[
          PkScenario(
            id: 'pico_precoce',
            label: 'Cenário de pico precoce (${_formatHours(tmaxMin)})',
            tmaxHours: tmaxMin,
            absorptionRatePerHour: kaEarly,
          ),
          PkScenario(
            id: 'pico_tardio',
            label: 'Cenário de pico tardio (${_formatHours(tmaxMax)})',
            tmaxHours: tmaxMax,
            absorptionRatePerHour: kaLate,
          ),
        ];

  return PkEstimate(
    points: points,
    referenceAmount: reference,
    halfLifeHours: pk.halfLifeHours,
    scenarios: scenarios,
  );
}
