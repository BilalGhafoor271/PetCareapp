import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pawpilot/core/avatar/avatar_catalog.dart';
import 'package:pawpilot/features/ai/screens/body_map_screen.dart';
import 'package:pawpilot/features/ai/widgets/body_map_pet.dart';

/// The body map on the pet's own side-on picture: every spot is placed, on the pet, apart from the
/// others, and on the right side of it whichever way the picture faces.
void main() {
  // a beagle's walking companion (from the avatar list), facing right, in a 512 picture
  Map<String, dynamic> sticker({int facing = 1}) {
    List<num> mirror(List<num> p) => facing < 0 ? [512 - p[0], p[1]] : p;
    List<num> box(num x, num y, num w, num h) => [facing < 0 ? 512 - x - w : x, y, w, h];
    final legs = [
      {'id': 'hind_far', 'end': 'hind', 'side': 'far', 'hip': mirror([183, 318]), 'knee': mirror([164, 390]), 'paw': mirror([188, 470])},
      {'id': 'front_far', 'end': 'front', 'side': 'far', 'hip': mirror([336, 326]), 'knee': mirror([334, 440]), 'paw': mirror([354, 494])},
      {'id': 'hind_near', 'end': 'hind', 'side': 'near', 'hip': mirror([111, 310]), 'knee': mirror([88, 378]), 'paw': mirror([107, 486])},
      {'id': 'front_near', 'end': 'front', 'side': 'near', 'hip': mirror([265, 326]), 'knee': mirror([267, 440]), 'paw': mirror([285, 502])},
    ];
    final parts = <String, dynamic>{
      'body': {'src': [0, 0, 300, 200], 'at': box(70, 150, 300, 200).sublist(0, 2)},
      'head': {'src': [0, 0, 190, 200], 'at': box(240, 40, 190, 200).sublist(0, 2)},
      'tail': {'src': [0, 0, 70, 120], 'at': box(50, 90, 70, 120).sublist(0, 2)},
      for (final l in legs) ...{
        '${l['id']}_upper': {'src': [0, 0, 40, 90], 'at': [0, 0]},
        '${l['id']}_lower': {'src': [0, 0, 40, 90], 'at': [0, 0]},
      },
    };
    return {
      'id': 'milo', 'label': 'Beagle pup', 'species': 'dog', 'facing': 0, 'file': 'milo.webp',
      'rig': {
        'atlas': 'milo_rig3.webp', 'size': 512, 'facing': facing, 'parts': parts, 'legs': legs,
        'tail': {'pivot': mirror([106, 196])},
        'neck': {'a': mirror([248, 158]), 'b': mirror([372, 222]), 't': 42, 'bow': .2, 'eat': mirror([455, 420]), 'sink': 8, 'turn': 1, 'mouth': mirror([398, 122])},
      },
    };
  }

  test('every spot is placed on the pet, apart from the others', () {
    final s = PetSticker.fromJson(sticker())!;
    final p = BodyMapPet.of(s, rgba: ByteData(512 * 512 * 4), atlasWidth: 512)!;
    expect(p.spots.keys.toSet(), {for (final (k, _, _, _) in kBodySpots) k});
    for (final e in p.spots.entries) {
      expect(p.box.contains(e.value), isTrue, reason: '${e.key} is outside the picture');
    }
    final list = p.spots.entries.toList();
    for (var i = 0; i < list.length; i++) {
      for (var j = i + 1; j < list.length; j++) {
        expect((list[i].value - list[j].value).distance, greaterThan(512 * .08), reason: '${list[i].key} and ${list[j].key} overlap');
      }
    }
    // the face is at the front (right), the tail at the back, legs below the back
    expect(p.spots['mouth']!.dx, greaterThan(p.spots['chest']!.dx));
    expect(p.spots['tail']!.dx, lessThan(p.spots['back']!.dx));
    expect(p.spots['front']!.dy, greaterThan(p.spots['back']!.dy));
    expect(p.spots['eyes']!.dy, lessThan(p.spots['mouth']!.dy));
  });

  test('a picture facing left gets the same spots, turned to face right', () {
    final right = BodyMapPet.of(PetSticker.fromJson(sticker())!)!;
    final left = BodyMapPet.of(PetSticker.fromJson(sticker(facing: -1))!)!;
    for (final k in right.spots.keys) {
      expect((right.spots[k]! - left.spots[k]!).distance, lessThan(1), reason: k);
    }
  });
}
