import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/avatar/avatar_spec.dart';
import '../../data/app_services.dart';
import '../../data/content.dart';
import '../../data/repo.dart';

// All community data is local demo data (no backend). Neighbours, rooms and rescues are seeded;
// the user's own posts, replies, reports, messages, bookings and tag settings are saved on the device.

DateTime _d(dynamic v) => v is String ? parseIso(v) : DateTime.now();
List<Map<String, dynamic>> _maps(dynamic v) => ((v as List?) ?? const []).map((e) => (e as Map).cast<String, dynamic>()).toList();
AvatarSpec _av(dynamic v) => AvatarSpec.fromJson((v as Map?)?.cast<String, dynamic>());

/// A reply under a post, or a sighting under a lost/found report.
class Reply {
  Reply({required this.by, required this.text, required this.t, this.mine = false});
  final String by;
  final String text;
  final DateTime t;
  final bool mine;
  Map<String, dynamic> toJson() => {'by': by, 'text': text, 't': t.toIso8601String(), 'mine': mine};
  factory Reply.fromJson(Map<String, dynamic> j) => Reply(by: j['by'] ?? '', text: j['text'] ?? '', t: _d(j['t']), mine: j['mine'] ?? false);
}

class Post {
  Post({required this.id, required this.roomId, required this.by, required this.petName, required this.avatar, required this.text, required this.t, this.likes = 0, this.liked = false, List<Reply>? replies, this.mine = false})
      : replies = replies ?? [];
  final String id;
  final String roomId;
  final String by; // "Hira"
  final String petName; // "Biscuit"
  final AvatarSpec avatar;
  final String text;
  final DateTime t;
  int likes;
  bool liked;
  final List<Reply> replies;
  final bool mine;

  String get who => petName.isEmpty ? by : '$by and $petName';
  int get likeCount => likes + (liked ? 1 : 0);

  Map<String, dynamic> toJson() => {
        'id': id, 'roomId': roomId, 'by': by, 'petName': petName, 'avatar': avatar.toJson(), 'text': text, 't': t.toIso8601String(),
        'likes': likes, 'liked': liked, 'replies': replies.map((r) => r.toJson()).toList(), 'mine': mine,
      };
  factory Post.fromJson(Map<String, dynamic> j) => Post(
        id: j['id'], roomId: j['roomId'] ?? '', by: j['by'] ?? '', petName: j['petName'] ?? '', avatar: _av(j['avatar']), text: j['text'] ?? '', t: _d(j['t']),
        likes: j['likes'] ?? 0, liked: j['liked'] ?? false, replies: _maps(j['replies']).map(Reply.fromJson).toList(), mine: j['mine'] ?? false,
      );
}

class Room {
  Room({required this.id, required this.name, required this.desc, required this.members, required this.style, this.joined = false});
  final String id;
  final String name;
  final String desc;
  int members;
  final int style; // 0 ink, 1 tangerine soft, 2 sky soft, 3 leaf soft (card colour on the tab)
  bool joined;
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'desc': desc, 'members': members, 'style': style, 'joined': joined};
  factory Room.fromJson(Map<String, dynamic> j) => Room(id: j['id'], name: j['name'] ?? '', desc: j['desc'] ?? '', members: j['members'] ?? 0, style: j['style'] ?? 0, joined: j['joined'] ?? false);
}

/// A lost or found report (cross-feature API: id, name, species, area, when, kind).
class LostPet {
  LostPet({
    required this.id,
    required this.kind,
    required this.name,
    required this.species,
    required this.area,
    required this.when,
    this.desc = '',
    this.distKm = 0.5,
    this.by = '',
    this.phone = '',
    AvatarSpec? avatar,
    this.status = 'open',
    this.petId,
    this.mine = false,
    List<Reply>? sightings,
  })  : avatar = avatar ?? AvatarSpec.forSpecies(species),
        sightings = sightings ?? [];

  final String id;
  final String kind; // 'lost' | 'found'
  final String name; // "Luna, ginger tabby" style short title, or "Unknown"
  final String species;
  String area;
  final DateTime when;
  String desc;
  final double distKm;
  final String by;
  String phone;
  final AvatarSpec avatar;
  String status; // 'open' | 'reunited'
  final String? petId; // the user's own pet, when they reported it lost
  final bool mine;
  final List<Reply> sightings;

  bool get isLost => kind == 'lost';
  bool get open => status == 'open';

  Map<String, dynamic> toJson() => {
        'id': id, 'kind': kind, 'name': name, 'species': species, 'area': area, 'when': when.toIso8601String(), 'desc': desc, 'distKm': distKm,
        'by': by, 'phone': phone, 'avatar': avatar.toJson(), 'status': status, 'petId': petId, 'mine': mine, 'sightings': sightings.map((s) => s.toJson()).toList(),
      };
  factory LostPet.fromJson(Map<String, dynamic> j) => LostPet(
        id: j['id'], kind: j['kind'] ?? 'lost', name: j['name'] ?? '', species: j['species'] ?? 'dog', area: j['area'] ?? '', when: _d(j['when']), desc: j['desc'] ?? '',
        distKm: (j['distKm'] as num?)?.toDouble() ?? 0.5, by: j['by'] ?? '', phone: j['phone'] ?? '', avatar: _av(j['avatar']), status: j['status'] ?? 'open',
        petId: j['petId'], mine: j['mine'] ?? false, sightings: _maps(j['sightings']).map(Reply.fromJson).toList(),
      );
}

class AdoptListing {
  AdoptListing({required this.id, required this.name, required this.species, required this.breed, required this.age, required this.area, required this.by, required this.desc, required this.avatar, this.traits = const [], this.saved = false});
  final String id, name, species, breed, age, area, by, desc;
  final AvatarSpec avatar;
  final List<String> traits;
  bool saved;
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'species': species, 'breed': breed, 'age': age, 'area': area, 'by': by, 'desc': desc, 'avatar': avatar.toJson(), 'traits': traits, 'saved': saved};
  factory AdoptListing.fromJson(Map<String, dynamic> j) => AdoptListing(
        id: j['id'], name: j['name'] ?? '', species: j['species'] ?? 'dog', breed: j['breed'] ?? '', age: j['age'] ?? '', area: j['area'] ?? '', by: j['by'] ?? '', desc: j['desc'] ?? '',
        avatar: _av(j['avatar']), traits: ((j['traits'] as List?) ?? const []).cast<String>(), saved: j['saved'] ?? false,
      );
}

/// A pet listed as a breeding partner. Others' listings are demo data; the user's own are saved on the phone.
class BreedListing {
  BreedListing({required this.id, required this.name, required this.species, required this.breed, required this.sex, this.ageYears, this.area = '', this.distKm = 0, required this.by, this.note = '', AvatarSpec? avatar, this.traits = const [], this.petId, this.mine = false})
      : avatar = avatar ?? AvatarSpec.forSpecies(species);
  final String id, name, species, breed, sex, area, by; // sex: 'm' | 'f'
  final double? ageYears;
  final double distKm;
  String note;
  List<String> traits;
  final AvatarSpec avatar;
  final String? petId; // the user's own pet
  final bool mine;

  String get sexLabel => sex == 'f' ? 'Female' : 'Male';
  String get ageLabel {
    final a = ageYears;
    if (a == null) return '';
    return a < 1 ? '${(a * 12).round()} mo' : '${a.floor()} yr${a.floor() == 1 ? '' : 's'}';
  }

  Map<String, dynamic> toJson() => {
        'id': id, 'name': name, 'species': species, 'breed': breed, 'sex': sex, 'ageYears': ageYears, 'area': area, 'distKm': distKm, 'by': by, 'note': note,
        'avatar': avatar.toJson(), 'traits': traits, 'petId': petId, 'mine': mine,
      };
  factory BreedListing.fromJson(Map<String, dynamic> j) => BreedListing(
        id: j['id'], name: j['name'] ?? '', species: j['species'] ?? 'dog', breed: j['breed'] ?? '', sex: j['sex'] ?? 'm', ageYears: (j['ageYears'] as num?)?.toDouble(),
        area: j['area'] ?? '', distKm: (j['distKm'] as num?)?.toDouble() ?? 0, by: j['by'] ?? '', note: j['note'] ?? '', avatar: _av(j['avatar']),
        traits: ((j['traits'] as List?) ?? const []).cast<String>(), petId: j['petId'], mine: j['mine'] ?? false,
      );
}

class Msg {
  Msg({required this.from, required this.text, required this.t});
  final String from; // 'me' | 'peer' | 'sys'
  final String text;
  final DateTime t;
  bool get mine => from == 'me';
  Map<String, dynamic> toJson() => {'from': from, 'text': text, 't': t.toIso8601String()};
  factory Msg.fromJson(Map<String, dynamic> j) => Msg(from: j['from'] ?? 'peer', text: j['text'] ?? '', t: _d(j['t']));
}

class MsgThread {
  MsgThread({required this.id, required this.peerType, required this.peerId, required this.peerName, this.about = '', this.unread = 0, List<Msg>? msgs, this.replies = 0}) : msgs = msgs ?? [];
  final String id;
  final String peerType; // 'adopt' | 'lost' | 'breed' | 'neighbour'
  final String peerId;
  final String peerName;
  final String about; // pet the chat is about
  int unread;
  final List<Msg> msgs;
  int replies; // canned replies sent so far (cycles through the list)

  Msg? get last => msgs.isEmpty ? null : msgs.last;
  DateTime get lastAt => last?.t ?? DateTime.fromMillisecondsSinceEpoch(0);

  Map<String, dynamic> toJson() => {'id': id, 'peerType': peerType, 'peerId': peerId, 'peerName': peerName, 'about': about, 'unread': unread, 'msgs': msgs.map((m) => m.toJson()).toList(), 'replies': replies};
  factory MsgThread.fromJson(Map<String, dynamic> j) => MsgThread(
        id: j['id'], peerType: j['peerType'] ?? 'neighbour', peerId: j['peerId'] ?? '', peerName: j['peerName'] ?? '', about: j['about'] ?? '', unread: j['unread'] ?? 0,
        msgs: _maps(j['msgs']).map(Msg.fromJson).toList(), replies: j['replies'] ?? 0,
      );
}

class ContentReport {
  ContentReport({required this.id, required this.kind, required this.ref, required this.why, this.note = '', required this.t});
  final String id, kind, ref, why, note; // kind: 'post' | 'lost' | 'adopt' | 'thread'
  final DateTime t;
  Map<String, dynamic> toJson() => {'id': id, 'kind': kind, 'ref': ref, 'why': why, 'note': note, 't': t.toIso8601String()};
  factory ContentReport.fromJson(Map<String, dynamic> j) => ContentReport(id: j['id'], kind: j['kind'] ?? '', ref: j['ref'] ?? '', why: j['why'] ?? '', note: j['note'] ?? '', t: _d(j['t']));
}

/// QR tag settings for one of the user's pets.
class PetTag {
  PetTag({required this.code, this.message = 'Friendly. Please help me get home.', this.lost = false, List<Reply>? scans}) : scans = scans ?? [];
  final String code; // "PP-7K2F"
  String message;
  bool lost;
  final List<Reply> scans; // by = where, text = note
  Map<String, dynamic> toJson() => {'code': code, 'message': message, 'lost': lost, 'scans': scans.map((s) => s.toJson()).toList()};
  factory PetTag.fromJson(Map<String, dynamic> j) =>
      PetTag(code: j['code'] ?? 'PP-0000', message: j['message'] ?? '', lost: j['lost'] ?? false, scans: _maps(j['scans']).map(Reply.fromJson).toList());
}

/// Community data: rooms, posts, lost & found, adoption, messages, reports and pet tags.
class CommunityStore extends Repo {
  @override
  String get storeKey => 'community';

  final List<Room> rooms = [];
  final List<Post> posts = [];
  final List<LostPet> lost = [];
  final List<AdoptListing> adopt = [];
  final List<BreedListing> breeding = [];
  final List<MsgThread> threads = [];
  final List<ContentReport> reports = [];
  final Map<String, PetTag> tags = {};


  // ------------------------------------------------------------------ cross-feature API

  /// Open lost & found reports near the user: lost pets first (most urgent), then newest.
  List<LostPet> nearbyLost({int limit = 3}) {
    final l = lost.where((x) => x.open).toList()
      ..sort((a, b) {
        if (a.isLost != b.isLost) return a.isLost ? -1 : 1;
        return b.when.compareTo(a.when);
      });
    return l.take(limit).toList();
  }

  int get unreadMessages => threads.fold(0, (n, t) => n + t.unread);

  // ------------------------------------------------------------------ static content

  static List<String> get reportReasons =>
      ((AppContent.instance.raw['REPORT_WHY'] as List?) ?? const ['Looks like spam or a scam', 'Asking for money', 'Rude or harmful', 'Wrong or fake information', 'Something else']).cast<String>();

  // ------------------------------------------------------------------ lookups

  Room? room(String? id) => rooms.where((r) => r.id == id).firstOrNull;
  List<Post> roomPosts(String roomId) => posts.where((p) => p.roomId == roomId).toList()..sort((a, b) => b.t.compareTo(a.t));
  List<Post> popular({int limit = 3}) {
    // The newest posts, ranked by likes and replies.
    final recent = (posts.toList()..sort((a, b) => b.t.compareTo(a.t))).take(6).toList()
      ..sort((a, b) => (b.likeCount + b.replies.length * 2).compareTo(a.likeCount + a.replies.length * 2));
    return recent.take(limit).toList();
  }

  Post? post(String id) => posts.where((p) => p.id == id).firstOrNull;
  LostPet? lostById(String? id) => lost.where((l) => l.id == id).firstOrNull;
  List<LostPet> openLost({String filter = 'all'}) {
    final l = lost.where((x) => x.open && (filter == 'all' || x.kind == filter)).toList()
      ..sort((a, b) {
        if (a.isLost != b.isLost) return a.isLost ? -1 : 1;
        return a.distKm.compareTo(b.distKm);
      });
    return l;
  }

  AdoptListing? adoptById(String? id) => adopt.where((a) => a.id == id).firstOrNull;
  MsgThread? thread(String? id) => threads.where((t) => t.id == id).firstOrNull;
  List<MsgThread> get sortedThreads => threads.toList()..sort((a, b) => b.lastAt.compareTo(a.lastAt));
  PetTag tagFor(String petId) => tags.putIfAbsent(petId, () {
        final code = (DateTime.now().microsecondsSinceEpoch ^ petId.hashCode).toRadixString(36).toUpperCase();
        return PetTag(code: 'PP-${code.substring(code.length - 4)}');
      });

  // ------------------------------------------------------------------ rooms & posts

  void toggleLike(String postId) {
    final p = post(postId);
    if (p == null) return;
    p.liked = !p.liked;
    save();
  }

  void toggleJoin(String roomId) {
    final r = room(roomId);
    if (r == null) return;
    r.joined = !r.joined;
    r.members += r.joined ? 1 : -1;
    save();
  }

  Post addPost({required String roomId, required String text, required String by, required String petName, required AvatarSpec avatar}) {
    final p = Post(id: newId('po'), roomId: roomId, by: by, petName: petName, avatar: avatar, text: text.trim(), t: DateTime.now(), mine: true);
    posts.add(p);
    final r = room(roomId);
    if (r != null && !r.joined) {
      r.joined = true;
      r.members++;
    }
    save();
    return p;
  }

  void addReply(String postId, String text, String by) {
    final p = post(postId);
    if (p == null || text.trim().isEmpty) return;
    p.replies.add(Reply(by: by, text: text.trim(), t: DateTime.now(), mine: true));
    save();
  }

  void deletePost(String postId) {
    posts.removeWhere((p) => p.id == postId && p.mine);
    save();
  }

  // ------------------------------------------------------------------ lost & found

  /// Saves a new report on this phone. A pet that already has an open lost report gets that report back
  /// (no duplicates).
  LostPet reportLost({required String kind, required String name, required String species, required String area, required String desc, required String by, required String phone, AvatarSpec? avatar, String? petId}) {
    if (kind == 'lost' && petId != null) {
      final open = lostReportFor(petId);
      if (open != null) return open;
    }
    final l = LostPet(
      id: newId('l'),
      kind: kind,
      name: name,
      species: species,
      area: area,
      when: DateTime.now(),
      desc: desc,
      distKm: 0,
      by: by,
      phone: phone,
      avatar: avatar,
      petId: petId,
      mine: true,
    );
    lost.insert(0, l);
    if (petId != null && kind == 'lost') tagFor(petId).lost = true;
    save();
    return l;
  }

  /// Change the details of one of the user's own posts.
  void updateLost(String lostId, {required String area, required String desc}) {
    final l = lostById(lostId);
    if (l == null || !l.mine) return;
    l
      ..area = area.trim()
      ..desc = desc.trim();
    save();
  }

  void addSighting(String lostId, String text, String by) {
    final l = lostById(lostId);
    if (l == null) return;
    l.sightings.add(Reply(by: by, text: text.trim(), t: DateTime.now(), mine: true));
    save();
  }

  void markReunited(String lostId) {
    final l = lostById(lostId);
    if (l == null) return;
    l.status = 'reunited';
    if (l.petId != null) tags[l.petId!]?.lost = false;
    save();
  }

  void deleteLost(String lostId) {
    final l = lostById(lostId);
    if (l == null || !l.mine) return;
    if (l.petId != null) tags[l.petId!]?.lost = false;
    lost.remove(l);
    save();
  }

  /// The user's open lost report for one of their pets.
  LostPet? lostReportFor(String petId) => lost.where((l) => l.mine && l.petId == petId && l.open).firstOrNull;

  // ------------------------------------------------------------------ breeding

  static const breedTraits = ['Vaccinated', 'Health checked', 'Calm', 'Good with other pets', 'Pedigree papers'];

  BreedListing? breedById(String? id) => breeding.where((b) => b.id == id).firstOrNull;
  BreedListing? myBreedListing(String petId) => breeding.where((b) => b.mine && b.petId == petId).firstOrNull;

  /// Why a pet can't be listed yet, or null when it can.
  static String? cannotBreed({required String name, required bool neutered, double? ageYears}) {
    if (neutered) return '$name is neutered, so $name can\'t be listed for breeding.';
    if (ageYears != null && ageYears < 1) return '$name is still young. Wait until $name is at least 1 year old.';
    return null;
  }

  /// Possible partners for a pet: same species, opposite sex. Same breed first, then nearest.
  List<BreedListing> matchesFor({required String species, required String sex, required String breed, bool sameBreed = false}) {
    String norm(String s) => s.toLowerCase().trim();
    bool same(BreedListing b) => breed.isNotEmpty && norm(b.breed) == norm(breed);
    final l = breeding.where((b) => !b.mine && b.species == species && b.sex != sex && (!sameBreed || same(b))).toList()
      ..sort((a, b) {
        if (same(a) != same(b)) return same(a) ? -1 : 1;
        return a.distKm.compareTo(b.distKm);
      });
    return l;
  }

  BreedListing listForBreeding({required String petId, required String name, required String species, required String breed, required String sex, double? ageYears, required String by, required AvatarSpec avatar, String note = '', List<String> traits = const []}) {
    final existing = myBreedListing(petId);
    if (existing != null) return existing;
    final b = BreedListing(id: newId('br'), name: name, species: species, breed: breed, sex: sex, ageYears: ageYears, area: 'Near you', by: by, note: note.trim(), avatar: avatar, traits: traits, petId: petId, mine: true);
    breeding.insert(0, b);
    save();
    return b;
  }

  void updateBreeding(String id, {required String note, required List<String> traits}) {
    final b = breedById(id);
    if (b == null || !b.mine) return;
    b
      ..note = note.trim()
      ..traits = traits;
    save();
  }

  void removeBreeding(String id) {
    final b = breedById(id);
    if (b == null || !b.mine) return;
    breeding.remove(b);
    save();
  }

  // ------------------------------------------------------------------ adoption

  void toggleSaved(String adoptId) {
    final a = adoptById(adoptId);
    if (a == null) return;
    a.saved = !a.saved;
    save();
  }

  // ------------------------------------------------------------------ messages

  /// Find or start a chat with a rescue, lost-pet poster or neighbour.
  MsgThread threadFor({required String type, required String peerId, required String peerName, String about = ''}) {
    final existing = threads.where((t) => t.peerType == type && t.peerId == peerId).firstOrNull;
    if (existing != null) return existing;
    final t = MsgThread(id: newId('th'), peerType: type, peerId: peerId, peerName: peerName, about: about);
    threads.add(t);
    save();
    return t;
  }

  void markRead(String threadId) {
    final t = thread(threadId);
    if (t == null || t.unread == 0) return;
    t.unread = 0;
    save();
  }


  /// Send a message. It is saved on this phone; nobody answers automatically.
  void send(String threadId, String text) {
    final t = thread(threadId);
    if (t == null || text.trim().isEmpty) return;
    t.msgs.add(Msg(from: 'me', text: text.trim(), t: DateTime.now()));
    save();
  }

  // ------------------------------------------------------------------ reports & tags

  void report({required String kind, required String ref, required String why, String note = ''}) {
    reports.insert(0, ContentReport(id: newId('rp'), kind: kind, ref: ref, why: why, note: note.trim(), t: DateTime.now()));
    save();
  }

  bool reported(String kind, String ref) => reports.any((r) => r.kind == kind && r.ref == ref);

  void setTagMessage(String petId, String message) {
    tagFor(petId).message = message.trim();
    save();
  }

  /// Demo: what happens when a finder shares their location from the tag page.
  void tagScanned(String petId, String where) {
    tagFor(petId).scans.insert(0, Reply(by: where, text: 'Someone is helping', t: DateTime.now()));
    save();
  }

  void setTagLost(String petId, bool v) {
    tagFor(petId).lost = v;
    save();
  }

  // ------------------------------------------------------------------ persistence

  @override
  void clear() {
    rooms.clear();
    posts.clear();
    lost.clear();
    adopt.clear();
    breeding.clear();
    threads.clear();
    reports.clear();
    tags.clear();
  }

  @override
  Map<String, dynamic> toJson() => {
        'rooms': rooms.map((x) => x.toJson()).toList(),
        'posts': posts.map((x) => x.toJson()).toList(),
        'lost': lost.map((x) => x.toJson()).toList(),
        'adopt': adopt.map((x) => x.toJson()).toList(),
        'breeding': breeding.map((x) => x.toJson()).toList(),
        'threads': threads.map((x) => x.toJson()).toList(),
        'reports': reports.map((x) => x.toJson()).toList(),
        'tags': tags.map((k, v) => MapEntry(k, v.toJson())),
      };

  @override
  void fromJson(Map<String, dynamic> j) {
    rooms.addAll(_maps(j['rooms']).map(Room.fromJson));
    posts.addAll(_maps(j['posts']).map(Post.fromJson));
    lost.addAll(_maps(j['lost']).map(LostPet.fromJson));
    adopt.addAll(_maps(j['adopt']).map(AdoptListing.fromJson));
    breeding.addAll(_maps(j['breeding']).map(BreedListing.fromJson));
    threads.addAll(_maps(j['threads']).map(MsgThread.fromJson));
    reports.addAll(_maps(j['reports']).map(ContentReport.fromJson));
    ((j['tags'] as Map?) ?? const {}).forEach((k, v) => tags[k as String] = PetTag.fromJson((v as Map).cast<String, dynamic>()));
  }

  /// The shared neighbourhood is always there, even for brand-new accounts with nothing saved yet.
  @override
  Future<void> attach(SharedPreferences prefs, String account) async {
    await super.attach(prefs, account);
    if (rooms.isEmpty) {
      _seedWorld();
      notifyListeners();
    }
    if (!breeding.any((b) => !b.mine)) {
      _seedBreeding(); // accounts saved before breeding existed
      notifyListeners();
    }
  }

  /// Neighbours' pets listed for breeding (demo data, both sexes of common breeds).
  void _seedBreeding() {
    BreedListing b(String id, String name, String species, String breed, String sex, double age, String area, double km, String by, String note, AvatarSpec av, List<String> traits) =>
        BreedListing(id: id, name: name, species: species, breed: breed, sex: sex, ageYears: age, area: area, distKm: km, by: by, note: note, avatar: av, traits: traits);
    breeding.addAll([
      b('br_max', 'Max', 'dog', 'Labrador Retriever', 'm', 3.2, 'Oak Park', 1.2, 'Ali', 'Friendly and gentle. Loves water and other dogs.', const AvatarSpec(species: 'dog', fur: '#E8C27A', pattern: 'none', mood: 'happy', acc: 'collar', accColor: '#2F7A4F'), ['Vaccinated', 'Health checked', 'Calm']),
      b('br_bella', 'Bella', 'dog', 'Labrador Retriever', 'f', 2.6, 'Riverside', 2.4, 'Sana', 'Sweet and playful. First litter.', const AvatarSpec(species: 'dog', fur: '#3B2A22', pattern: 'none', mood: 'happy', acc: 'bow', accColor: '#E26D9A'), ['Vaccinated', 'Health checked', 'Pedigree papers']),
      b('br_rocky', 'Rocky', 'dog', 'German Shepherd', 'm', 4.0, 'Hill Road', 3.1, 'Usman', 'Calm, well trained and great with kids.', const AvatarSpec(species: 'dog', fur: '#8A5A2B', ears: 'pointy', pattern: 'patch', mood: 'calm', acc: 'none'), ['Vaccinated', 'Health checked', 'Pedigree papers']),
      b('br_luna', 'Luna', 'dog', 'German Shepherd', 'f', 2.9, 'Maple Street', 1.8, 'Ayesha', 'Smart and loyal. Lives with a cat.', const AvatarSpec(species: 'dog', fur: '#6B4430', ears: 'pointy', pattern: 'patch', mood: 'happy', acc: 'collar', accColor: '#FF8A3D'), ['Vaccinated', 'Good with other pets']),
      b('br_charlie', 'Charlie', 'dog', 'Golden Retriever', 'm', 3.5, 'Westside', 2.0, 'Bilal', 'Big soft boy. Very relaxed.', const AvatarSpec(species: 'dog', fur: '#D9A066', pattern: 'none', mood: 'happy', acc: 'bandana', accColor: '#2C6FBF'), ['Vaccinated', 'Calm', 'Good with other pets']),
      b('br_daisy', 'Daisy', 'dog', 'Golden Retriever', 'f', 2.3, 'Lake View', 4.2, 'Hira', 'Happy and healthy. Meet at the park first.', const AvatarSpec(species: 'dog', fur: '#E8C27A', pattern: 'blaze', mood: 'happy', acc: 'bow', accColor: '#F5C04A'), ['Vaccinated', 'Health checked']),
      b('br_milo', 'Coco', 'dog', 'Beagle', 'f', 2.1, 'Oak Park', 0.9, 'Tom', 'Loves sniffing walks. Very social.', const AvatarSpec(species: 'dog', fur: '#A0612F', pattern: 'patch', mood: 'happy', acc: 'collar', accColor: '#2F7A4F'), ['Vaccinated', 'Good with other pets']),
      b('br_buddy', 'Buddy', 'dog', 'Beagle', 'm', 3.0, 'Riverside', 2.7, 'Zara', 'Classic beagle nose. Healthy and active.', const AvatarSpec(species: 'dog', fur: '#A0612F', pattern: 'blaze', mood: 'happy', acc: 'none'), ['Vaccinated', 'Health checked']),
      b('br_simba', 'Simba', 'cat', 'Persian', 'm', 2.8, 'Maple Street', 1.5, 'Fatima', 'Long white coat, very calm.', const AvatarSpec(species: 'cat', fur: '#F4F1EC', pattern: 'none', mood: 'calm', acc: 'collar', accColor: '#2C6FBF'), ['Vaccinated', 'Pedigree papers']),
      b('br_misty', 'Misty', 'cat', 'Persian', 'f', 2.2, 'Westside', 2.9, 'Noor', 'Gentle indoor cat.', const AvatarSpec(species: 'cat', fur: '#A9AFB5', pattern: 'none', mood: 'calm', acc: 'bow', accColor: '#E26D9A'), ['Vaccinated', 'Calm']),
      b('br_thumper', 'Thumper', 'rabbit', 'Holland Lop', 'm', 1.6, 'Oak Park', 1.1, 'Sara', 'Friendly lop, used to being handled.', const AvatarSpec(species: 'rabbit', fur: '#A0612F', ears: 'tall', pattern: 'none', mood: 'calm', acc: 'none'), ['Calm']),
    ]);
  }

  /// The neighbourhood (rooms, neighbours' posts, lost & found, rescues) for every account.
  void _seedWorld() {
    _seedBreeding();
    final now = DateTime.now();
    DateTime h(num hours) => now.subtract(Duration(minutes: (hours * 60).round()));

    rooms.addAll([
      Room(id: 'beagle', name: 'Beagle owners', desc: 'Noses, walks and snack thieves', members: 2400, style: 0),
      Room(id: 'puppy', name: 'First-year puppies', desc: 'Training, sleep and chewing', members: 8100, style: 1),
      Room(id: 'senior', name: 'Senior pets', desc: 'Comfort, joints and slower days', members: 3600, style: 2),
      Room(id: 'cats', name: 'New cat parents', desc: 'Litter, scratching, play and purrs', members: 3874, style: 3),
      Room(id: 'itchy', name: 'Itchy pets & allergies', desc: 'Skin, food allergies and what helped', members: 1660, style: 1),
      Room(id: 'small', name: 'Rabbits & small pets', desc: 'Rabbits, guinea pigs and hamsters', members: 1190, style: 2),
    ]);

    const biscuit = AvatarSpec(species: 'dog', fur: '#A0612F', pattern: 'blaze', mood: 'happy', acc: 'collar', accColor: '#2F7A4F');
    const pixel = AvatarSpec(species: 'cat', fur: '#A9AFB5', pattern: 'none', mood: 'calm', acc: 'bow', accColor: '#E26D9A');
    const rolo = AvatarSpec(species: 'dog', fur: '#6B4430', ears: 'pointy', pattern: 'patch', mood: 'happy', acc: 'bandana', accColor: '#2C6FBF');
    const nala = AvatarSpec(species: 'dog', fur: '#EFD9B4', pattern: 'none', mood: 'sleepy', acc: 'none');
    const tofu = AvatarSpec(species: 'cat', fur: '#F4F1EC', pattern: 'spots', mood: 'happy', acc: 'collar', accColor: '#F5C04A');
    const pip = AvatarSpec(species: 'rabbit', fur: '#A0612F', ears: 'tall', pattern: 'blaze', mood: 'calm', acc: 'none');
    const ziggy = AvatarSpec(species: 'dog', fur: '#F4F1EC', ears: 'pointy', pattern: 'spots', mood: 'happy', acc: 'glasses', accColor: '#2C6FBF');

    Post p(String id, String room, String by, String pet, AvatarSpec av, String text, num hoursAgo, int likes, List<Reply> replies) =>
        Post(id: id, roomId: room, by: by, petName: pet, avatar: av, text: text, t: h(hoursAgo), likes: likes, replies: replies);
    Reply r(String by, String text, num hoursAgo) => Reply(by: by, text: text, t: h(hoursAgo));

    posts.addAll([
      p('po1', 'beagle', 'Hira', 'Biscuit', biscuit, 'Biscuit finally walks past squirrels without pulling. Ten minutes of treat training a day for two weeks did it.', 1, 48, [
        r('Tom', 'This gives me hope! Which treats did you use?', .8),
        r('Hira', 'Tiny bits of cheese. High value for squirrel moments only.', .6),
      ]),
      p('po2', 'cats', 'Omar', 'Pixel', pixel, 'Which scratching post actually survived your cat? Pixel has destroyed two in a month.', 3, 21, [
        r('Leah', 'Get a tall, heavy one that doesn\'t wobble. Put it near where she sleeps.', 2.5),
        r('Nina', 'Sisal rope, not carpet. Ours has lasted two years.', 2),
      ]),
      p('po3', 'puppy', 'Jenna', 'Rolo', rolo, 'Night three with our new puppy. He cries in the crate at 2 AM. Do we go to him or wait?', 5, 34, [
        r('Maya', 'Quick quiet potty trip, no play, straight back. It passed in a week for us.', 4.5),
      ]),
      p('po4', 'senior', 'Priya', 'Nala', nala, 'Nala is 13 and slower on stairs now. A rug on the wooden steps made a big difference to her grip.', 7, 27, [
        r('Leo', 'Great tip. We did the same and added a ramp to the car.', 6),
      ]),
      p('po5', 'itchy', 'Aisha', 'Ziggy', ziggy, 'Fish-based food finally stopped Ziggy\'s itching. It took about 8 weeks to see a difference, so don\'t give up early.', 9, 19, []),
      p('po6', 'small', 'Leo', 'Pip', pip, 'Best hay for a fussy bunny? Pip turns her nose up at everything except the expensive one.', 11, 9, [
        r('Nina', 'Mine loves second-cut timothy hay. Try mixing a little in first.', 10),
      ]),
      p('po7', 'cats', 'Maria', 'Tofu', tofu, 'Tofu learned to high-five in two days. Cats can be trained, who knew!', 20, 41, [
        r('Omar', 'Okay now I need the method.', 19),
      ]),
      p('po8', 'beagle', 'Tom', 'Rolo', rolo, 'Our beagle ate a whole sandwich off the counter while I turned around. Any tips for counter surfing?', 30, 15, [
        r('Hira', 'Keep the counters empty for a few weeks and reward four paws on the floor.', 28),
      ]),
    ]);

    lost.addAll([
      LostPet(
        id: 'l_luna', kind: 'lost', name: 'Luna', species: 'cat', area: 'Oak Street', when: h(2), distKm: 0.8, by: 'Ayesha R.', phone: '(555) 014-2290',
        desc: 'Ginger tabby, very shy. Blue collar with a bell. Indoor cat, so she may hide under cars or in gardens. Please don\'t chase her.',
        avatar: const AvatarSpec(species: 'cat', fur: '#E08A3C', pattern: 'spots', mood: 'calm', acc: 'collar', accColor: '#2C6FBF'),
        sightings: [Reply(by: 'Sam T.', text: 'I think I saw a ginger cat under a car near the bakery about an hour ago.', t: h(1))],
      ),
      LostPet(
        id: 'l_coco', kind: 'lost', name: 'Coco', species: 'dog', area: 'Elm Road park', when: h(5), distKm: 1.1, by: 'Jenna M.', phone: '(555) 013-4471',
        desc: 'Small brown Cavapoo with a red harness. Very friendly and microchipped. Comes to the sound of a squeaky toy.',
        avatar: const AvatarSpec(species: 'dog', fur: '#A0612F', ears: 'floppy', pattern: 'none', mood: 'happy', acc: 'bandana', accColor: '#B42318'),
      ),
      LostPet(
        id: 'l_lab', kind: 'found', name: 'Black lab mix, no tag', species: 'dog', area: 'Riverside Park', when: h(5), distKm: 1.4, by: 'Daniel K.', phone: '(555) 019-3302',
        desc: 'Found near the river path. Friendly, a bit thin, no collar. Safe with me for now and I\'ll take him to an animal shelter to scan for a microchip.',
        avatar: const AvatarSpec(species: 'dog', fur: '#4A4A4F', pattern: 'blaze', mood: 'calm', acc: 'none'),
      ),
      LostPet(
        id: 'l_grey', kind: 'found', name: 'Grey cat, blue collar', species: 'cat', area: 'Elm Road', when: h(9), distKm: 0.9, by: 'Maria G.', phone: '(555) 011-8820',
        desc: 'Grey cat with a blue collar, no tag. Safe indoors with me.',
        avatar: const AvatarSpec(species: 'cat', fur: '#A9AFB5', ears: 'pointy', pattern: 'none', mood: 'sleepy', acc: 'collar', accColor: '#2C6FBF'),
      ),
      LostPet(
        id: 'l_thumper', kind: 'lost', name: 'Thumper', species: 'rabbit', area: 'Birch Lane', when: h(26), distKm: 1.6, by: 'Leo W.', phone: '(555) 016-5512',
        desc: 'White rabbit with brown ears. Escaped from a garden hutch. Loves dandelions.',
        avatar: const AvatarSpec(species: 'rabbit', fur: '#F4F1EC', ears: 'tall', pattern: 'patch', mood: 'calm', acc: 'none'),
      ),
    ]);

    adopt.addAll([
      AdoptListing(id: 'ad_pumpkin', name: 'Pumpkin', species: 'dog', breed: 'Terrier mix', age: '1 yr', area: 'Oak Park', by: 'Shelter Home', traits: ['Good with kids', 'Vaccinated', 'Neutered'],
          desc: 'Playful and loves people. Knows sit and paw. Would love a home with a garden and someone around most of the day.',
          avatar: const AvatarSpec(species: 'dog', fur: '#E08A3C', pattern: 'none', mood: 'happy', acc: 'bandana', accColor: '#2C6FBF')),
      AdoptListing(id: 'ad_smokey', name: 'Smokey', species: 'cat', breed: 'Domestic shorthair', age: '4 yrs', area: 'Westside', by: 'Paws Rescue', traits: ['Calm', 'Indoor', 'Vaccinated'],
          desc: 'A gentle lap cat who likes quiet evenings. Best as the only pet. Litter trained.',
          avatar: const AvatarSpec(species: 'cat', fur: '#4A4A4F', pattern: 'blaze', mood: 'happy', acc: 'none')),
      AdoptListing(id: 'ad_clover', name: 'Clover', species: 'rabbit', breed: 'Netherland Dwarf', age: '8 mo', area: 'Birch Lane', by: 'Bunny Haven', traits: ['Litter trained', 'Curious'],
          desc: 'Curious and litter trained. Needs a home with lots of floor time and a friend to binky with.',
          avatar: const AvatarSpec(species: 'rabbit', fur: '#F4F1EC', pattern: 'spots', mood: 'happy', acc: 'bow', accColor: '#2F7A4F')),
      AdoptListing(id: 'ad_bruno', name: 'Bruno', species: 'dog', breed: 'Boxer mix', age: '6 yrs', area: 'City centre', by: 'City Shelter', traits: ['Loves walks', 'Only dog'],
          desc: 'A gentle giant who loves long walks and naps. House trained and calm indoors.',
          avatar: const AvatarSpec(species: 'dog', fur: '#6B4430', pattern: 'patch', mood: 'happy', acc: 'collar', accColor: '#FF8A3D')),
      AdoptListing(id: 'ad_hazel', name: 'Hazel and Nutmeg', species: 'guinea', breed: 'Bonded pair', age: '2 yrs', area: 'Oak Park', by: 'Nina S.', traits: ['Bonded pair', 'Cage included'],
          desc: 'A sweet pair moving abroad with their family. They must stay together. Cage and supplies included.',
          avatar: const AvatarSpec(species: 'rabbit', fur: '#A0612F', ears: 'round', pattern: 'blaze', mood: 'calm', acc: 'none')),
      AdoptListing(id: 'ad_mochi', name: 'Mochi', species: 'cat', breed: 'Ragdoll mix', age: '2 yrs', area: 'Lake Ave', by: 'Happy Tails Rescue', traits: ['Friendly', 'Good with cats'],
          desc: 'Fluffy, chatty and follows you around. Gets on with other cats.',
          avatar: const AvatarSpec(species: 'cat', fur: '#EFD9B4', pattern: 'patch', mood: 'calm', acc: 'bow', accColor: '#E26D9A')),
    ]);

  }

  @override
  void seedDemo(Object services) {
    final s = services as AppServices;
    final now = DateTime.now();
    DateTime h(num hours) => now.subtract(Duration(minutes: (hours * 60).round()));
    clear();
    _seedWorld();
    final pets = s.pets.pets;
    final dog = pets.where((p) => p.species == 'dog').firstOrNull ?? pets.firstOrNull;
    final me = s.account.firstName;

    if (dog != null) {
      posts.add(Post(id: 'po_me', roomId: 'beagle', by: me, petName: dog.name, avatar: dog.avatar, text: '${dog.name} has a chicken allergy. What treats do your beagles love that are chicken-free?', t: h(28), likes: 12, mine: true, replies: [
        Reply(by: 'Hira', text: 'Dried sweet potato chews! Biscuit goes wild for them.', t: h(27)),
        Reply(by: 'Tom', text: 'Salmon training treats work well for us.', t: h(25)),
      ]));
      room('beagle')!.joined = true;
      tagFor(dog.id).scans.add(Reply(by: 'Near Maple Street park', text: 'Test scan', t: now.subtract(const Duration(days: 12))));
    }
    room('senior')!.joined = true;
    room('cats')!.joined = true;
    posts.firstWhere((p) => p.id == 'po2').liked = true;

    threads.addAll([
      MsgThread(id: 'th_shelter', peerType: 'adopt', peerId: 'ad_pumpkin', peerName: 'Shelter Home', about: 'Pumpkin', replies: 1, msgs: [
        Msg(from: 'me', text: 'Hi, is Pumpkin still looking for a home?', t: h(26)),
        Msg(from: 'peer', text: 'Yes! Would you like to visit this weekend?', t: h(25)),
      ]),
      MsgThread(id: 'th_hira', peerType: 'neighbour', peerId: 'hira', peerName: 'Hira (Biscuit)', about: dog?.name ?? '', replies: 1, msgs: [
        Msg(from: 'peer', text: 'Hi! Saw your post. Want to meet at the park for a beagle walk on Saturday?', t: h(20)),
        Msg(from: 'me', text: 'Yes please, ${dog?.name ?? 'we'}\'d love that!', t: h(19)),
      ]),
    ]);

    save();
  }
}
