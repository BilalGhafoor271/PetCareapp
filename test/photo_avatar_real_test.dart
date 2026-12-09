@Tags(['real'])
@Skip('Needs local photos: flutter test test/photo_avatar_real_test.dart --run-skipped --dart-define=PHOTOS=<dir>')
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pawpilot/engine/photo_avatar.dart';

/// Runs the engine on real photos saved as raw RGBA (name_WxH.rgba) with detector output in det.json.
void main() {
  test('real photos', () {
    const dir = String.fromEnvironment('PHOTOS');
    final det = jsonDecode(File('$dir/det.json').readAsStringSync()) as Map<String, dynamic>;
    final files = Directory(dir).listSync().whereType<File>().where((f) => f.path.endsWith('.rgba')).toList()..sort((a, b) => a.path.compareTo(b.path));
    for (final f in files) {
      final m = RegExp(r'([^/]+\.jpg)_(\d+)x(\d+)\.rgba$').firstMatch(f.path)!;
      final d = det[m[1]] as Map<String, dynamic>;
      final b = d['box'] as List?;
      final r = PhotoAvatar.analyze(Uint8List.fromList(f.readAsBytesSync()), int.parse(m[2]!), int.parse(m[3]!),
          detection: PetDetection(
            box: b == null ? null : ((b[0] as num).toDouble(), (b[1] as num).toDouble(), (b[2] as num).toDouble(), (b[3] as num).toDouble()),
            labels: [for (final l in d['labels'] as List) ((l as List)[0] as String, (l[1] as num).toDouble())],
          ));
      final mw = r.maskWidth, mh = r.mask!.length ~/ mw;
      final pgm = BytesBuilder()..add(ascii.encode('P5 $mw $mh 255\n'))..add([for (final v in r.mask!) v * 255]);
      File('$dir/${m[1]}.mask.pgm').writeAsBytesSync(pgm.toBytes());
      // ignore: avoid_print
      print('${m[1]!.padRight(26)} ${r.spec.fur} ${r.furName.padRight(9)} ${r.spec.pattern.padRight(6)} | ${r.colours.map((c) => '${c.hex}:${(c.share * 100).round()}').join(' ')} | ${r.why['pattern']}');
    }
  });
}
