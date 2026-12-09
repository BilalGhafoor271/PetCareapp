import 'package:material_ui/material_ui.dart';

import '../theme/colors.dart';
import 'avatar_spec.dart';
import 'pet_avatar.dart';

/// Real pet and people photos (design v2: "every pet is shown as a real photo, cut out and placed on a
/// soft tint"). The bundled photos are sample placeholders for the demo account and the sample community.

/// Backdrops a user can put behind their pet's photo (design "Profile photo" screen).
const kPhotoBackdrops = [('Oat', '#F1EBE2'), ('Peach', '#FFD9C7'), ('Rose', '#F9D3E0'), ('Sky', '#D8E6F6'), ('Mint', '#D3EFE7'), ('Lilac', '#E7DEFA'), ('Butter', '#FFF0C4'), ('Night', '#2A2C36')];

/// Sample pets by name (and species when two share a name): photo asset + tint, from the design's PETS table.
const _pets = <String, (String, String)>{
  'milo': ('milo', '#F5C443'),
  'miso': ('miso', '#DCE5EC'),
  'luna:cat': ('luna', '#F3DDD0'),
  'luna:dog': ('shep', '#DFE5D3'),
  'coco': ('coco', '#F3DDD0'),
  'thumper': ('thumper', '#DFE5D3'),
  'pumpkin': ('pumpkin', '#F8E9C8'),
  'smokey': ('smokey', '#E3DACB'),
  'clover': ('clover', '#DCE5EC'),
  'bruno': ('bruno', '#DFE5D3'),
  'max': ('max', '#DCE5EC'),
  'biscuit': ('biscuit', '#F8E9C8'),
  'bella': ('bella', '#E3DACB'),
  'hamster': ('hammy', '#F8E9C8'),
  'guinea pig': ('guinea', '#F3DDD0'),
  'ferret': ('ferret', '#DFE5D3'),
};

/// Photo of a sample pet ('asset:…') and its tint, or null when there is no photo for that name.
(String, String)? samplePetPhoto(String name, {String? species}) {
  final n = name.toLowerCase().trim();
  final hit = _pets['$n:${species ?? ''}'] ?? _pets[n] ?? (n.startsWith('black cat') ? _pets['smokey'] : null);
  return hit == null ? null : ('asset:assets/pets/${hit.$1}.webp', hit.$2);
}

/// Species photos for the "Add a pet" species picker.
String? speciesPhoto(String species) => switch (species) {
      'dog' => 'asset:assets/pets/milo.webp',
      'cat' => 'asset:assets/pets/miso.webp',
      'rabbit' => 'asset:assets/pets/thumper.webp',
      'guinea' => 'asset:assets/pets/guinea.webp',
      'hamster' => 'asset:assets/pets/hammy.webp',
      'ferret' => 'asset:assets/pets/ferret.webp',
      _ => null,
    };

/// Default tint behind a pet's photo.
String petTint(String species, {String? name, String? chosen}) {
  if (chosen != null) return chosen;
  final s = name == null ? null : samplePetPhoto(name, species: species);
  if (s != null) return s.$2;
  return switch (species) { 'dog' => '#F8E9C8', 'cat' => '#DCE5EC', 'rabbit' => '#DFE5D3', _ => '#F3DDD0' };
}

/// A sample person's photo ('assets/people/…'), matched by first name, or null.
String? personPhoto(String name) {
  final first = name.trim().split(RegExp(r'[\s.]')).first.toLowerCase();
  const known = {'sara', 'hira', 'tom', 'ayesha', 'ali', 'mom'};
  return known.contains(first) ? 'assets/people/$first.webp' : null;
}

/// A pet's face: the owner's photo, else a bundled sample photo for that name, else the cartoon.
/// Always on a round tint, as in the design.
class PetPic extends StatelessWidget {
  const PetPic({super.key, required this.name, this.species = 'dog', this.spec, this.photo, this.size = 40, this.background, this.label});
  final String name;
  final String species;
  final AvatarSpec? spec;
  final String? photo; // owner's own photo path or 'asset:…'
  final double size;
  final String? background; // '#RRGGBB' tint; default: the pet's tint
  final String? label;

  @override
  Widget build(BuildContext context) {
    final sample = samplePetPhoto(name, species: species);
    final p = photo ?? sample?.$1;
    final bg = background ?? petTint(species, name: name);
    return PetAvatar(spec: spec ?? AvatarSpec.forSpecies(species), photo: p, size: size, background: bg, animate: false, label: label ?? name);
  }
}

/// A person's round photo, with an optional small pet badge in the corner (design `.pav`).
/// Falls back to a letter on a tint when there is no photo.
class PersonPic extends StatelessWidget {
  const PersonPic({super.key, required this.name, this.size = 40, this.petName, this.petSpecies = 'dog'});
  final String name;
  final double size;
  final String? petName;
  final String petSpecies;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final src = personPhoto(name);
    final face = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(shape: BoxShape.circle, color: c.soft),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: src != null
          ? Image.asset(src, fit: BoxFit.cover, width: size, height: size, cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round())
          : Text(name.isEmpty ? '?' : name[0].toUpperCase(), style: TextStyle(fontFamily: 'Figtree', fontWeight: FontWeight.w700, fontSize: size * .4, color: c.ink)),
    );
    if (petName == null) return Semantics(image: true, label: name, child: face);
    return Semantics(
      image: true,
      label: '$name and $petName',
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(clipBehavior: Clip.none, children: [
          face,
          Positioned(
            right: -4,
            bottom: -4,
            child: Container(
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: c.surface3, width: 2)),
              child: PetPic(name: petName!, species: petSpecies, size: size * .46),
            ),
          ),
        ]),
      ),
    );
  }
}
