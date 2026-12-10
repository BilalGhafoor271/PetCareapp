// Runs the on-phone AI cartoon on real cut-outs, on a phone or simulator.
//   flutter test integration_test/pet_toon_test.dart -d <device> [--dart-define=DIR=<folder with *_cut.png>]
// Without DIR it uses the bundled sample pets (see-through photos). Results are written next to
// the inputs as *_toon.png (on the simulator DIR can be a folder on the Mac).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pawpilot/core/avatar/pet_toon.dart';

// ignore: avoid_print
void say(String s) => print('[toon] $s');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('AI cartoon from cut-outs', (t) async {
    const dirArg = String.fromEnvironment('DIR');
    final dir = dirArg.isNotEmpty ? Directory(dirArg) : Directory('${(await getTemporaryDirectory()).path}/toon_test');
    if (dirArg.isEmpty) {
      await dir.create(recursive: true);
      for (final n in ['milo', 'bella', 'biscuit', 'miso', 'thumper']) {
        final bytes = (await rootBundle.load('assets/pets/$n.webp')).buffer.asUint8List();
        final img = (await (await ui.instantiateImageCodec(bytes)).getNextFrame()).image;
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        File('${dir.path}/${n}_cut.png').writeAsBytesSync(png!.buffer.asUint8List());
      }
    }
    final cuts = dir.listSync().whereType<File>().where((f) => f.path.endsWith('_cut.png')).toList()..sort((a, b) => a.path.compareTo(b.path));
    expect(cuts, isNotEmpty);
    // main model (Face Paint v2), then the fallback (Face Portrait) forced; each result is kept as *_toon_<model>.png
    for (final (skip, tag) in [(0, 'facepaint'), (1, 'faceportrait')]) {
      PetToon.skipModels = skip;
      var made = 0;
      await t.runAsync(() async {
        for (final f in cuts) {
          final sw = Stopwatch()..start();
          final out = await PetToon.make(f.path);
          say('$tag ${f.uri.pathSegments.last} → ${out == null ? 'FAILED' : PetToon.lastModel} in ${sw.elapsedMilliseconds} ms');
          if (out != null && File(out).existsSync()) {
            made++;
            File(out).renameSync(out.replaceAll('_toon.png', '_toon_$tag.png'));
          }
        }
      });
      say('$tag: made $made of ${cuts.length} in ${dir.path}');
      expect(made, cuts.length);
    }
    PetToon.skipModels = 0;
  });
}
