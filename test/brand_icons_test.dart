@Tags(['screenshots'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Renders assets/brand/*.svg to 1024 px PNGs in build/brand, used to make the app icons.
///   flutter test test/brand_icons_test.dart --run-skipped   (skipped in normal runs)
void main() {
  testWidgets('render icons', (t) async {
    t.view.physicalSize = const Size(1024, 1024);
    t.view.devicePixelRatio = 1;
    for (final name in ['petlee_icon', 'petlee_logo', 'petlee_paw']) {
      final key = GlobalKey();
      final svg = File(name == 'petlee_paw' ? 'build/brand/petlee_paw.svg' : 'assets/brand/$name.svg').readAsStringSync();
      await t.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: Center(child: RepaintBoundary(key: key, child: SvgPicture.string(svg, width: 1024, height: 1024))),
      ));
      await t.pump(const Duration(milliseconds: 300));
      await t.runAsync(() async {
        final b = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final img = await b.toImage(pixelRatio: 1);
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        File('build/brand/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }
  });
}
