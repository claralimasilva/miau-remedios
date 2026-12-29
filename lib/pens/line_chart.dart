import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

class ChartPoint {
  const ChartPoint(this.at, this.value);
  final DateTime at;
  final double value;
}

/// Gráfico de linhas simples, sem dependência externa. Uma faixa opcional
/// (mínimo e máximo) é desenhada atrás da linha.
class MiauLineChart extends StatelessWidget {
  const MiauLineChart({
    super.key,
    required this.points,
    required this.lineColor,
    required this.textColor,
    required this.gridColor,
    required this.semanticsLabel,
    this.bandLow,
    this.bandHigh,
    this.height = 170,
    this.valueFormat,
    this.timeFormat,
    this.dots = true,
    this.minY,
    this.maxY,
  });

  final List<ChartPoint> points;
  final List<ChartPoint>? bandLow;
  final List<ChartPoint>? bandHigh;
  final Color lineColor;
  final Color textColor;
  final Color gridColor;
  final String semanticsLabel;
  final double height;
  final String Function(double)? valueFormat;
  final String Function(DateTime)? timeFormat;
  final bool dots;
  final double? minY;
  final double? maxY;

  @override
  Widget build(BuildContext context) => Semantics(
        label: semanticsLabel,
        image: true,
        child: ExcludeSemantics(
          child: SizedBox(
            height: height,
            width: double.infinity,
            child: CustomPaint(
              painter: _ChartPainter(this),
            ),
          ),
        ),
      );
}

class _ChartPainter extends CustomPainter {
  _ChartPainter(this.c);
  final MiauLineChart c;

  @override
  void paint(Canvas canvas, Size size) {
    final all = [
      ...c.points,
      ...?c.bandLow,
      ...?c.bandHigh,
    ];
    if (all.isEmpty) return;
    const left = 44.0, bottom = 22.0, top = 8.0, right = 8.0;
    final plot =
        Rect.fromLTRB(left, top, size.width - right, size.height - bottom);
    if (plot.width <= 0 || plot.height <= 0) return;
    final minX = all.map((p) => p.at.millisecondsSinceEpoch).reduce(math.min);
    var maxX = all.map((p) => p.at.millisecondsSinceEpoch).reduce(math.max);
    if (maxX == minX) maxX = minX + 86400000;
    var lo = c.minY ?? all.map((p) => p.value).reduce(math.min);
    var hi = c.maxY ?? all.map((p) => p.value).reduce(math.max);
    if (c.minY == null && c.maxY == null) {
      final pad = (hi - lo).abs() < 1e-9
          ? math.max(1.0, hi.abs() * .05)
          : (hi - lo) * .12;
      lo -= pad;
      hi += pad;
    } else if ((hi - lo).abs() < 1e-9) {
      hi = lo + 1;
    }
    Offset at(ChartPoint p) => Offset(
          plot.left +
              (p.at.millisecondsSinceEpoch - minX) / (maxX - minX) * plot.width,
          plot.bottom - (p.value - lo) / (hi - lo) * plot.height,
        );
    final fmt =
        c.valueFormat ?? (v) => v.toStringAsFixed(1).replaceAll('.', ',');
    TextPainter text(String s, {TextAlign align = TextAlign.left}) =>
        TextPainter(
          text: TextSpan(
              text: s, style: TextStyle(color: c.textColor, fontSize: 10)),
          textDirection: TextDirection.ltr,
          textAlign: align,
        )..layout();

    final grid = Paint()
      ..color = c.gridColor
      ..strokeWidth = 1;
    for (var i = 0; i < 3; i++) {
      final y = plot.top + plot.height * i / 2;
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), grid);
      final label = text(fmt(hi - (hi - lo) * i / 2));
      label.paint(
          canvas, Offset(plot.left - label.width - 4, y - label.height / 2));
    }
    final df = DateFormat('dd/MM');
    final timeFmt = c.timeFormat ?? df.format;
    final first = text(timeFmt(DateTime.fromMillisecondsSinceEpoch(minX)));
    final last = text(timeFmt(DateTime.fromMillisecondsSinceEpoch(maxX)));
    first.paint(canvas, Offset(plot.left, plot.bottom + 5));
    last.paint(canvas, Offset(plot.right - last.width, plot.bottom + 5));

    if (c.bandLow != null && c.bandHigh != null && c.bandLow!.length > 1) {
      final path = Path()
        ..moveTo(at(c.bandHigh!.first).dx, at(c.bandHigh!.first).dy);
      for (final p in c.bandHigh!.skip(1)) {
        path.lineTo(at(p).dx, at(p).dy);
      }
      for (final p in c.bandLow!.reversed) {
        path.lineTo(at(p).dx, at(p).dy);
      }
      path.close();
      canvas.drawPath(
          path, Paint()..color = c.lineColor.withValues(alpha: .22));
      final edge = Paint()
        ..color = c.lineColor.withValues(alpha: .7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2;
      for (final series in [c.bandLow!, c.bandHigh!]) {
        final line = Path()..moveTo(at(series.first).dx, at(series.first).dy);
        for (final p in series.skip(1)) {
          line.lineTo(at(p).dx, at(p).dy);
        }
        canvas.drawPath(line, edge);
      }
    }
    if (c.points.isNotEmpty) {
      final paint = Paint()
        ..color = c.lineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeJoin = StrokeJoin.round;
      final line = Path()..moveTo(at(c.points.first).dx, at(c.points.first).dy);
      for (final p in c.points.skip(1)) {
        line.lineTo(at(p).dx, at(p).dy);
      }
      canvas.drawPath(line, paint);
      if (c.dots) {
        final fill = Paint()..color = c.lineColor;
        for (final p in c.points) {
          canvas.drawCircle(at(p), 3.2, fill);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.c.points != c.points ||
      old.c.bandLow != c.bandLow ||
      old.c.bandHigh != c.bandHigh ||
      old.c.lineColor != c.lineColor ||
      old.c.textColor != c.textColor ||
      old.c.timeFormat != c.timeFormat;
}
