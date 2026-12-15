// Folha de conferência: todas as skins x acessórios, em claro e escuro.
//
// Fica fora da suíte normal (veja dart_test.yaml). Para gerar:
//   flutter test --run-skipped --tags sheet test/mascot_sheet_test.dart
@Tags(['sheet'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remedios_da_clara/main.dart';

const _cell = 220.0;
const _labelWidth = 150.0;
const _headerHeight = 48.0;

Future<void> _loadRoboto() async {
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root == null) return;
  final dir = '$root/bin/cache/artifacts/material_fonts';
  final loader = FontLoader('Roboto');
  var found = false;
  for (final name in ['Roboto-Regular.ttf', 'Roboto-Bold.ttf']) {
    final file = File('$dir/$name');
    if (file.existsSync()) {
      final bytes = file.readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
      found = true;
    }
  }
  if (found) await loader.load();
}

Widget _sheet() {
  final accessories = <String?>[
    mascotDefaultId,
    ...mascotAccessories.map((a) => a.id)
  ];
  final textStyle =
      TextStyle(fontFamily: 'Roboto', color: ink, fontSize: 15, height: 1.2);
  return Directionality(
    textDirection: TextDirection.ltr,
    child: Container(
      color: blush,
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            SizedBox(width: _labelWidth, height: _headerHeight),
            for (final id in accessories)
              SizedBox(
                width: _cell,
                height: _headerHeight,
                child: Center(
                  child: Text(
                      id == mascotDefaultId
                          ? 'Sem acessório'
                          : '${mascotAccessoryById(id)!.title}\n($id)',
                      textAlign: TextAlign.center,
                      style: textStyle.copyWith(fontWeight: FontWeight.bold)),
                ),
              ),
          ]),
          for (final skin in mascotSkins)
            Row(children: [
              SizedBox(
                width: _labelWidth,
                height: _cell,
                child: Center(
                  child: Text('${skin.title}\n(${skin.id})',
                      textAlign: TextAlign.center,
                      style: textStyle.copyWith(fontWeight: FontWeight.bold)),
                ),
              ),
              for (final accessory in accessories)
                Container(
                  width: _cell - 6,
                  height: _cell - 6,
                  margin: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                      color: surfaceColor,
                      borderRadius: BorderRadius.circular(18)),
                  child: Stack(children: [
                    Center(
                      child: CatFace(
                          size: _cell - 26,
                          skinId: skin.id,
                          accessoryId: accessory),
                    ),
                    if (!isAccessoryAvailable(skin.id, accessory!))
                      Positioned(
                        left: 8,
                        right: 8,
                        bottom: 8,
                        child: Container(
                          color: Colors.black54,
                          padding: const EdgeInsets.all(4),
                          child: Text('indisponível',
                              textAlign: TextAlign.center,
                              style: textStyle.copyWith(color: Colors.white)),
                        ),
                      ),
                  ]),
                ),
            ]),
        ],
      ),
    ),
  );
}

void main() {
  for (final mode in ['light', 'dark']) {
    testWidgets('gera a folha de combinações ($mode)', (tester) async {
      await tester.runAsync(_loadRoboto);
      store.themePreference = mode;
      final width = _labelWidth + _cell * (mascotAccessories.length + 1) + 16;
      final height = _headerHeight + _cell * mascotSkins.length + 16;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, height);
      addTearDown(tester.view.reset);

      final key = GlobalKey();
      await tester.pumpWidget(RepaintBoundary(key: key, child: _sheet()));
      await tester.runAsync(() async {
        for (final element in find.byType(Image).evaluate()) {
          final image = element.widget as Image;
          await precacheImage(image.image, element);
        }
      });
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final bytes = await tester.runAsync(() async {
        final image = await boundary.toImage();
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        return data!.buffer.asUint8List();
      });
      final name = mode == 'light' ? 'claro' : 'escuro';
      final file = File('docs/loja/combinacoes-$name.png');
      file.parent.createSync(recursive: true);
      file.writeAsBytesSync(bytes!);
    });
  }
}
