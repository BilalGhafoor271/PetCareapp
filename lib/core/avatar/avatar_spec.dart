/// What a pet avatar looks like (design: "Avatar system": 3 species · 8 furs · 4 ears · 4 markings · 3 moods · 5 extras × 5 colours).
class AvatarSpec {
  const AvatarSpec({this.species = 'dog', this.fur = '#D9A066', this.ears = 'auto', this.pattern = 'patch', this.mood = 'happy', this.acc = 'bandana', this.accColor = '#FF8A3D'});

  /// Drawing species: 'dog' | 'cat' | 'rabbit'.
  final String species;
  final String fur; // '#RRGGBB'
  final String ears; // 'auto' | 'floppy' | 'pointy' | 'round' | 'tall'
  final String pattern; // 'none' | 'patch' | 'spots' | 'blaze'
  final String mood; // 'happy' | 'calm' | 'sleepy'
  final String acc; // 'none' | 'bandana' | 'collar' | 'bow' | 'glasses'
  final String accColor;

  /// Ears used when [ears] is 'auto' (cat → pointy, rabbit → tall, dog → floppy).
  String get effectiveEars => ears != 'auto' ? ears : (species == 'cat' ? 'pointy' : species == 'rabbit' ? 'tall' : 'floppy');

  AvatarSpec copyWith({String? species, String? fur, String? ears, String? pattern, String? mood, String? acc, String? accColor}) => AvatarSpec(
        species: species ?? this.species,
        fur: fur ?? this.fur,
        ears: ears ?? this.ears,
        pattern: pattern ?? this.pattern,
        mood: mood ?? this.mood,
        acc: acc ?? this.acc,
        accColor: accColor ?? this.accColor,
      );

  Map<String, dynamic> toJson() => {'species': species, 'fur': fur, 'ears': ears, 'pattern': pattern, 'mood': mood, 'acc': acc, 'accColor': accColor};

  factory AvatarSpec.fromJson(Map<String, dynamic>? j) => j == null
      ? const AvatarSpec()
      : AvatarSpec(
          species: j['species'] ?? 'dog',
          fur: j['fur'] ?? '#D9A066',
          ears: j['ears'] ?? 'auto',
          pattern: j['pattern'] ?? 'none',
          mood: j['mood'] ?? 'happy',
          acc: j['acc'] ?? 'none',
          accColor: j['accColor'] ?? '#FF8A3D',
        );

  /// Sensible starting look for any app species (guinea pigs and hamsters use the rabbit shape with round ears, ferrets the cat shape).
  factory AvatarSpec.forSpecies(String appSpecies) => switch (appSpecies) {
        'cat' => const AvatarSpec(species: 'cat', fur: '#4A4A4F', pattern: 'blaze', mood: 'calm', acc: 'collar', accColor: '#2C6FBF'),
        'rabbit' => const AvatarSpec(species: 'rabbit', fur: '#EFD9B4', pattern: 'none', acc: 'bow', accColor: '#E26D9A'),
        'guinea' => const AvatarSpec(species: 'rabbit', fur: '#A0612F', ears: 'round', pattern: 'blaze', acc: 'none'),
        'hamster' => const AvatarSpec(species: 'rabbit', fur: '#E08A3C', ears: 'round', pattern: 'blaze', acc: 'none'),
        'ferret' => const AvatarSpec(species: 'cat', fur: '#6B4430', ears: 'round', pattern: 'blaze', acc: 'none'),
        _ => const AvatarSpec(),
      };

  /// Options for the avatar studio (labels match the design).
  static const furs = [('#D9A066', 'Golden'), ('#A0612F', 'Chestnut'), ('#6B4430', 'Cocoa'), ('#E08A3C', 'Ginger'), ('#EFD9B4', 'Cream'), ('#F4F1EC', 'Snow'), ('#A9AFB5', 'Silver'), ('#4A4A4F', 'Charcoal')];
  static const accColors = [('#FF8A3D', 'Tangerine'), ('#2C6FBF', 'Sky'), ('#2F7A4F', 'Moss'), ('#E26D9A', 'Rose'), ('#F5C04A', 'Sun')];
  static const speciesOptions = [('dog', 'Dog'), ('cat', 'Cat'), ('rabbit', 'Rabbit')];
  static const earOptions = [('floppy', 'Floppy'), ('pointy', 'Pointy'), ('round', 'Round'), ('tall', 'Tall')];
  static const patternOptions = [('none', 'Plain'), ('patch', 'Eye patch'), ('spots', 'Spots'), ('blaze', 'Blaze')];
  static const moodOptions = [('happy', 'Happy'), ('calm', 'Calm'), ('sleepy', 'Sleepy')];
  static const accOptions = [('none', 'None'), ('bandana', 'Bandana'), ('collar', 'Tag'), ('bow', 'Bow'), ('glasses', 'Glasses')];
}
