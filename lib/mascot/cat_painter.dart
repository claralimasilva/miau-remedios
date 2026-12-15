part of '../main.dart';

class CatFace extends StatelessWidget {
  const CatFace({super.key, this.size = 64, this.skinId, this.accessoryId});
  final double size;
  final String? skinId;
  final String? accessoryId;
  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: CatPainter(
            skinId: skinId ?? store.equippedSkin,
            accessoryId: accessoryId ?? store.equippedItem,
          ),
        ),
      );
}

class CatPainter extends CustomPainter {
  const CatPainter({this.skinId = 'default', this.accessoryId = 'default'});
  final String skinId;
  final String accessoryId;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 100;
    final fill = Paint()..style = PaintingStyle.fill;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Todas as skins usam o mesmo molde, olhos, focinho, bochechas e traço.
    // A identidade de cada raça aparece apenas nas cores e em marcas suaves.
    Color headColor = const Color(0xFFFFF8FA);
    Color innerEarColor = const Color(0xFFF4B8CD);
    Color eyeColor = const Color(0xFF765164);
    Color markingColor = const Color(0xFFDABCC8);
    Color whiskerColor = const Color(0xFFD7A0B5);
    Color noseColor = const Color(0xFFE99BB8);
    Color cheekColor = const Color(0xFFF5C2D3);

    switch (skinId) {
      case 'siamese':
        headColor = const Color(0xFFFFEEDC);
        innerEarColor = const Color(0xFFD9B5A7);
        eyeColor = const Color(0xFF78AFCB);
        markingColor = const Color(0xFFC6A092);
        whiskerColor = const Color(0xFFD7AFA4);
        noseColor = const Color(0xFFD99E9F);
        break;
      case 'persian':
        headColor = const Color(0xFFF0E9E5);
        innerEarColor = const Color(0xFFE6BFCB);
        eyeColor = const Color(0xFF9785A0);
        markingColor = const Color(0xFFD3C4C1);
        whiskerColor = const Color(0xFFC7AEB9);
        noseColor = const Color(0xFFD99EAE);
        break;
      case 'maine_coon':
        headColor = const Color(0xFFFFD9B8);
        innerEarColor = const Color(0xFFE9AFA0);
        eyeColor = const Color(0xFF82A77B);
        markingColor = const Color(0xFFD89A76);
        whiskerColor = const Color(0xFFD2A18C);
        noseColor = const Color(0xFFE6A0A7);
        break;
      case 'ragdoll':
        headColor = const Color(0xFFFFF0E5);
        innerEarColor = const Color(0xFFDCC4C0);
        eyeColor = const Color(0xFF79AFCB);
        markingColor = const Color(0xFFD0B7AC);
        whiskerColor = const Color(0xFFD1B5AE);
        noseColor = const Color(0xFFDFA4B0);
        break;
      case 'bengal':
        headColor = const Color(0xFFFFE2B8);
        innerEarColor = const Color(0xFFE9B99A);
        eyeColor = const Color(0xFF86A66E);
        markingColor = const Color(0xFFC9955F);
        whiskerColor = const Color(0xFFD1A47D);
        noseColor = const Color(0xFFE2A0A0);
        break;
      case 'scottish_fold':
        headColor = const Color(0xFFE4DEE9);
        innerEarColor = const Color(0xFFD5B7CC);
        eyeColor = const Color(0xFFB59A62);
        markingColor = const Color(0xFFBEB1C8);
        whiskerColor = const Color(0xFFC4B4C7);
        noseColor = const Color(0xFFDDA2B7);
        break;
      case 'bombay':
        headColor = const Color(0xFF77717F);
        innerEarColor = const Color(0xFFB18DA5);
        eyeColor = const Color(0xFFE0BB69);
        markingColor = const Color(0xFF938797);
        whiskerColor = const Color(0xFFD4B9CE);
        noseColor = const Color(0xFFD6A2B8);
        cheekColor = const Color(0xFF9A8297);
        break;
    }

    // Silhueta única do gatinho padrão, preservada em todas as raças.
    final head = Path()
      ..moveTo(14 * s, 43 * s)
      ..lineTo(18 * s, 12 * s)
      ..quadraticBezierTo(19 * s, 7 * s, 24 * s, 11 * s)
      ..lineTo(43 * s, 29 * s)
      ..quadraticBezierTo(50 * s, 26 * s, 57 * s, 29 * s)
      ..lineTo(76 * s, 11 * s)
      ..quadraticBezierTo(81 * s, 7 * s, 82 * s, 12 * s)
      ..lineTo(86 * s, 43 * s)
      ..quadraticBezierTo(95 * s, 55 * s, 89 * s, 73 * s)
      ..quadraticBezierTo(81 * s, 94 * s, 50 * s, 95 * s)
      ..quadraticBezierTo(19 * s, 94 * s, 11 * s, 73 * s)
      ..quadraticBezierTo(5 * s, 55 * s, 14 * s, 43 * s)
      ..close();
    fill.color = headColor;
    canvas.drawPath(head, fill);

    // Interior das orelhas mantém o mesmo formato e proporção em todas as skins.
    fill.color = innerEarColor;
    final leftEar = Path()
      ..moveTo(23 * s, 34 * s)
      ..lineTo(25 * s, 17 * s)
      ..lineTo(40 * s, 31 * s)
      ..close();
    final rightEar = Path()
      ..moveTo(77 * s, 34 * s)
      ..lineTo(75 * s, 17 * s)
      ..lineTo(60 * s, 31 * s)
      ..close();
    canvas.drawPath(leftEar, fill);
    canvas.drawPath(rightEar, fill);

    // Marcas de raça discretas, desenhadas com a mesma linguagem arredondada.
    if (skinId == 'siamese' || skinId == 'ragdoll') {
      // Pontas coloridas suaves nas laterais do rosto, sem cobrir os olhos.
      fill.color = markingColor.withValues(alpha: 0.52);
      canvas.drawOval(
          Rect.fromCenter(
              center: Offset(19 * s, 51 * s), width: 12 * s, height: 21 * s),
          fill);
      canvas.drawOval(
          Rect.fromCenter(
              center: Offset(81 * s, 51 * s), width: 12 * s, height: 21 * s),
          fill);
      fill.color = headColor;
      canvas.drawCircle(Offset(19 * s, 51 * s), 3.5 * s, fill);
      canvas.drawCircle(Offset(81 * s, 51 * s), 3.5 * s, fill);
    } else if (skinId == 'maine_coon') {
      stroke.color = markingColor.withValues(alpha: 0.75);
      stroke.strokeWidth = 2.1 * s;
      final stripes = Path()
        ..moveTo(39 * s, 31 * s)
        ..quadraticBezierTo(36 * s, 37 * s, 38 * s, 42 * s)
        ..moveTo(50 * s, 29 * s)
        ..quadraticBezierTo(48 * s, 35 * s, 50 * s, 40 * s)
        ..moveTo(61 * s, 31 * s)
        ..quadraticBezierTo(64 * s, 37 * s, 62 * s, 42 * s);
      canvas.drawPath(stripes, stroke);
    } else if (skinId == 'persian') {
      // Pelagem mais cheia sugerida por três curvas curtas nas bochechas.
      stroke.color = markingColor.withValues(alpha: 0.7);
      stroke.strokeWidth = 1.8 * s;
      final fluff = Path()
        ..moveTo(13 * s, 72 * s)
        ..quadraticBezierTo(18 * s, 78 * s, 22 * s, 76 * s)
        ..moveTo(87 * s, 72 * s)
        ..quadraticBezierTo(82 * s, 78 * s, 78 * s, 76 * s);
      canvas.drawPath(fluff, stroke);
    } else if (skinId == 'bengal') {
      fill.color = markingColor.withValues(alpha: 0.72);
      for (final spot in <Offset>[
        Offset(35 * s, 39 * s),
        Offset(50 * s, 35 * s),
        Offset(65 * s, 39 * s),
        Offset(23 * s, 57 * s),
        Offset(77 * s, 57 * s),
      ]) {
        canvas.drawOval(
            Rect.fromCenter(center: spot, width: 4.4 * s, height: 3.2 * s),
            fill);
      }
    } else if (skinId == 'scottish_fold') {
      // Pequenos vincos sugerem a orelha dobrada, sem alterar a silhueta-base.
      stroke.color = markingColor;
      stroke.strokeWidth = 2 * s;
      final folds = Path()
        ..moveTo(18 * s, 17 * s)
        ..quadraticBezierTo(23 * s, 14 * s, 28 * s, 19 * s)
        ..moveTo(82 * s, 17 * s)
        ..quadraticBezierTo(77 * s, 14 * s, 72 * s, 19 * s);
      canvas.drawPath(folds, stroke);
    }

    // Olhos, brilho, nariz, sorriso, bochechas e bigodes iguais ao mascote original.
    fill.color = eyeColor;
    canvas.drawOval(
        Rect.fromCenter(
            center: Offset(35 * s, 55 * s), width: 7 * s, height: 9 * s),
        fill);
    canvas.drawOval(
        Rect.fromCenter(
            center: Offset(65 * s, 55 * s), width: 7 * s, height: 9 * s),
        fill);
    fill.color = Colors.white;
    canvas.drawCircle(Offset(36.3 * s, 53.2 * s), 1.3 * s, fill);
    canvas.drawCircle(Offset(66.3 * s, 53.2 * s), 1.3 * s, fill);

    fill.color = cheekColor;
    canvas.drawOval(
        Rect.fromCenter(
            center: Offset(25 * s, 69 * s), width: 15 * s, height: 8 * s),
        fill);
    canvas.drawOval(
        Rect.fromCenter(
            center: Offset(75 * s, 69 * s), width: 15 * s, height: 8 * s),
        fill);

    stroke.color = whiskerColor;
    stroke.strokeWidth = 1.5 * s;
    final whiskers = Path()
      ..moveTo(15 * s, 61 * s)
      ..lineTo(5 * s, 58 * s)
      ..moveTo(15 * s, 67 * s)
      ..lineTo(4 * s, 68 * s)
      ..moveTo(85 * s, 61 * s)
      ..lineTo(95 * s, 58 * s)
      ..moveTo(85 * s, 67 * s)
      ..lineTo(96 * s, 68 * s);
    canvas.drawPath(whiskers, stroke);

    fill.color = noseColor;
    final nose = Path()
      ..moveTo(46 * s, 62 * s)
      ..quadraticBezierTo(50 * s, 60 * s, 54 * s, 62 * s)
      ..lineTo(50 * s, 67 * s)
      ..close();
    canvas.drawPath(nose, fill);
    stroke.color = const Color(0xFF765164);
    stroke.strokeWidth = 2.0 * s;
    final mouth = Path()
      ..moveTo(50 * s, 66 * s)
      ..quadraticBezierTo(49 * s, 76 * s, 42 * s, 72 * s)
      ..moveTo(50 * s, 66 * s)
      ..quadraticBezierTo(51 * s, 76 * s, 58 * s, 72 * s);
    canvas.drawPath(mouth, stroke);

    // Acessórios que já podem ser comprados na lojinha.
    if (accessoryId == 'pink_bow') {
      fill.color = const Color(0xFFE878A5);
      final bow = Path()
        ..moveTo(29 * s, 23 * s)
        ..quadraticBezierTo(19 * s, 13 * s, 18 * s, 25 * s)
        ..quadraticBezierTo(22 * s, 33 * s, 30 * s, 27 * s)
        ..moveTo(31 * s, 23 * s)
        ..quadraticBezierTo(40 * s, 13 * s, 42 * s, 25 * s)
        ..quadraticBezierTo(38 * s, 33 * s, 30 * s, 27 * s);
      canvas.drawPath(bow, fill);
      canvas.drawCircle(Offset(30 * s, 25 * s), 3 * s,
          Paint()..color = const Color(0xFFB94779));
    } else if (accessoryId == 'flower_crown') {
      stroke.color = const Color(0xFF78A66B);
      stroke.strokeWidth = 2 * s;
      final stem = Path()
        ..moveTo(25 * s, 34 * s)
        ..quadraticBezierTo(50 * s, 12 * s, 75 * s, 34 * s);
      canvas.drawPath(stem, stroke);
      for (final center in <Offset>[
        Offset(31 * s, 27 * s),
        Offset(42 * s, 20 * s),
        Offset(55 * s, 20 * s),
        Offset(68 * s, 27 * s)
      ]) {
        fill.color = const Color(0xFFFFD5E3);
        for (var i = 0; i < 5; i++) {
          final angle = i * 6.283185307179586 / 5;
          canvas.drawCircle(
              Offset(center.dx + 3 * s * math.cos(angle),
                  center.dy + 3 * s * math.sin(angle)),
              2.2 * s,
              fill);
        }
        fill.color = const Color(0xFFE8B64F);
        canvas.drawCircle(center, 1.6 * s, fill);
      }
    } else if (accessoryId == 'starry_theme') {
      stroke.color = const Color(0xFFE6B95C);
      stroke.strokeWidth = 1.8 * s;
      for (final point in <Offset>[
        Offset(10 * s, 42 * s),
        Offset(90 * s, 42 * s),
        Offset(50 * s, 8 * s)
      ]) {
        canvas.drawLine(Offset(point.dx - 3 * s, point.dy),
            Offset(point.dx + 3 * s, point.dy), stroke);
        canvas.drawLine(Offset(point.dx, point.dy - 3 * s),
            Offset(point.dx, point.dy + 3 * s), stroke);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CatPainter oldDelegate) =>
      oldDelegate.skinId != skinId || oldDelegate.accessoryId != accessoryId;
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.text});
  final String text;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
            color: surfaceColor, borderRadius: BorderRadius.circular(22)),
        child: Column(children: [
          CatFace(size: 70),
          const SizedBox(height: 10),
          Text(text,
              textAlign: TextAlign.center, style: TextStyle(color: muted)),
        ]),
      );
}
