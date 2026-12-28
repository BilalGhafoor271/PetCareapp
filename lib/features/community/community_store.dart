import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/avatar/avatar_spec.dart';
import '../../data/app_services.dart';
import '../../data/content.dart';
import '../../data/repo.dart';
import 'lost_pictures.dart';

// Lost & found is shared with everyone through the online database ([LostRemote]). The rest of the
// community (rooms, the user's own posts, reports and tag settings) is the user's own data. Sample
// neighbours, posts, listings and chats exist only in the demo account used by the tests.

DateTime _d(dynamic v) => v is String ? parseIso(v) : DateTime.now();
List<Map<String, dynamic>> _maps(dynamic v) => ((v as List?) ?? const []).map((e) => (e as Map).cast<String, dynamic>()).toList();
AvatarSpec _av(dynamic v) => AvatarSpec.fromJson((v as Map?)?.cast<String, dynamic>());

/// A reply under a post, or a sighting under a lost/found report.
class Reply {
  Reply({required this.by, required this.text, required this.t, this.mine = false, this.km});
  final String by;
  final String text;
  final DateTime t;
  final bool mine;
  final double? km; // sightings: how far from the owner's home
  Map<String, dynamic> toJson() => {'by': by, 'text': text, 't': t.toIso8601String(), 'mine': mine, if (km != null) 'km': km};
  factory Reply.fromJson(Map<String, dynamic> j) => Reply(by: j['by'] ?? '', text: j['text'] ?? '', t: _d(j['t']), mine: j['mine'] ?? false, km: (j['km'] as num?)?.toDouble());
}

class Post {
  Post({required this.id, required this.roomId, required this.by, required this.petName, required this.avatar, required this.text, required this.t, this.likes = 0, this.liked = false, List<Reply>? replies, this.mine = false, this.photo, this.area = ''})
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
  final String? photo; // a photo on this phone (own posts)
  final String area; // optional neighbourhood the post is about

  String get who => petName.isEmpty ? by : '$by and $petName';
  int get likeCount => likes + (liked ? 1 : 0);

  Map<String, dynamic> toJson() => {
        'id': id, 'roomId': roomId, 'by': by, 'petName': petName, 'avatar': avatar.toJson(), 'text': text, 't': t.toIso8601String(),
        'likes': likes, 'liked': liked, 'replies': replies.map((r) => r.toJson()).toList(), 'mine': mine,
        if (photo != null) 'photo': photo, if (area.isNotEmpty) 'area': area,
      };
  factory Post.fromJson(Map<String, dynamic> j) => Post(
        id: j['id'], roomId: j['roomId'] ?? '', by: j['by'] ?? '', petName: j['petName'] ?? '', avatar: _av(j['avatar']), text: j['text'] ?? '', t: _d(j['t']),
        likes: j['likes'] ?? 0, liked: j['liked'] ?? false, replies: _maps(j['replies']).map(Reply.fromJson).toList(), mine: j['mine'] ?? false,
        photo: j['photo'] as String?, area: j['area'] ?? '',
      );
}

class Room {
  Room({required this.id, required this.name, required this.desc, required this.members, required this.style, this.joined = false, this.pet = '', this.fresh = 0});
  final String id;
  final String name;
  final String desc;
  int members;
  final int style; // card tint on the tab: 0 amber, 1 sky, 2 sage, 3 clay
  bool joined;
  final String pet; // sample pet whose photo stands for the room ("Biscuit")
  int fresh; // posts since the room was last opened

  /// The room's face: its own pet, or a sample pet for rooms saved before rooms had one.
  String get face => pet.isNotEmpty ? pet : const {'beagle': 'Biscuit', 'cats': 'Miso', 'walkers': 'Bruno', 'puppy': 'Coco', 'senior': 'Bella', 'itchy': 'Max', 'small': 'Clover'}[id] ?? '';

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'desc': desc, 'members': members, 'style': style, 'joined': joined, 'pet': pet, 'fresh': fresh};
  factory Room.fromJson(Map<String, dynamic> j) => Room(
      id: j['id'], name: j['name'] ?? '', desc: j['desc'] ?? '', members: j['members'] ?? 0, style: j['style'] ?? 0, joined: j['joined'] ?? false, pet: j['pet'] ?? '', fresh: j['fresh'] ?? 0);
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
    this.looks = '',
    this.photo,
    this.photoKey,
    this.avatarId,
    this.since,
    this.lat,
    this.lng,
    this.synced = true,
  })  : avatar = avatar ?? AvatarSpec.forSpecies(species),
        sightings = sightings ?? [];

  final String id;
  final String kind; // 'lost' | 'found'
  final String name; // "Luna, ginger tabby" style short title, or "Unknown"
  final String species;
  String area;
  final DateTime when;
  String desc;
  double distKm;
  final String by;
  String phone;
  final AvatarSpec avatar;
  String status; // 'open' | 'reunited'
  final String? petId; // the user's own pet, when they reported it lost
  final bool mine;
  final List<Reply> sightings;
  final String looks; // short description for lists: "ginger cat"
  final String? photo; // the photo on this phone (the user's own reports)
  String? photoKey; // the photo online, for everyone ('<user id>/<report id>.jpg' in lost-photos)
  final String? avatarId; // with no photo: the pet's own avatar (lost) or one of its kind (found)
  final int? since; // year the poster joined
  double? lat, lng; // where it was last seen / found
  bool synced; // false: the user's own post is not in the online database yet (made offline)

  /// "Luna · ginger cat", or just the name.
  String get title => looks.isEmpty ? name : '$name · $looks';

  bool get isLost => kind == 'lost';
  bool get open => status == 'open';

  Map<String, dynamic> toJson() => {
        'id': id, 'kind': kind, 'name': name, 'species': species, 'area': area, 'when': when.toIso8601String(), 'desc': desc, 'distKm': distKm,
        'by': by, 'phone': phone, 'avatar': avatar.toJson(), 'status': status, 'petId': petId, 'mine': mine, 'sightings': sightings.map((s) => s.toJson()).toList(),
        if (looks.isNotEmpty) 'looks': looks, if (photo != null) 'photo': photo, if (photoKey != null) 'photoKey': photoKey,
        if (avatarId != null) 'avatarId': avatarId, if (since != null) 'since': since,
        if (lat != null) 'lat': lat, if (lng != null) 'lng': lng, if (!synced) 'synced': false,
      };
  factory LostPet.fromJson(Map<String, dynamic> j) => LostPet(
        id: j['id'], kind: j['kind'] ?? 'lost', name: j['name'] ?? '', species: j['species'] ?? 'dog', area: j['area'] ?? '', when: _d(j['when']), desc: j['desc'] ?? '',
        distKm: (j['distKm'] as num?)?.toDouble() ?? 0.5, by: j['by'] ?? '', phone: j['phone'] ?? '', avatar: _av(j['avatar']), status: j['status'] ?? 'open',
        petId: j['petId'], mine: j['mine'] ?? false, sightings: _maps(j['sightings']).map(Reply.fromJson).toList(),
        looks: j['looks'] ?? '', photo: j['photo'] as String?, photoKey: j['photoKey'] as String?, avatarId: j['avatarId'] as String?, since: j['since'] as int?,
        lat: (j['lat'] as num?)?.toDouble(), lng: (j['lng'] as num?)?.toDouble(), synced: j['synced'] ?? true,
      );
}

/// The online Lost & found (our server), so every user sees every report. Set by AppServices when the
/// user is signed in to an online account; null in the demo account and tests (phone only).
abstract class LostRemote {
  /// The signed-in user's id (to tell their own reports apart).
  String? get myId;

  /// Open reports, and ones reunited in the last month, each with its sightings.
  Future<List<Map<String, dynamic>>> fetchLost();
  Future<bool> putLost(Map<String, dynamic> row);
  Future<bool> setLost(String id, Map<String, dynamic> changes);
  Future<bool> removeLost(String id);
  Future<bool> addLostSighting(String reportId, String byName, String text);

  /// Uploads the photo of one of the user's reports; its key, or null when that failed.
  Future<String?> uploadLostPhoto(String reportId, Uint8List bytes);
  Future<Uint8List> downloadLostPhoto(String key);
  Future<bool> removeLostPhoto(String key);

  /// Everyone's breeding listings (table `breed_listings`).
  Future<List<Map<String, dynamic>>> fetchBreeding();

  /// Adds or changes one of the user's listings (one per pet).
  Future<bool> putBreeding(Map<String, dynamic> row);
  Future<bool> removeBreeding(String petId);
}

/// A random UUID (v4), so a report has the same id on the phone and online.
String newUuid() {
  final r = math.Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

class AdoptListing {
  AdoptListing({required this.id, required this.name, required this.species, required this.breed, required this.age, required this.area, required this.by, required this.desc, required this.avatar, this.traits = const [], this.saved = false, this.size = '', this.sex = '', this.distKm = 0, this.replies = ''});
  final String id, name, species, breed, age, area, by, desc;
  final AvatarSpec avatar;
  final List<String> traits;
  bool saved;
  final String size; // 'Small' | 'Medium' | 'Large' ('' = not given)
  final String sex; // 'm' | 'f' | ''
  final double distKm;
  final String replies; // how fast the lister usually replies: "about a day"

  String get sexLabel => switch (sex) { 'm' => 'Male', 'f' => 'Female', _ => '' };
  bool get small => const ['rabbit', 'guinea', 'hamster', 'ferret', 'bird'].contains(species);

  Map<String, dynamic> toJson() => {
        'id': id, 'name': name, 'species': species, 'breed': breed, 'age': age, 'area': area, 'by': by, 'desc': desc, 'avatar': avatar.toJson(), 'traits': traits, 'saved': saved,
        'size': size, 'sex': sex, 'distKm': distKm, 'replies': replies,
      };
  factory AdoptListing.fromJson(Map<String, dynamic> j) => AdoptListing(
        id: j['id'], name: j['name'] ?? '', species: j['species'] ?? 'dog', breed: j['breed'] ?? '', age: j['age'] ?? '', area: j['area'] ?? '', by: j['by'] ?? '', desc: j['desc'] ?? '',
        avatar: _av(j['avatar']), traits: ((j['traits'] as List?) ?? const []).cast<String>(), saved: j['saved'] ?? false,
        size: j['size'] ?? '', sex: j['sex'] ?? '', distKm: (j['distKm'] as num?)?.toDouble() ?? 0, replies: j['replies'] ?? '',
      );
}

/// A pet listed as a breeding partner. Online accounts share listings with everyone ([LostRemote]);
/// the demo account has sample neighbours' listings.
class BreedListing {
  BreedListing({required this.id, required this.name, required this.species, required this.breed, required this.sex, this.ageYears, this.area = '', this.distKm = 0, required this.by, this.note = '', AvatarSpec? avatar, this.traits = const [], this.petId, this.mine = false,
      this.userId, this.avatarId, this.lat, this.lng, this.synced = true})
      : avatar = avatar ?? AvatarSpec.forSpecies(species);
  final String id, name, species, breed, sex, area, by; // sex: 'm' | 'f'
  final double? ageYears;
  final double distKm;
  String note;
  List<String> traits;
  final AvatarSpec avatar;
  final String? petId; // the user's own pet
  final bool mine;

  /// The owner's account (online listings): "Message" opens a direct chat with them.
  final String? userId;

  /// The pet's avatar from its home page (a sticker id), shown instead of the drawing.
  final String? avatarId;

  /// Roughly where (2 decimals, about 1 km), for the distance.
  final double? lat, lng;

  /// False while the user's own listing is waiting to be sent online.
  bool synced;

  String get sexLabel => sex == 'f' ? 'Female' : 'Male';
  String get ageLabel {
    final a = ageYears;
    if (a == null) return '';
    return a < 1 ? '${(a * 12).round()} mo' : '${a.floor()} yr${a.floor() == 1 ? '' : 's'}';
  }

  Map<String, dynamic> toJson() => {
        'id': id, 'name': name, 'species': species, 'breed': breed, 'sex': sex, 'ageYears': ageYears, 'area': area, 'distKm': distKm, 'by': by, 'note': note,
        'avatar': avatar.toJson(), 'traits': traits, 'petId': petId, 'mine': mine,
        if (userId != null) 'userId': userId, if (avatarId != null) 'avatarId': avatarId, if (lat != null) 'lat': lat, if (lng != null) 'lng': lng, if (!synced) 'synced': false,
      };
  factory BreedListing.fromJson(Map<String, dynamic> j) => BreedListing(
        id: j['id'], name: j['name'] ?? '', species: j['species'] ?? 'dog', breed: j['breed'] ?? '', sex: j['sex'] ?? 'm', ageYears: (j['ageYears'] as num?)?.toDouble(),
        area: j['area'] ?? '', distKm: (j['distKm'] as num?)?.toDouble() ?? 0, by: j['by'] ?? '', note: j['note'] ?? '', avatar: _av(j['avatar']),
        traits: ((j['traits'] as List?) ?? const []).cast<String>(), petId: j['petId'], mine: j['mine'] ?? false,
        userId: j['userId'], avatarId: j['avatarId'], lat: (j['lat'] as num?)?.toDouble(), lng: (j['lng'] as num?)?.toDouble(), synced: j['synced'] ?? true,
      );
}

class Msg {
  Msg({required this.from, required this.text, required this.t, this.photo});
  final String from; // 'me' | 'peer' | 'sys'
  final String text;
  final DateTime t;
  final String? photo; // a photo on this phone
  bool get mine => from == 'me';
  Map<String, dynamic> toJson() => {'from': from, 'text': text, 't': t.toIso8601String(), if (photo != null) 'photo': photo};
  factory Msg.fromJson(Map<String, dynamic> j) => Msg(from: j['from'] ?? 'peer', text: j['text'] ?? '', t: _d(j['t']), photo: j['photo'] as String?);
}

/// A meet-up agreed in a chat ("Sat, Dec 12 · 10:00 AM · Oak Park, north gate").
class MeetUp {
  MeetUp({required this.t, required this.place, this.added = false});
  final DateTime t;
  final String place;
  bool added; // the user saved it
  Map<String, dynamic> toJson() => {'t': t.toIso8601String(), 'place': place, 'added': added};
  factory MeetUp.fromJson(Map<String, dynamic> j) => MeetUp(t: _d(j['t']), place: j['place'] ?? '', added: j['added'] ?? false);
}

class MsgThread {
  MsgThread({required this.id, required this.peerType, required this.peerId, required this.peerName, this.about = '', this.unread = 0, List<Msg>? msgs, this.replies = 0, this.peerPet = '', this.meet}) : msgs = msgs ?? [];
  final String id;
  final String peerType; // 'adopt' | 'lost' | 'breed' | 'neighbour'
  final String peerId;
  final String peerName;
  final String about; // pet the chat is about
  int unread;
  final List<Msg> msgs;
  int replies; // canned replies sent so far (cycles through the list)
  final String peerPet; // the other person's own pet (neighbours), e.g. "Biscuit"
  MeetUp? meet;

  /// The pet shown next to the other person: their own pet, or the listed pet the chat is about.
  String get pet => peerPet.isNotEmpty ? peerPet : (peerType == 'neighbour' ? (RegExp(r'\((.+)\)$').firstMatch(peerName)?.group(1) ?? '') : about);

  /// "Hira", "Ayesha" (a trailing initial is dropped), "Shelter Home".
  String get peerShort => peerName.replaceAll(RegExp(r'\s*\(.*\)$'), '').replaceAll(RegExp(r'\s+[A-Z]\.$'), '').trim();

  Msg? get last => msgs.isEmpty ? null : msgs.last;
  DateTime get lastAt => last?.t ?? DateTime.fromMillisecondsSinceEpoch(0);

  Map<String, dynamic> toJson() => {'id': id, 'peerType': peerType, 'peerId': peerId, 'peerName': peerName, 'about': about, 'unread': unread, 'msgs': msgs.map((m) => m.toJson()).toList(), 'replies': replies,
        if (peerPet.isNotEmpty) 'peerPet': peerPet, if (meet != null) 'meet': meet!.toJson()};
  factory MsgThread.fromJson(Map<String, dynamic> j) => MsgThread(
        id: j['id'], peerType: j['peerType'] ?? 'neighbour', peerId: j['peerId'] ?? '', peerName: j['peerName'] ?? '', about: j['about'] ?? '', unread: j['unread'] ?? 0,
        msgs: _maps(j['msgs']).map(Msg.fromJson).toList(), replies: j['replies'] ?? 0,
        peerPet: j['peerPet'] ?? '', meet: j['meet'] is Map ? MeetUp.fromJson((j['meet'] as Map).cast<String, dynamic>()) : null,
      );
}

class ContentReport {
  ContentReport({required this.id, required this.kind, required this.ref, required this.why, this.note = '', required this.t});
  final String id, kind, ref, why, note; // kind: 'post' | 'reply' | 'lost' | 'adopt' | 'breed' | 'thread' | 'msg'
  final DateTime t;
  Map<String, dynamic> toJson() => {'id': id, 'kind': kind, 'ref': ref, 'why': why, 'note': note, 't': t.toIso8601String()};
  factory ContentReport.fromJson(Map<String, dynamic> j) => ContentReport(id: j['id'], kind: j['kind'] ?? '', ref: j['ref'] ?? '', why: j['why'] ?? '', note: j['note'] ?? '', t: _d(j['t']));
}

/// QR tag settings for one of the user's pets.
class PetTag {
  PetTag({required this.code, this.message = 'Friendly. Please help me get home.', this.lost = false, List<Reply>? scans, this.showName = true, this.showMessage = true, this.showAllergies = true, this.showPhone = false})
      : scans = scans ?? [];
  final String code; // "PP-7K2F"
  String message;
  bool lost;
  final List<Reply> scans; // by = where, text = note
  // what the tag shows ("On the tag")
  bool showName, showMessage, showAllergies, showPhone;
  Map<String, dynamic> toJson() => {
        'code': code, 'message': message, 'lost': lost, 'scans': scans.map((s) => s.toJson()).toList(),
        'showName': showName, 'showMessage': showMessage, 'showAllergies': showAllergies, 'showPhone': showPhone,
      };
  factory PetTag.fromJson(Map<String, dynamic> j) => PetTag(
        code: j['code'] ?? 'PP-0000', message: j['message'] ?? '', lost: j['lost'] ?? false, scans: _maps(j['scans']).map(Reply.fromJson).toList(),
        showName: j['showName'] ?? true, showMessage: j['showMessage'] ?? true, showAllergies: j['showAllergies'] ?? true, showPhone: j['showPhone'] ?? false,
      );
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

  /// People the user blocked: key (see [personKey]) → the name as shown. Their posts, replies,
  /// listings and chats are hidden everywhere and they can't be messaged.
  final Map<String, String> blocked = {};

  /// Things the user reported or hid ('post|id', 'reply|postId|index', 'lost|id', ...): hidden for them.
  final Set<String> hidden = {};

  /// The user agreed to the community rules (asked once, before the first post, reply or message).
  bool rulesOk = false;

  /// Last place the map was centred on (the phone's location when allowed).
  double? mapLat, mapLng;

  /// The shared online Lost & found, or null (phone only).
  LostRemote? remote;
  bool _refreshing = false;

  static Map<String, dynamic> _row(LostPet l) => {
        'id': l.id, 'kind': l.kind, 'name': l.name, 'species': l.species, 'looks': l.looks, 'area': l.area, 'description': l.desc,
        'phone': l.phone, 'poster_name': l.by, 'avatar': l.avatar.toJson(), 'pet_id': l.petId, 'lat': l.lat, 'lng': l.lng, 'status': l.status,
        'photo': l.photoKey, 'avatar_id': l.avatarId, 'created_at': l.when.toUtc().toIso8601String(),
      };

  /// Sends one of the user's reports: its photo first (when it has one), then the report.
  Future<bool> _send(LostPet l) async {
    final rem = remote;
    if (rem == null) return false;
    final local = l.photo;
    if (l.photoKey == null && local != null) {
      final f = File(local);
      if (f.existsSync()) {
        final key = await rem.uploadLostPhoto(l.id, await f.readAsBytes());
        if (key == null) return false; // try again later, with the photo
        l.photoKey = key;
      }
    }
    return rem.putLost(_row(l));
  }

  LostPet _fromRow(Map<String, dynamic> r, String? me, LostPet? local) {
    final lat = (r['lat'] as num?)?.toDouble(), lng = (r['lng'] as num?)?.toDouble();
    final mine = me != null && r['user_id'] == me;
    final sightings = [
      for (final x in _maps(r['lost_found_sightings']))
        Reply(by: '${x['by_name'] ?? ''}', text: '${x['text'] ?? ''}', t: _d(x['created_at']), mine: me != null && x['user_id'] == me),
    ];
    return LostPet(
      id: r['id'] as String,
      kind: r['kind'] as String? ?? 'lost',
      name: r['name'] as String? ?? '',
      species: r['species'] as String? ?? 'dog',
      area: r['area'] as String? ?? '',
      when: _d(r['created_at']),
      desc: r['description'] as String? ?? '',
      distKm: lat != null && lng != null && mapLat != null && mapLng != null ? kmBetween(mapLat!, mapLng!, lat, lng) : 0,
      by: r['poster_name'] as String? ?? '',
      phone: r['phone'] as String? ?? '',
      avatar: _av(r['avatar']),
      status: r['status'] as String? ?? 'open',
      petId: mine ? (r['pet_id'] as String? ?? local?.petId) : null,
      mine: mine,
      sightings: sightings,
      looks: r['looks'] as String? ?? '',
      photo: mine ? local?.photo : null,
      photoKey: r['photo'] as String?,
      avatarId: r['avatar_id'] as String?,
      lat: lat,
      lng: lng,
    );
  }

  /// Loads every report from the online Lost & found (and sends the user's reports made offline).
  Future<void> refreshLost() async {
    final rem = remote;
    if (rem == null || _refreshing) return;
    _refreshing = true;
    try {
      for (final l in lost.where((l) => l.mine && !l.synced).toList()) {
        if (await _send(l)) l.synced = true;
      }
      final rows = await rem.fetchLost();
      final me = rem.myId;
      final local = {for (final l in lost) l.id: l};
      final fresh = [for (final r in rows) _fromRow(r, me, local[r['id']])];
      final ids = fresh.map((l) => l.id).toSet();
      final pending = lost.where((l) => l.mine && !l.synced && !ids.contains(l.id));
      lost
        ..clear()
        ..addAll([...pending, ...fresh]);
      unawaited(LostPhotoCache.instance.keepOnly({for (final l in lost) ?l.photoKey}));
      // the pet tag's "lost" switch follows the user's open reports
      for (final t in tags.entries) {
        t.value.lost = lost.any((l) => l.mine && l.open && l.isLost && l.petId == t.key);
      }
      save();
    } catch (e) {
      debugPrint('Lost & found: could not refresh: $e');
    } finally {
      _refreshing = false;
    }
  }


  // ------------------------------------------------------------------ cross-feature API

  /// Open lost & found reports near the user: lost pets first (most urgent), then newest.
  List<LostPet> nearbyLost({int limit = 3}) {
    final l = lost.where((x) => x.open && showLost(x)).toList()
      ..sort((a, b) {
        if (a.isLost != b.isLost) return a.isLost ? -1 : 1;
        return b.when.compareTo(a.when);
      });
    return l.take(limit).toList();
  }

  int get unreadMessages => threads.where((t) => !isBlocked(t.peerName)).fold(0, (n, t) => n + t.unread);

  // ------------------------------------------------------------------ static content

  static List<String> get reportReasons =>
      ((AppContent.instance.raw['REPORT_WHY'] as List?) ?? const ['Looks like spam or a scam', 'Asking for money', 'Rude or harmful', 'Wrong or fake information', 'Something else']).cast<String>();

  // ------------------------------------------------------------------ lookups

  Room? room(String? id) => rooms.where((r) => r.id == id).firstOrNull;
  List<Post> roomPosts(String roomId) => posts.where((p) => p.roomId == roomId && showPost(p)).toList()..sort((a, b) => b.t.compareTo(a.t));
  List<Post> popular({int limit = 3}) {
    // The newest posts, ranked by likes and replies.
    final recent = (posts.where(showPost).toList()..sort((a, b) => b.t.compareTo(a.t))).take(6).toList()
      ..sort((a, b) => (b.likeCount + b.replies.length * 2).compareTo(a.likeCount + a.replies.length * 2));
    return recent.take(limit).toList();
  }

  /// Posts from the rooms the user joined, newest first (the Rooms tab feed).
  List<Post> feed({int limit = 4}) {
    final joined = {for (final r in rooms) if (r.joined) r.id};
    return (posts.where((p) => joined.contains(p.roomId) && showPost(p)).toList()..sort((a, b) => b.t.compareTo(a.t))).take(limit).toList();
  }

  Post? post(String id) => posts.where((p) => p.id == id).firstOrNull;
  LostPet? lostById(String? id) => lost.where((l) => l.id == id).firstOrNull;
  List<LostPet> openLost({String filter = 'all'}) {
    final l = lost.where((x) => x.open && (filter == 'all' || x.kind == filter) && showLost(x)).toList()
      ..sort((a, b) {
        if (a.isLost != b.isLost) return a.isLost ? -1 : 1;
        return a.distKm.compareTo(b.distKm);
      });
    return l;
  }

  AdoptListing? adoptById(String? id) => adopt.where((a) => a.id == id).firstOrNull;
  MsgThread? thread(String? id) => threads.where((t) => t.id == id).firstOrNull;
  List<MsgThread> get sortedThreads => threads.where((t) => !isBlocked(t.peerName)).toList()..sort((a, b) => b.lastAt.compareTo(a.lastAt));
  List<AdoptListing> get visibleAdopt => adopt.where((a) => !isBlocked(a.by) && !hidden.contains('adopt|${a.id}')).toList();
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

  /// The user opened a room: its "new" count is cleared.
  void markRoomSeen(String roomId) {
    final r = room(roomId);
    if (r == null || r.fresh == 0) return;
    r.fresh = 0;
    save();
  }

  Post addPost({required String roomId, required String text, required String by, required String petName, required AvatarSpec avatar, String? photo, String area = ''}) {
    final p = Post(id: newId('po'), roomId: roomId, by: by, petName: petName, avatar: avatar, text: text.trim(), t: DateTime.now(), mine: true, photo: photo, area: area.trim());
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
  LostPet reportLost({required String kind, required String name, required String species, required String area, required String desc, required String by, required String phone, AvatarSpec? avatar, String? petId, String looks = '', String? photo, String? avatarId, double? lat, double? lng, double distKm = 0}) {
    if (kind == 'lost' && petId != null) {
      final open = lostReportFor(petId);
      if (open != null) return open;
    }
    final l = LostPet(
      id: newUuid(),
      kind: kind,
      name: name,
      species: species,
      area: area,
      when: DateTime.now(),
      desc: desc,
      distKm: distKm,
      by: by,
      phone: phone,
      avatar: avatar,
      petId: petId,
      mine: true,
      looks: looks,
      photo: photo,
      avatarId: avatarId,
      lat: lat,
      lng: lng,
      synced: remote == null,
    );
    lost.insert(0, l);
    if (petId != null && kind == 'lost') tagFor(petId).lost = true;
    save();
    final rem = remote;
    if (rem != null) {
      unawaited(_send(l).then((ok) {
        if (ok) {
          l.synced = true;
          save();
        }
      }));
    }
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
    _push(l, {'area': l.area, 'description': l.desc});
  }

  void addSighting(String lostId, String text, String by) {
    final l = lostById(lostId);
    if (l == null) return;
    l.sightings.add(Reply(by: by, text: text.trim(), t: DateTime.now(), mine: true));
    save();
    unawaited(remote?.addLostSighting(l.id, by, text.trim()));
  }

  void markReunited(String lostId) {
    final l = lostById(lostId);
    if (l == null) return;
    l.status = 'reunited';
    if (l.petId != null) tags[l.petId!]?.lost = false;
    save();
    if (l.mine) _push(l, {'status': 'reunited'});
  }

  /// Sends a change to one of the user's own reports. A report not saved online yet is sent whole.
  void _push(LostPet l, Map<String, dynamic> change) {
    final rem = remote;
    if (rem == null) return;
    if (l.synced) {
      unawaited(rem.setLost(l.id, change));
    } else {
      unawaited(_send(l).then((ok) {
        if (ok) {
          l.synced = true;
          save();
        }
      }));
    }
  }

  void deleteLost(String lostId) {
    final l = lostById(lostId);
    if (l == null || !l.mine) return;
    if (l.petId != null) tags[l.petId!]?.lost = false;
    lost.remove(l);
    save();
    final rem = remote;
    if (l.synced && rem != null) {
      unawaited(rem.removeLost(l.id).then((ok) async {
        final key = l.photoKey;
        if (ok && key != null) await rem.removeLostPhoto(key); // its photo goes with it
      }));
    }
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

  /// Everyone else's listings (not blocked or hidden), newest first: to browse without a pet, and
  /// below a pet's matches.
  List<BreedListing> othersListings() => breeding.where((b) => !b.mine && !isBlocked(b.by) && !hidden.contains('breed|${b.id}')).toList();

  /// Possible partners for a pet: same species, opposite sex. Same breed first, then nearest.
  List<BreedListing> matchesFor({required String species, required String sex, required String breed, bool sameBreed = false}) {
    String norm(String s) => s.toLowerCase().trim();
    bool same(BreedListing b) => breed.isNotEmpty && norm(b.breed) == norm(breed);
    final l = breeding.where((b) => !b.mine && b.species == species && b.sex != sex && (!sameBreed || same(b)) && !isBlocked(b.by) && !hidden.contains('breed|${b.id}')).toList()
      ..sort((a, b) {
        if (same(a) != same(b)) return same(a) ? -1 : 1;
        return a.distKm.compareTo(b.distKm);
      });
    return l;
  }

  BreedListing listForBreeding({required String petId, required String name, required String species, required String breed, required String sex, double? ageYears, required String by, required AvatarSpec avatar, String? avatarId, String note = '', List<String> traits = const []}) {
    final existing = myBreedListing(petId);
    if (existing != null) return existing;
    final (lat, lng) = _roughSpot();
    final b = BreedListing(
        id: newUuid(), name: name, species: species, breed: breed, sex: sex, ageYears: ageYears, area: 'Near you', by: by, note: note.trim(), avatar: avatar, traits: traits, petId: petId, mine: true,
        userId: remote?.myId, avatarId: avatarId, lat: lat, lng: lng, synced: remote == null);
    breeding.insert(0, b);
    save();
    _sendBreeding(b);
    return b;
  }

  void updateBreeding(String id, {required String note, required List<String> traits}) {
    final b = breedById(id);
    if (b == null || !b.mine) return;
    b
      ..note = note.trim()
      ..traits = traits
      ..synced = remote == null;
    save();
    _sendBreeding(b);
  }

  /// Tries again to put the user's own listing online (after no internet).
  Future<void> resendBreeding(String id) async {
    final b = breedById(id);
    if (b == null || !b.mine) return;
    final rem = remote;
    if (rem == null || b.petId == null) return;
    if (await rem.putBreeding(_breedRow(b))) {
      b.synced = true;
      save();
    }
  }

  void removeBreeding(String id) {
    final b = breedById(id);
    if (b == null || !b.mine) return;
    breeding.remove(b);
    save();
    final pet = b.petId;
    if (pet != null) unawaited(remote?.removeBreeding(pet));
  }

  /// The map centre rounded to about 1 km (listings never show an exact home).
  (double?, double?) _roughSpot() {
    double? r(double? x) => x == null ? null : (x * 100).roundToDouble() / 100;
    return (r(mapLat), r(mapLng));
  }

  Map<String, dynamic> _breedRow(BreedListing b) => {
        if (RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$').hasMatch(b.id)) 'id': b.id,
        if (remote?.myId != null) 'user_id': remote!.myId,
        'pet_id': b.petId,
        'name': b.name.length > 60 ? b.name.substring(0, 60) : b.name,
        'species': b.species,
        'breed': b.breed,
        'sex': b.sex == 'f' ? 'f' : 'm',
        'age_years': b.ageYears,
        'note': b.note,
        'traits': b.traits.take(10).toList(),
        'avatar_id': b.avatarId,
        'poster_name': b.by.length > 60 ? b.by.substring(0, 60) : b.by,
        'lat': b.lat,
        'lng': b.lng,
      };

  void _sendBreeding(BreedListing b) {
    final rem = remote;
    if (rem == null || b.petId == null) return;
    unawaited(rem.putBreeding(_breedRow(b)).then((ok) {
      if (ok && !b.synced) {
        b.synced = true;
        save();
      }
    }));
  }

  BreedListing _breedFromRow(Map<String, dynamic> r, String? me) {
    final lat = (r['lat'] as num?)?.toDouble(), lng = (r['lng'] as num?)?.toDouble();
    final species = r['species'] as String? ?? 'dog';
    final near = lat != null && lng != null && mapLat != null && mapLng != null;
    return BreedListing(
      id: r['id'] as String,
      name: r['name'] as String? ?? '',
      species: species,
      breed: r['breed'] as String? ?? '',
      sex: r['sex'] as String? ?? 'm',
      ageYears: (r['age_years'] as num?)?.toDouble(),
      area: near ? 'Near you' : 'Petlee',
      distKm: near ? kmBetween(mapLat!, mapLng!, lat, lng) : 0,
      by: (r['poster_name'] as String?)?.trim().isNotEmpty == true ? r['poster_name'] as String : 'Petlee user',
      note: r['note'] as String? ?? '',
      traits: ((r['traits'] as List?) ?? const []).map((e) => '$e').toList(),
      petId: r['pet_id'] as String?,
      mine: me != null && r['user_id'] == me,
      userId: r['user_id'] as String?,
      avatarId: r['avatar_id'] as String?,
      lat: lat,
      lng: lng,
    );
  }

  bool _refreshingBreeding = false;

  /// Loads everyone's listings (and sends the user's own made offline).
  Future<void> refreshBreeding() async {
    final rem = remote;
    if (rem == null || rem.myId == null || _refreshingBreeding) return;
    _refreshingBreeding = true;
    try {
      for (final b in breeding.where((b) => b.mine && !b.synced).toList()) {
        if (await rem.putBreeding(_breedRow(b))) b.synced = true;
      }
      final me = rem.myId;
      final fresh = [for (final r in await rem.fetchBreeding()) _breedFromRow(r, me)];
      final online = {for (final b in fresh) if (b.mine) b.petId};
      final pending = breeding.where((b) => b.mine && !b.synced && !online.contains(b.petId));
      breeding
        ..clear()
        ..addAll([...pending, ...fresh]);
      save();
    } catch (e) {
      debugPrint('Breeding: could not refresh: $e');
    } finally {
      _refreshingBreeding = false;
    }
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
  void send(String threadId, String text, {String? photo}) {
    final t = thread(threadId);
    if (t == null || (text.trim().isEmpty && photo == null) || isBlocked(t.peerName)) return;
    t.msgs.add(Msg(from: 'me', text: text.trim(), t: DateTime.now(), photo: photo));
    save();
  }

  // ------------------------------------------------------------------ reports & tags

  /// Report something. It is hidden for the user straight away.
  void report({required String kind, required String ref, required String why, String note = ''}) {
    reports.insert(0, ContentReport(id: newId('rp'), kind: kind, ref: ref, why: why, note: note.trim(), t: DateTime.now()));
    if (kind != 'person' && kind != 'thread') hidden.add('$kind|$ref');
    save();
  }

  // ------------------------------------------------------------------ safety: block, hide, rules

  /// "Hira", "Hira (Biscuit)" and "hira" are the same person; "Ayesha R." keeps its initial.
  static String personKey(String name) => name.replaceAll(RegExp(r'\s*\(.*\)$'), '').trim().toLowerCase();

  bool isBlocked(String name) => name.isNotEmpty && blocked.containsKey(personKey(name));

  void block(String name) {
    final shown = name.replaceAll(RegExp(r'\s*\(.*\)$'), '').trim();
    if (shown.isEmpty) return;
    blocked[personKey(name)] = shown;
    save();
  }

  void unblock(String key) {
    if (blocked.remove(key) != null) save();
  }

  void hide(String what) {
    if (hidden.add(what)) save();
  }

  void acceptRules() {
    rulesOk = true;
    save();
  }

  bool showPost(Post p) => p.mine || (!isBlocked(p.by) && !hidden.contains('post|${p.id}'));
  bool showLost(LostPet l) => l.mine || (!isBlocked(l.by) && !hidden.contains('lost|${l.id}'));

  /// Replies the user should see (not from blocked people, not reported), with their index in the post.
  List<(int, Reply)> visibleReplies(Post p) => [
        for (final (i, r) in p.replies.indexed)
          if (r.mine || (!isBlocked(r.by) && !hidden.contains('reply|${p.id}|$i'))) (i, r),
      ];

  // ------------------------------------------------------------------ map

  /// A sensible map centre for each region when the phone's location isn't known yet.
  static const regionCentres = {
    'US': (lat: 40.7128, lng: -74.0060), 'UK': (lat: 51.5072, lng: -0.1276), 'CA': (lat: 43.6532, lng: -79.3832),
    'AU': (lat: -33.8688, lng: 151.2093), 'NZ': (lat: -36.8485, lng: 174.7633), 'IE': (lat: 53.3498, lng: -6.2603),
    'DE': (lat: 52.5200, lng: 13.4050), 'AE': (lat: 25.2048, lng: 55.2708), 'IN': (lat: 19.0760, lng: 72.8777), 'PK': (lat: 31.5204, lng: 74.3587),
  };

  void setMapCentre(double lat, double lng) {
    if (mapLat == lat && mapLng == lng) return;
    mapLat = lat;
    mapLng = lng;
    save();
  }

  /// Where a post sits on the map: its own pin, or (sample posts) its distance from [centre] in a fixed direction.
  static ({double lat, double lng}) spotOf(LostPet l, ({double lat, double lng}) centre) {
    if (l.lat != null && l.lng != null) return (lat: l.lat!, lng: l.lng!);
    final bearing = (l.id.codeUnits.fold<int>(7, (h, c) => (h * 31 + c) & 0xffff) % 360) * math.pi / 180;
    final km = l.distKm < .15 ? .15 : l.distKm;
    final dLat = km / 111.32 * math.cos(bearing);
    final dLng = km / (111.32 * math.cos(centre.lat * math.pi / 180)) * math.sin(bearing);
    return (lat: centre.lat + dLat, lng: centre.lng + dLng);
  }

  /// Straight-line distance in km.
  static double kmBetween(double lat1, double lng1, double lat2, double lng2) {
    const r = 6371.0;
    final dLat = (lat2 - lat1) * math.pi / 180, dLng = (lng2 - lng1) * math.pi / 180;
    final a = math.pow(math.sin(dLat / 2), 2) + math.cos(lat1 * math.pi / 180) * math.cos(lat2 * math.pi / 180) * math.pow(math.sin(dLng / 2), 2);
    return 2 * r * math.asin(math.sqrt(a));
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

  /// Turn one line of the tag on or off: 'name' | 'message' | 'allergies' | 'phone'.
  void setTagShows(String petId, String what, bool v) {
    final t = tagFor(petId);
    switch (what) {
      case 'name':
        t.showName = v;
      case 'message':
        t.showMessage = v;
      case 'allergies':
        t.showAllergies = v;
      case 'phone':
        t.showPhone = v;
    }
    save();
  }

  /// Save (or un-save) the meet-up planned in a chat.
  void toggleMeetUp(String threadId) {
    final m = thread(threadId)?.meet;
    if (m == null) return;
    m.added = !m.added;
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
    blocked.clear();
    hidden.clear();
    rulesOk = false;
    mapLat = mapLng = null;
  }

  @override
  Map<String, dynamic> toJson() => {
        'rooms': rooms.map((x) => x.toJson()).toList(),
        'posts': posts.map((x) => x.toJson()).toList(),
        // with the online Lost & found, others' reports are loaded from it, not kept in the user's data
        'lost': lost.where((x) => remote == null || x.mine).map((x) => x.toJson()).toList(),
        'adopt': adopt.map((x) => x.toJson()).toList(),
        'breeding': breeding.where((x) => remote == null || x.mine).map((x) => x.toJson()).toList(),
        'threads': threads.map((x) => x.toJson()).toList(),
        'reports': reports.map((x) => x.toJson()).toList(),
        'tags': tags.map((k, v) => MapEntry(k, v.toJson())),
        'blocked': blocked,
        'hidden': hidden.toList(),
        'rulesOk': rulesOk,
        if (mapLat != null) 'mapLat': mapLat,
        if (mapLng != null) 'mapLng': mapLng,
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
    ((j['blocked'] as Map?) ?? const {}).forEach((k, v) => blocked[k as String] = '$v');
    hidden.addAll(((j['hidden'] as List?) ?? const []).map((e) => '$e'));
    rulesOk = j['rulesOk'] ?? false;
    mapLat = (j['mapLat'] as num?)?.toDouble();
    mapLng = (j['mapLng'] as num?)?.toDouble();
  }

  /// Real accounts get the topic rooms and nothing made up. The demo account (tests) gets the
  /// sample neighbourhood.
  @override
  Future<void> attach(SharedPreferences prefs, String account) async {
    await super.attach(prefs, account);
    if (account != AppServices.demoEmail) {
      if (_dropSamples()) save();
      return;
    }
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
      b('br_max', 'Max', 'dog', 'Labrador Retriever', 'm', 3.2, 'Oak Park', 1.13, 'Ali', 'Friendly and gentle. Loves water and other dogs. Hips scored and clear.', const AvatarSpec(species: 'dog', fur: '#E8C27A', pattern: 'none', mood: 'happy', acc: 'collar', accColor: '#2F7A4F'), ['Vaccinated', 'Health checked', 'Calm']),
      b('br_bella', 'Bella', 'dog', 'Labrador mix', 'f', 3.1, 'Riverside', 2.9, 'Sana', 'Sweet and playful. First litter.', const AvatarSpec(species: 'dog', fur: '#3B2A22', pattern: 'none', mood: 'happy', acc: 'bow', accColor: '#E26D9A'), ['Vaccinated', 'Health checked', 'Pedigree papers']),
      b('br_rocky', 'Rocky', 'dog', 'German Shepherd', 'm', 4.0, 'Hill Road', 3.1, 'Usman', 'Calm, well trained and great with kids.', const AvatarSpec(species: 'dog', fur: '#8A5A2B', ears: 'pointy', pattern: 'patch', mood: 'calm', acc: 'none'), ['Vaccinated', 'Health checked', 'Pedigree papers']),
      b('br_luna', 'Luna', 'dog', 'German Shepherd', 'f', 2.9, 'Maple Street', 1.8, 'Ayesha', 'Smart and loyal. Lives with a cat.', const AvatarSpec(species: 'dog', fur: '#6B4430', ears: 'pointy', pattern: 'patch', mood: 'happy', acc: 'collar', accColor: '#FF8A3D'), ['Vaccinated', 'Good with other pets']),
      b('br_charlie', 'Charlie', 'dog', 'Golden Retriever', 'm', 3.5, 'Westside', 2.0, 'Bilal', 'Big soft boy. Very relaxed.', const AvatarSpec(species: 'dog', fur: '#D9A066', pattern: 'none', mood: 'happy', acc: 'bandana', accColor: '#2C6FBF'), ['Vaccinated', 'Calm', 'Good with other pets']),
      b('br_milo', 'Coco', 'dog', 'Beagle', 'f', 2.1, 'Oak Park', 0.9, 'Tom', 'Loves sniffing walks. Very social.', const AvatarSpec(species: 'dog', fur: '#A0612F', pattern: 'patch', mood: 'happy', acc: 'collar', accColor: '#2F7A4F'), ['Vaccinated', 'Good with other pets']),
      b('br_buddy', 'Buddy', 'dog', 'Beagle', 'm', 3.0, 'Riverside', 2.7, 'Zara', 'Classic beagle nose. Healthy and active.', const AvatarSpec(species: 'dog', fur: '#A0612F', pattern: 'blaze', mood: 'happy', acc: 'none'), ['Vaccinated', 'Health checked']),
      b('br_simba', 'Simba', 'cat', 'Persian', 'm', 2.8, 'Maple Street', 1.5, 'Fatima', 'Long white coat, very calm.', const AvatarSpec(species: 'cat', fur: '#F4F1EC', pattern: 'none', mood: 'calm', acc: 'collar', accColor: '#2C6FBF'), ['Vaccinated', 'Pedigree papers']),
      b('br_misty', 'Misty', 'cat', 'Persian', 'f', 2.2, 'Westside', 2.9, 'Noor', 'Gentle indoor cat.', const AvatarSpec(species: 'cat', fur: '#A9AFB5', pattern: 'none', mood: 'calm', acc: 'bow', accColor: '#E26D9A'), ['Vaccinated', 'Calm']),
      b('br_thumper', 'Thumper', 'rabbit', 'Holland Lop', 'm', 1.6, 'Oak Park', 1.1, 'Sara', 'Friendly lop, used to being handled.', const AvatarSpec(species: 'rabbit', fur: '#A0612F', ears: 'tall', pattern: 'none', mood: 'calm', acc: 'none'), ['Calm']),
    ]);
  }

  /// Topic rooms for real accounts (no made-up members or posts).
  static List<Room> _topicRooms() => [
        Room(id: 'beagle', name: 'Beagle owners', desc: 'Noses, walks and snack thieves.', members: 0, style: 0, pet: 'Biscuit'),
        Room(id: 'cats', name: 'Indoor cats', desc: 'Litter, scratching, play and purrs.', members: 0, style: 1, pet: 'Miso'),
        Room(id: 'puppy', name: 'First-year puppies', desc: 'Training, sleep and chewing.', members: 0, style: 3, pet: 'Coco'),
        Room(id: 'senior', name: 'Senior pets', desc: 'Comfort, joints and slower days.', members: 0, style: 1, pet: 'Bella'),
        Room(id: 'itchy', name: 'Itchy pets & allergies', desc: 'Skin, food allergies and what helped.', members: 0, style: 0, pet: 'Max'),
        Room(id: 'small', name: 'Rabbits & small pets', desc: 'Rabbits, guinea pigs and hamsters.', members: 0, style: 2, pet: 'Clover'),
      ];

  /// Removes the sample neighbourhood that accounts used to start with (made-up neighbours' posts,
  /// lost pets, rescues, breeding partners and chats). Keeps everything the user made. True if changed.
  bool _dropSamples() {
    final before = jsonEncode(toJson());
    final joined = {for (final r in rooms) if (r.joined) r.id};
    rooms
      ..clear()
      ..addAll(_topicRooms());
    for (final r in rooms) {
      r.joined = joined.contains(r.id);
    }
    posts.removeWhere((p) => !p.mine);
    lost.removeWhere((l) => !l.mine);
    adopt.clear();
    breeding.removeWhere((b) => !b.mine);
    threads.clear(); // every chat was with a made-up neighbour
    for (final t in tags.values) {
      t.scans.removeWhere((x) => x.text == 'Test scan');
    }
    return jsonEncode(toJson()) != before;
  }

  /// The neighbourhood (rooms, neighbours' posts, lost & found, rescues) for the demo account.
  void _seedWorld() {
    _seedBreeding();
    final now = DateTime.now();
    DateTime h(num hours) => now.subtract(Duration(minutes: (hours * 60).round()));

    rooms.addAll([
      Room(id: 'beagle', name: 'Beagle owners', desc: 'Noses, walks and snack thieves.', members: 2400, style: 0, pet: 'Biscuit', fresh: 12),
      Room(id: 'cats', name: 'Indoor cats', desc: 'Litter, scratching, play and purrs.', members: 5100, style: 1, pet: 'Miso', fresh: 3),
      Room(id: 'walkers', name: 'Oak Park walkers', desc: 'Morning walks and meet-ups in Oak Park.', members: 310, style: 2, pet: 'Bruno'),
      Room(id: 'puppy', name: 'First-year puppies', desc: 'Training, sleep and chewing.', members: 8100, style: 3, pet: 'Coco'),
      Room(id: 'senior', name: 'Senior pets', desc: 'Comfort, joints and slower days.', members: 3600, style: 1, pet: 'Bella'),
      Room(id: 'itchy', name: 'Itchy pets & allergies', desc: 'Skin, food allergies and what helped.', members: 1660, style: 0, pet: 'Max'),
      Room(id: 'small', name: 'Rabbits & small pets', desc: 'Rabbits, guinea pigs and hamsters.', members: 1190, style: 2, pet: 'Clover'),
    ]);

    const biscuit = AvatarSpec(species: 'dog', fur: '#A0612F', pattern: 'blaze', mood: 'happy', acc: 'collar', accColor: '#2F7A4F');
    const pixel = AvatarSpec(species: 'cat', fur: '#A9AFB5', pattern: 'none', mood: 'calm', acc: 'bow', accColor: '#E26D9A');
    const rolo = AvatarSpec(species: 'dog', fur: '#6B4430', ears: 'pointy', pattern: 'patch', mood: 'happy', acc: 'bandana', accColor: '#2C6FBF');
    const nala = AvatarSpec(species: 'dog', fur: '#EFD9B4', pattern: 'none', mood: 'sleepy', acc: 'none');
    const tofu = AvatarSpec(species: 'cat', fur: '#F4F1EC', pattern: 'spots', mood: 'happy', acc: 'collar', accColor: '#F5C04A');
    const pip = AvatarSpec(species: 'rabbit', fur: '#A0612F', ears: 'tall', pattern: 'blaze', mood: 'calm', acc: 'none');
    const bella = AvatarSpec(species: 'dog', fur: '#2A2522', pattern: 'none', mood: 'happy', acc: 'collar', accColor: '#FF8A3D');
    const ziggy = AvatarSpec(species: 'dog', fur: '#F4F1EC', ears: 'pointy', pattern: 'spots', mood: 'happy', acc: 'glasses', accColor: '#2C6FBF');

    Post p(String id, String room, String by, String pet, AvatarSpec av, String text, num hoursAgo, int likes, List<Reply> replies) =>
        Post(id: id, roomId: room, by: by, petName: pet, avatar: av, text: text, t: h(hoursAgo), likes: likes, replies: replies);
    Reply r(String by, String text, num hoursAgo) => Reply(by: by, text: text, t: h(hoursAgo));

    posts.addAll([
      p('po1', 'beagle', 'Hira', 'Biscuit', biscuit, 'Biscuit finally walks past squirrels without pulling. Ten minutes of treat training a day for two weeks did it.', 1, 48, [
        r('Tom', 'This gives me hope! Which treats did you use?', .8),
        r('Hira', 'Tiny bits of cheese. High value for squirrel moments only.', .6),
      ]),
      p('po_bella', 'beagle', 'Tom', 'Bella', bella, 'Anyone tried a lick mat for bath time? Bella hates the hose.', 3, 21, [
        r('Hira', 'Yes! Peanut butter on a lick mat stuck to the tiles works for Biscuit.', 2.8),
        r('Leah', 'Lukewarm water and a cup instead of the hose helped us.', 2.6),
        r('Omar', 'Freeze the lick mat first so it lasts the whole bath.', 2.4),
        r('Nina', 'We do baths outside on warm days. Less echo, less stress.', 2.2),
        r('Maya', 'Lots of treats and very short baths at first.', 2),
        r('Tom', 'Thanks all, trying the frozen mat tonight.', 1.8),
        r('Leo', 'Let us know how it goes!', 1.5),
      ]),
      p('po2', 'cats', 'Omar', 'Pixel', pixel, 'Which scratching post actually survived your cat? Pixel has destroyed two in a month.', 4, 21, [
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
      p('po8', 'beagle', 'Tom', 'Bella', bella, 'Our beagle ate a whole sandwich off the counter while I turned around. Any tips for counter surfing?', 30, 15, [
        r('Hira', 'Keep the counters empty for a few weeks and reward four paws on the floor.', 28),
      ]),
    ]);

    lost.addAll([
      LostPet(
        id: 'l_luna', kind: 'lost', name: 'Luna', looks: 'ginger cat', species: 'cat', area: 'Oak Street', when: h(2), distKm: 0.8, by: 'Ayesha R.', since: 2025, phone: '(555) 014-2290',
        desc: 'Ginger tabby, very shy. Blue collar with a bell. Indoor cat, so she may hide under cars or in gardens. Please don\'t chase her.',
        avatar: const AvatarSpec(species: 'cat', fur: '#E08A3C', pattern: 'spots', mood: 'calm', acc: 'collar', accColor: '#2C6FBF'),
        sightings: [
          Reply(by: 'Anonymous', text: 'Garden on Birch Lane', t: h(1 + 40 / 60)),
          Reply(by: 'Tom', text: 'Under a car near the bakery', t: h(1), km: 0.32),
        ],
      ),
      LostPet(
        id: 'l_coco', kind: 'lost', name: 'Coco', looks: 'brown dog', species: 'dog', area: 'Elm Road park', when: h(5), distKm: 1.1, by: 'Jenna M.', since: 2024, phone: '(555) 013-4471',
        desc: 'Small brown and white beagle with a red collar. Very friendly and microchipped. Comes to the sound of a squeaky toy.',
        avatar: const AvatarSpec(species: 'dog', fur: '#A0612F', ears: 'floppy', pattern: 'blaze', mood: 'happy', acc: 'collar', accColor: '#B42318'),
      ),
      LostPet(
        id: 'l_smokey', kind: 'found', name: 'Black cat, no collar', species: 'cat', area: 'Pine Avenue', when: h(8), distKm: 1.77, by: 'Daniel K.', since: 2025, phone: '(555) 019-3302',
        desc: 'Found by the bus stop on Pine Avenue. Friendly, no collar or tag. Safe indoors with me for now, and I\'ll ask an animal shelter to scan for a microchip.',
        avatar: const AvatarSpec(species: 'cat', fur: '#2A2522', pattern: 'none', mood: 'calm', acc: 'none'),
      ),
      LostPet(
        id: 'l_thumper', kind: 'lost', name: 'Thumper', looks: 'rabbit', species: 'rabbit', area: 'Riverside', when: h(26), distKm: 2.25, by: 'Leo W.', since: 2023, phone: '(555) 016-5512',
        desc: 'White rabbit with grey ears. Escaped from a garden hutch. Loves dandelions.',
        avatar: const AvatarSpec(species: 'rabbit', fur: '#F4F1EC', ears: 'tall', pattern: 'patch', mood: 'calm', acc: 'none'),
      ),
    ]);

    adopt.addAll([
      AdoptListing(id: 'ad_pumpkin', name: 'Pumpkin', species: 'dog', breed: 'Terrier mix', age: '1 yr', area: 'Oak Park', by: 'Shelter Home', traits: ['Good with kids', 'Vaccinated', 'Neutered'],
          size: 'Medium', sex: 'm', distKm: 0.97, replies: 'about a day',
          desc: 'Playful and loves people. Knows sit and paw. Would love a home with a garden and someone around most of the day.',
          avatar: const AvatarSpec(species: 'dog', fur: '#E08A3C', pattern: 'none', mood: 'happy', acc: 'collar', accColor: '#2C6FBF')),
      AdoptListing(id: 'ad_smokey', name: 'Smokey', species: 'cat', breed: 'Domestic shorthair', age: '4 yrs', area: 'Westside', by: 'Paws Rescue', traits: ['Calm', 'Indoor', 'Vaccinated'],
          size: 'Medium', sex: 'm', distKm: 2.4, replies: 'a few hours',
          desc: 'A gentle lap cat who likes quiet evenings. Best as the only pet. Litter trained.',
          avatar: const AvatarSpec(species: 'cat', fur: '#2A2522', pattern: 'none', mood: 'happy', acc: 'none')),
      AdoptListing(id: 'ad_clover', name: 'Clover', species: 'rabbit', breed: 'Mini lop', age: '8 mo', area: 'Birch Lane', by: 'Bunny Haven', traits: ['Litter trained', 'Curious'],
          size: 'Small', sex: 'f', distKm: 1.8, replies: 'about a day',
          desc: 'Curious and litter trained. Needs a home with lots of floor time and a friend to binky with.',
          avatar: const AvatarSpec(species: 'rabbit', fur: '#A0612F', ears: 'tall', pattern: 'none', mood: 'happy', acc: 'none')),
      AdoptListing(id: 'ad_bruno', name: 'Bruno', species: 'dog', breed: 'Labrador mix', age: '6 yrs', area: 'City centre', by: 'City Shelter', traits: ['Loves walks', 'Only dog'],
          size: 'Large', sex: 'm', distKm: 3.5, replies: 'two days',
          desc: 'A gentle giant who loves long walks and naps. House trained and calm indoors.',
          avatar: const AvatarSpec(species: 'dog', fur: '#4A2E22', pattern: 'none', mood: 'happy', acc: 'collar', accColor: '#F5C04A')),
      AdoptListing(id: 'ad_peanut', name: 'Peanut', species: 'hamster', breed: 'Syrian hamster', age: '5 mo', area: 'Westside', by: 'Small Paws', traits: ['Tame', 'Cage included'],
          size: 'Small', sex: 'm', distKm: 2.6, replies: 'about a day',
          desc: 'Tame and curious, happy to be held. Comes with his cage, wheel and hideout.',
          avatar: const AvatarSpec(species: 'rabbit', fur: '#E8A15C', ears: 'round', pattern: 'blaze', mood: 'calm', acc: 'none')),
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
      posts.add(Post(id: 'po_me', roomId: 'beagle', by: me, petName: dog.name, avatar: dog.avatar, text: '${dog.name} has a chicken allergy. What treats do your beagles love that are chicken-free?', t: h(28), likes: 19, mine: true, replies: [
        Reply(by: 'Hira', text: 'Dried sweet potato chews! Biscuit goes wild for them.', t: h(27.5)),
        Reply(by: 'Tom', text: 'Salmon training treats work well for us.', t: h(27)),
        Reply(by: 'Leah', text: 'Freeze-dried fish skins. Smelly but loved.', t: h(26.5)),
        Reply(by: 'Omar', text: 'Small cubes of apple, no seeds.', t: h(26)),
        Reply(by: 'Nina', text: 'Check the label for chicken fat too, it hides in a lot of treats.', t: h(25.5)),
        Reply(by: 'Maya', text: 'Lamb lung bites are single-ingredient.', t: h(25)),
        Reply(by: 'Leo', text: 'Carrot sticks. Cheap and crunchy.', t: h(24.5)),
        Reply(by: 'Priya', text: 'Our vet suggested a hypoallergenic kibble as training treats.', t: h(24)),
        Reply(by: 'Aisha', text: 'Beef liver, baked thin.', t: h(23)),
        Reply(by: 'Jenna', text: 'Plain cooked salmon pieces!', t: h(22)),
        Reply(by: 'Hira', text: 'Let me know what works, happy to swap ideas on a walk.', t: h(21)),
      ]));
      room('beagle')!.joined = true;
      tagFor(dog.id).scans.add(Reply(by: 'Near Maple Street park', text: 'Test scan', t: now.subtract(const Duration(days: 12))));
    }
    room('walkers')!.joined = true;
    room('cats')!.joined = true;
    posts.firstWhere((p) => p.id == 'po2').liked = true;

    final pet = dog?.name ?? 'we';
    var sat = DateTime(now.year, now.month, now.day, 10);
    sat = sat.add(Duration(days: (DateTime.saturday - sat.weekday + 7) % 7 == 0 ? 7 : (DateTime.saturday - sat.weekday + 7) % 7));
    threads.addAll([
      MsgThread(id: 'th_shelter', peerType: 'adopt', peerId: 'ad_pumpkin', peerName: 'Shelter Home', about: 'Pumpkin', replies: 1, unread: 1, msgs: [
        Msg(from: 'me', text: 'Hi, is Pumpkin still looking for a home?', t: h(26)),
        Msg(from: 'peer', text: 'Yes! Would you like to visit this weekend?', t: h(25)),
      ]),
      MsgThread(id: 'th_hira', peerType: 'neighbour', peerId: 'hira', peerName: 'Hira', peerPet: 'Biscuit', about: dog?.name ?? '', replies: 2, meet: MeetUp(t: sat, place: 'Oak Park, north gate'), msgs: [
        Msg(from: 'peer', text: 'Hi! Saw your post about chicken-free treats. Want to meet at Oak Park for a beagle walk on Saturday?', t: h(19.2)),
        Msg(from: 'me', text: 'Yes please, $pet\'d love that!', t: h(19)),
        Msg(from: 'peer', text: 'Great. 10 AM by the north gate? I\'ll bring the cheese bits.', t: h(18.9)),
      ]),
      MsgThread(id: 'th_ayesha', peerType: 'lost', peerId: 'l_luna', peerName: 'Ayesha R.', about: 'Luna', replies: 1, msgs: [
        Msg(from: 'me', text: 'I\'ll keep an eye out for Luna on our walks.', t: h(49)),
        Msg(from: 'peer', text: 'Thank you so much for looking out.', t: h(48)),
      ]),
    ]);

    save();
  }
}
