/// Estimativa TEÓRICA de exposição relativa após aplicações registradas.
///
/// Não é concentração medida no sangue e não prevê o que acontece em uma
/// pessoa. Usa um modelo de um compartimento com absorção de primeira ordem
/// e os parâmetros documentados na bula (meia-vida e tempo até o pico).
/// Como a bula traz o tempo até o pico como faixa, calcula-se uma faixa
/// (curva mínima e máxima). Sem parâmetros completos, não há curva.
library;

import 'dart:math' as math;

import 'pen_catalog.dart';

class PkDose {
  const PkDose(this.at, this.amount);
  final DateTime at;

  /// Dose informada pela pessoa, em qualquer unidade única (ex.: mg).
  final double amount;
}

class PkPoint {
  const PkPoint(this.at, this.low, this.high);
  final DateTime at;
  final double low;
  final double high;
}

class PkEstimate {
  const PkEstimate({required this.points, required this.referenceAmount});
  final List<PkPoint> points;

  /// 1,0 equivale ao pico de uma única aplicação com esta dose.
  final double referenceAmount;
  double get maxRelative =>
      points.fold(0.0, (m, p) => math.max(m, math.max(p.low, p.high)));
}

/// Taxa de absorção `ka` (1/h) tal que o pico ocorre em [tmaxHours], dada a
/// taxa de eliminação `ke`. Raiz de `ln(ka/ke)/(ka-ke) = tmax`, por bisseção.
double absorptionRateFor(double tmaxHours, double halfLifeHours) {
  final ke = math.ln2 / halfLifeHours;
  // O pico tende a 1/ke quando ka -> ke; tmax acima disso não existe.
  if (tmaxHours >= 1 / ke) return double.nan;
  double f(double ka) => math.log(ka / ke) / (ka - ke) - tmaxHours;
  var lo = ke * (1 + 1e-9), hi = ke * 1000;
  for (var i = 0; i < 200; i++) {
    final mid = (lo + hi) / 2;
    // tmax diminui conforme ka cresce.
    if (f(mid) > 0) {
      lo = mid;
    } else {
      hi = mid;
    }
  }
  return (lo + hi) / 2;
}

double _unit(double t, double ka, double ke) =>
    t <= 0 ? 0 : ka / (ka - ke) * (math.exp(-ke * t) - math.exp(-ka * t));

/// Pico de uma dose unitária (em unidades do modelo).
double _unitPeak(double ka, double ke) {
  final tPeak = math.log(ka / ke) / (ka - ke);
  return _unit(tPeak, ka, ke);
}

/// Devolve null quando não há como estimar: sem parâmetros completos na bula,
/// sem doses, ou dose não positiva. Nunca preenche parâmetros ausentes.
PkEstimate? estimateRelativeExposure({
  required PenPk? pk,
  required List<PkDose> doses,
  required DateTime from,
  required DateTime to,
  Duration step = const Duration(hours: 6),
}) {
  if (pk == null || !pk.supportsCurve || doses.isEmpty) return null;
  if (doses.any((d) => !d.amount.isFinite || d.amount <= 0)) return null;
  if (!to.isAfter(from)) return null;
  final kaLow = absorptionRateFor(pk.tmaxMinHours!, pk.halfLifeHours);
  final kaHigh = absorptionRateFor(pk.tmaxMaxHours!, pk.halfLifeHours);
  if (kaLow.isNaN || kaHigh.isNaN) return null;
  final ke = math.ln2 / pk.halfLifeHours;
  final reference = doses.map((d) => d.amount).reduce(math.max);
  final peakLow = _unitPeak(kaLow, ke);
  final peakHigh = _unitPeak(kaHigh, ke);
  final points = <PkPoint>[];
  for (var at = from; !at.isAfter(to); at = at.add(step)) {
    var low = 0.0, high = 0.0;
    for (final dose in doses) {
      final t = at.difference(dose.at).inMinutes / 60;
      if (t <= 0) continue;
      final share = dose.amount / reference;
      low += share * _unit(t, kaLow, ke) / peakLow;
      high += share * _unit(t, kaHigh, ke) / peakHigh;
    }
    points.add(PkPoint(at, low, high));
  }
  return PkEstimate(points: points, referenceAmount: reference);
}
