import '../core/avatar/avatar_catalog.dart';
import '../core/avatar/avatar_spec.dart';
import 'repo.dart';

/// App species keys (match the symptom engine and content.json): dog, cat, rabbit, guinea, hamster, ferret, other.
const kSpeciesLabels = {'dog': 'Dog', 'cat': 'Cat', 'rabbit': 'Rabbit', 'guinea': 'Guinea pig', 'hamster': 'Hamster', 'ferret': 'Ferret', 'other': 'Other'};

class Pet {
  Pet({
    required this.id,
    required this.name,
    this.species = 'dog',
    this.breed = '',
    this.birthday,
    this.weightKg,
    this.sex = 'm',
    this.neutered = false,
    this.allergies = '',
    this.conditions = '',
    this.insurer = '',
    this.policy = '',
    this.gotchaDay,
    this.photoPath,
    this.photoBg,
    AvatarSpec? avatar,
  }) : avatar = avatar ?? AvatarSpec.forSpecies(species);

  final String id;
  String name;
  String species;
  String breed;
  DateTime? birthday;
  double? weightKg;
  String sex; // 'm' | 'f'
  bool neutered;
  String allergies; // e.g. "Chicken"
  String conditions; // long-term conditions
  String insurer;
  String policy;
  DateTime? gotchaDay; // adoption anniversary
  AvatarSpec avatar;

  /// A real photo of the pet, saved in the app's own folder on this phone, `sticker:<id>` for a downloaded avatar, or 'asset:…' for a bundled sample photo
  /// (null = use the cartoon [avatar]).
  String? photoPath;

  /// Backdrop colour behind the pet's photo ('#RRGGBB', null = the species tint, see `petTint`).
  String? photoBg;

  /// Someone else's pet this account helps care for (Family and carers): the owner's account id and
  /// name. Null for the account's own pets. A shared pet is never saved into this account's own data.
  String? ownerId, sharedBy;
  bool get isShared => ownerId != null;

  String get speciesLabel => kSpeciesLabels[species] ?? species;

  /// Age in years (decimal), or null when the birthday is unknown.
  double? get ageYears => birthday == null ? null : DateTime.now().difference(birthday!).inDays / 365.25;

  String get ageLabel {
    final a = ageYears;
    if (a == null) return '';
    if (a < 1) return '${(a * 12).floor().clamp(0, 11)} mo';
    return '${a.floor()} ${a.floor() == 1 ? 'yr' : 'yrs'}';
  }

  bool get insured => insurer.isNotEmpty;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'species': species,
    'breed': breed,
    'birthday': birthday?.toIso8601String(),
    'weightKg': weightKg,
    'sex': sex,
    'neutered': neutered,
    'allergies': allergies,
    'conditions': conditions,
    'insurer': insurer,
    'policy': policy,
    'gotchaDay': gotchaDay?.toIso8601String(),
    'avatar': avatar.toJson(),
    'photo': photoPath,
    'photoBg': photoBg,
  };

  factory Pet.fromJson(Map<String, dynamic> j) => Pet(
    id: j['id'],
    name: j['name'] ?? 'Pet',
    species: j['species'] ?? 'dog',
    breed: j['breed'] ?? '',
    birthday: j['birthday'] == null ? null : DateTime.tryParse(j['birthday']),
    weightKg: (j['weightKg'] as num?)?.toDouble(),
    sex: j['sex'] ?? 'm',
    neutered: j['neutered'] ?? false,
    allergies: j['allergies'] ?? '',
    conditions: j['conditions'] ?? '',
    insurer: j['insurer'] ?? '',
    policy: j['policy'] ?? '',
    gotchaDay: j['gotchaDay'] == null ? null : DateTime.tryParse(j['gotchaDay']),
    photoPath: j['photo'] as String?,
    photoBg: j['photoBg'] as String?,
    avatar: AvatarSpec.fromJson((j['avatar'] as Map?)?.cast<String, dynamic>()),
  );
}

/// The user's pets and which one is selected.
class PetsStore extends Repo {
  @override
  String get storeKey => 'pets';

  final List<Pet> pets = [];
  String? activeId;

  Pet? get active => pets.isEmpty ? null : pets.firstWhere((p) => p.id == activeId, orElse: () => pets.first);
  bool get hasPets => pets.isNotEmpty;

  /// The account's own pets (not ones shared with it).
  List<Pet> get own => pets.where((p) => !p.isShared).toList();

  /// Puts the pets shared with this account in place of the previous ones (they are not saved
  /// with the account's own pets). Own pets come first.
  void setShared(List<Pet> shared) {
    pets.removeWhere((p) => p.isShared);
    pets.addAll(shared);
    if (activeId != null && byId(activeId) == null) activeId = pets.isEmpty ? null : pets.first.id;
    notifyListeners();
  }
  Pet? byId(String? id) => id == null ? null : pets.where((p) => p.id == id).firstOrNull;

  void add(Pet p, {bool select = true}) {
    pets.add(p);
    if (select) activeId = p.id;
    save();
  }

  void update(Pet p) => save(); // pets are mutable; call after editing fields

  void remove(String id) {
    if (byId(id)?.isShared ?? false) return; // only its owner can remove it
    pets.removeWhere((p) => p.id == id);
    if (activeId == id) activeId = pets.isEmpty ? null : pets.first.id;
    save();
  }

  void select(String id) {
    activeId = id;
    save();
  }

  /// Empties the account's own pets. Shared pets stay: they belong to the sharing, which empties
  /// them itself when the account changes.
  @override
  void clear() {
    pets.removeWhere((p) => !p.isShared);
    activeId = null;
  }

  @override
  Map<String, dynamic> toJson() => {'pets': own.map((p) => p.toJson()).toList(), 'activeId': activeId};

  @override
  void fromJson(Map<String, dynamic> j) {
    // own pets first, before any shared ones
    pets.insertAll(0, ((j['pets'] as List?) ?? []).map((e) => Pet.fromJson((e as Map).cast<String, dynamic>())));
    // Avatars are the downloaded stickers: older saved values become `sticker:<id>`, and pets saved
    // with a photo, cut-out or drawn cartoon get the sticker that matches their species (kept as they
    // are for species without stickers, or until the list has been downloaded: see [fitStickers]).
    for (final p in own) {
      p.photoPath = upgradeStickerPath(p.photoPath);
      if (isSticker(p.photoPath)) continue;
      final demo = p.id == 'p_milo' || p.id == 'p_miso' ? 'sticker:${p.id.substring(2)}' : null;
      p.photoPath = demo ?? defaultSticker(p.species, p.breed)?.path ?? p.photoPath;
    }
    activeId = j['activeId'];
  }

  /// After the avatar list is downloaded: pets without an avatar (added before the list arrived)
  /// or with one that was taken off the list get the one that matches their species and breed.
  void fitStickers() {
    var changed = false;
    for (final p in own) {
      final id = stickerIdOf(p.photoPath);
      if (id != null && stickerById(id) != null) continue;
      final s = defaultSticker(p.species, p.breed);
      if (s == null) continue;
      p.photoPath = s.path;
      changed = true;
    }
    if (changed) save();
  }

  @override
  void seedDemo(Object services) {
    final now = DateTime.now();
    add(
      Pet(
        id: 'p_milo',
        name: 'Milo',
        species: 'dog',
        breed: 'Beagle mix',
        birthday: DateTime(now.year - 2, now.month, 1),
        weightKg: 14.2,
        sex: 'm',
        neutered: true,
        allergies: 'Chicken',
        gotchaDay: DateTime(now.year - 3, now.month, now.day).add(const Duration(days: 18)),
        avatar: const AvatarSpec(species: 'dog', fur: '#D9A066', ears: 'auto', pattern: 'patch', mood: 'happy', acc: 'bandana', accColor: '#FF8A3D'),
        photoPath: 'sticker:milo',
      ),
    );
    add(
      Pet(
        id: 'p_miso',
        name: 'Miso',
        species: 'cat',
        breed: 'British Shorthair',
        birthday: DateTime(now.year - 7, 3, 2),
        weightKg: 5.1,
        sex: 'f',
        neutered: true,
        avatar: const AvatarSpec(species: 'cat', fur: '#A9AFB5', pattern: 'none', mood: 'calm', acc: 'bow', accColor: '#E26D9A'),
        photoPath: 'sticker:miso',
      ),
      select: false,
    );
    activeId = 'p_milo';
    save();
  }
}
