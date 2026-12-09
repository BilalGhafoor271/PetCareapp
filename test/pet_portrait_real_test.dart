@Tags(['real'])
@Skip('Needs local cut-outs: flutter test test/pet_portrait_real_test.dart --run-skipped --dart-define=CUTS=<dir>')
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pawpilot/engine/pet_portrait.dart';

/// Renders every style for photos saved as name_WxH.rgba + name_WxH.alpha; writes name.style.out (512² RGBA).
void main() {
  test('real cut-outs', () {
    const dir = String.fromEnvironment('CUTS');
    for (final f in Directory(dir).listSync().whereType<File>().where((f) => f.path.endsWith('.rgba'))) {
      final m = RegExp(r'([^/]+)_(\d+)x(\d+)\.rgba$').firstMatch(f.path)!;
      final w = int.parse(m[2]!), h = int.parse(m[3]!);
      final alpha = File(f.path.replaceAll('.rgba', '.alpha')).readAsBytesSync();
      for (final (style, _) in PetPortrait.styles) {
        final sw = Stopwatch()..start();
        final out = PetPortrait.render(Uint8List.fromList(f.readAsBytesSync()), w, h, alpha, style: style);
        if (out != null) File('$dir/${m[1]}.$style.out').writeAsBytesSync(out);
        // ignore: avoid_print
        if (style == 'cartoon') print('${m[1]} ${sw.elapsedMilliseconds} ms');
      }
    }
  });
}
