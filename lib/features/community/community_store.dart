import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/avatar/avatar_spec.dart';
import '../../core/format.dart';
import '../../data/app_services.dart';
import '../../data/content.dart';
import '../../data/pets_store.dart';
import '../../data/repo.dart';

// All community data is local demo data (no backend). Neighbours, rooms, sitters and rescues are seeded;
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
  final String area;
  final DateTime when;
  final String desc;
  final double distKm;
  final String by;
  final String phone;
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
  final String peerType; // 'sitter' | 'adopt' | 'lost' | 'neighbour'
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

class Review {
  Review({required this.by, required this.stars, required this.text, required this.t});
  final String by;
  final int stars;
  final String text;
  final DateTime t;
  Map<String, dynamic> toJson() => {'by': by, 'stars': stars, 'text': text, 't': t.toIso8601String()};
  factory Review.fromJson(Map<String, dynamic> j) => Review(by: j['by'] ?? '', stars: j['stars'] ?? 5, text: j['text'] ?? '', t: _d(j['t']));
}

class Sitter {
  Sitter({
    required this.id,
    required this.name,
    required this.rating,
    required this.jobs,
    required this.services,
    required this.priceUsd,
    required this.per,
    required this.area,
    required this.distKm,
    required this.species,
    required this.about,
    required this.color,
    this.years = 1,
    this.repliesIn = 'about an hour',
    List<Review>? reviews,
  }) : reviews = reviews ?? [];

  final String id, name;
  double rating;
  int jobs;
  final List<String> services; // from content.json SIT_SERV
  final double priceUsd; // base price in USD, localised with the region factor
  final String per; // 'walk' | 'visit' | 'day' | 'night'
  final String area;
  final double distKm;
  final List<String> species;
  final String about;
  final String color; // '#RRGGBB' for the initial avatar
  final int years;
  final String repliesIn;
  final List<Review> reviews;

  String get initials => name.split(' ').where((w) => w.isNotEmpty).map((w) => w[0]).take(2).join().toUpperCase();
  String get firstName => name.split(' ').first;

  Map<String, dynamic> toJson() => {
        'id': id, 'name': name, 'rating': rating, 'jobs': jobs, 'services': services, 'priceUsd': priceUsd, 'per': per, 'area': area, 'distKm': distKm,
        'species': species, 'about': about, 'color': color, 'years': years, 'repliesIn': repliesIn, 'reviews': reviews.map((r) => r.toJson()).toList(),
      };
  factory Sitter.fromJson(Map<String, dynamic> j) => Sitter(
        id: j['id'], name: j['name'] ?? '', rating: (j['rating'] as num?)?.toDouble() ?? 5, jobs: j['jobs'] ?? 0, services: ((j['services'] as List?) ?? const []).cast<String>(),
        priceUsd: (j['priceUsd'] as num?)?.toDouble() ?? 20, per: j['per'] ?? 'day', area: j['area'] ?? '', distKm: (j['distKm'] as num?)?.toDouble() ?? 1,
        species: ((j['species'] as List?) ?? const []).cast<String>(), about: j['about'] ?? '', color: j['color'] ?? '#2F7A4F', years: j['years'] ?? 1,
        repliesIn: j['repliesIn'] ?? 'about an hour', reviews: _maps(j['reviews']).map(Review.fromJson).toList(),
      );
}

/// One live update during a sitter job. [icon] is a key: 'food' | 'walk' | 'water' | 'play' | 'photo' | 'home' | 'check' | 'pin'.
class JobUpdate {
  JobUpdate({required this.t, required this.icon, required this.text, this.photo = false});
  final DateTime t;
  final String icon;
  final String text;
  final bool photo;
  Map<String, dynamic> toJson() => {'t': t.toIso8601String(), 'icon': icon, 'text': text, 'photo': photo};
  factory JobUpdate.fromJson(Map<String, dynamic> j) => JobUpdate(t: _d(j['t']), icon: j['icon'] ?? 'check', text: j['text'] ?? '', photo: j['photo'] ?? false);
}

class SitterJob {
  SitterJob({
    required this.id,
    required this.sitterId,
    required this.petIds,
    required this.petNames,
    required this.service,
    required this.from,
    required this.to,
    required this.price,
    required this.currency,
    this.status = 'requested',
    this.notes = '',
    this.card = 'Visa •••• 4242',
    DateTime? created,
    List<JobUpdate>? updates,
    this.walkStart,
    this.walkMins = 45,
    this.rated = 0,
    this.step = 0,
  })  : created = created ?? DateTime.now(),
        updates = updates ?? [];

  final String id, sitterId;
  final List<String> petIds;
  final String petNames;
  final String service;
  final DateTime from, to;
  final double price;
  final String currency;
  String status; // 'requested' | 'accepted' | 'active' | 'done' | 'cancelled'
  final String notes;
  final String card;
  final DateTime created;
  final List<JobUpdate> updates; // newest first
  DateTime? walkStart;
  int walkMins;
  int rated; // stars the user gave (0 = not yet)
  int step; // how many demo updates have played

  bool get isWalk => service == 'Dog walking';
  bool get upcoming => status == 'requested' || status == 'accepted' || status == 'active';

  /// 0..1 progress of a live walk.
  double get walkProgress => walkStart == null ? 0 : (DateTime.now().difference(walkStart!).inSeconds / (walkMins * 60)).clamp(0, 1).toDouble();

  Map<String, dynamic> toJson() => {
        'id': id, 'sitterId': sitterId, 'petIds': petIds, 'petNames': petNames, 'service': service, 'from': from.toIso8601String(), 'to': to.toIso8601String(),
        'price': price, 'currency': currency, 'status': status, 'notes': notes, 'card': card, 'created': created.toIso8601String(),
        'updates': updates.map((u) => u.toJson()).toList(), 'walkStart': walkStart?.toIso8601String(), 'walkMins': walkMins, 'rated': rated, 'step': step,
      };
  factory SitterJob.fromJson(Map<String, dynamic> j) => SitterJob(
        id: j['id'], sitterId: j['sitterId'] ?? '', petIds: ((j['petIds'] as List?) ?? const []).cast<String>(), petNames: j['petNames'] ?? '', service: j['service'] ?? '',
        from: _d(j['from']), to: _d(j['to']), price: (j['price'] as num?)?.toDouble() ?? 0, currency: j['currency'] ?? 'USD', status: j['status'] ?? 'requested',
        notes: j['notes'] ?? '', card: j['card'] ?? 'Visa •••• 4242', created: _d(j['created']), updates: _maps(j['updates']).map(JobUpdate.fromJson).toList(),
        walkStart: j['walkStart'] == null ? null : _d(j['walkStart']), walkMins: j['walkMins'] ?? 45, rated: j['rated'] ?? 0, step: j['step'] ?? 0,
      );
}

/// The user's own application to become a sitter.
class SitterApplication {
  SitterApplication({required this.services, required this.price, required this.per, required this.area, required this.about, required this.idDoc, required this.sent, this.status = 'pending'});
  final List<String> services;
  final double price; // in the user's currency
  final String per;
  final String area, about, idDoc;
  final DateTime sent;
  String status; // 'pending' | 'approved'
  Map<String, dynamic> toJson() => {'services': services, 'price': price, 'per': per, 'area': area, 'about': about, 'idDoc': idDoc, 'sent': sent.toIso8601String(), 'status': status};
  factory SitterApplication.fromJson(Map<String, dynamic> j) => SitterApplication(
        services: ((j['services'] as List?) ?? const []).cast<String>(), price: (j['price'] as num?)?.toDouble() ?? 0, per: j['per'] ?? 'walk', area: j['area'] ?? '',
        about: j['about'] ?? '', idDoc: j['idDoc'] ?? '', sent: _d(j['sent']), status: j['status'] ?? 'pending',
      );
}

class ContentReport {
  ContentReport({required this.id, required this.kind, required this.ref, required this.why, this.note = '', required this.t});
  final String id, kind, ref, why, note; // kind: 'post' | 'lost' | 'adopt' | 'sitter' | 'thread'
  final DateTime t;
  Map<String, dynamic> toJson() => {'id': id, 'kind': kind, 'ref': ref, 'why': why, 'note': note, 't': t.toIso8601String()};
  factory ContentReport.fromJson(Map<String, dynamic> j) => ContentReport(id: j['id'], kind: j['kind'] ?? '', ref: j['ref'] ?? '', why: j['why'] ?? '', note: j['note'] ?? '', t: _d(j['t']));
}

/// QR tag settings for one of the user's pets.
class PetTag {
  PetTag({required this.code, this.message = 'Friendly. Please call my family.', this.lost = false, List<Reply>? scans}) : scans = scans ?? [];
  final String code; // "PP-7K2F"
  String message;
  bool lost;
  final List<Reply> scans; // by = where, text = note
  Map<String, dynamic> toJson() => {'code': code, 'message': message, 'lost': lost, 'scans': scans.map((s) => s.toJson()).toList()};
  factory PetTag.fromJson(Map<String, dynamic> j) =>
      PetTag(code: j['code'] ?? 'PP-0000', message: j['message'] ?? '', lost: j['lost'] ?? false, scans: _maps(j['scans']).map(Reply.fromJson).toList());
}

/// Community data: rooms, posts, lost & found, adoption, messages, sitters, bookings, reports and pet tags.
class CommunityStore extends Repo {
  @override
  String get storeKey => 'community';

  final List<Room> rooms = [];
  final List<Post> posts = [];
  final List<LostPet> lost = [];
  final List<AdoptListing> adopt = [];
  final List<MsgThread> threads = [];
  final List<Sitter> sitters = [];
  final List<SitterJob> jobs = [];
  final List<ContentReport> reports = [];
  final Map<String, PetTag> tags = {};
  SitterApplication? application;

  /// Bumped on every clear (sign out / account switch) so pending demo timers don't write into the wrong account.
  int _gen = 0;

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

  static List<String> get services => ((AppContent.instance.raw['SIT_SERV'] as List?) ?? const ['Dog walking', 'Drop-in visits', 'Day sitting', 'Overnight sitting', 'Holiday care']).cast<String>();
  static List<String> get reportReasons =>
      ((AppContent.instance.raw['REPORT_WHY'] as List?) ?? const ['Looks like spam or a scam', 'Asking for money', 'Rude or harmful', 'Wrong or fake information', 'Something else']).cast<String>();

  /// A USD base price in the user's region (factor + rounding step from content.json REGIONS).
  static double localPrice(double usd, Region r) {
    final double step = r.step <= 0 ? 1 : r.step;
    return (usd * r.factor / step).round() * step;
  }

  /// Number of billable units (walks, visits, days or nights) for a booking.
  static int units(String service, DateTime from, DateTime to) {
    final days = DateTime(to.year, to.month, to.day).difference(DateTime(from.year, from.month, from.day)).inDays;
    if (service == 'Overnight sitting') return days < 1 ? 1 : days;
    return days + 1 < 1 ? 1 : days + 1;
  }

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
  Sitter? sitter(String? id) => sitters.where((s) => s.id == id).firstOrNull;
  List<Sitter> sittersFor({String service = 'all'}) => sitters.where((s) => service == 'all' || s.services.contains(service)).toList()..sort((a, b) => a.distKm.compareTo(b.distKm));
  SitterJob? job(String? id) => jobs.where((j) => j.id == id).firstOrNull;
  List<SitterJob> get activeJobs => jobs.where((j) => j.upcoming).toList()..sort((a, b) => a.from.compareTo(b.from));
  List<SitterJob> get pastJobs => jobs.where((j) => !j.upcoming).toList()..sort((a, b) => b.from.compareTo(a.from));

  /// The booking happening right now (for Home or the Community tab), if any.
  SitterJob? get liveJob => jobs.where((j) => j.status == 'active').firstOrNull;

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
    // A neighbour replies a little later so the room feels alive.
    final g = _gen;
    Timer(const Duration(seconds: 6), () {
      if (g != _gen || post(p.id) == null) return;
      const answers = [
        ('Hira', 'Great question! We had the same thing. Small steps and lots of treats worked for us.'),
        ('Omar', 'Following this. Would love to hear what others say.'),
        ('Leah', 'Same here last month. It got better after a week or two.'),
      ];
      final a = answers[posts.where((x) => x.mine).length % answers.length];
      p.replies.add(Reply(by: a.$1, text: a.$2, t: DateTime.now()));
      save();
    });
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

  LostPet reportLost({required String kind, required String name, required String species, required String area, required String desc, required String by, required String phone, AvatarSpec? avatar, String? petId}) {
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
    // Demo: a neighbour reports a sighting a little later.
    final g = _gen;
    Timer(const Duration(seconds: 8), () {
      final x = lostById(l.id);
      if (g != _gen || x == null || !x.open) return;
      x.sightings.add(Reply(
        by: 'Maria G.',
        text: kind == 'lost' ? 'I think I just saw ${petId == null ? 'this pet' : name} near ${area.isEmpty ? 'the park' : area}, about 10 minutes ago. Heading that way.' : 'I think this might be my neighbour\'s pet. I\'ll let them know.',
        t: DateTime.now(),
      ));
      save();
    });
    return l;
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

  // ------------------------------------------------------------------ adoption

  void toggleSaved(String adoptId) {
    final a = adoptById(adoptId);
    if (a == null) return;
    a.saved = !a.saved;
    save();
  }

  // ------------------------------------------------------------------ messages

  /// Find or start a chat with a sitter, rescue, lost-pet poster or neighbour.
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

  static const _canned = {
    'sitter': ['Thanks! I\'ll get back to you shortly.', 'Sounds good. I\'ll bring treats and send photos.', 'No problem at all, noted!'],
    'adopt': ['Thanks for your message! A volunteer will reply soon. Would a visit this weekend work?', 'Great! Saturday at 11 AM is free. Does that suit you?', 'Lovely. Bring any questions, we\'re happy to help.'],
    'lost': ['Thank you so much! Can you tell me exactly where and when?', 'That really helps. I\'m heading there now.', 'Thank you for keeping an eye out!'],
    'neighbour': ['Hi! Thanks for reaching out.', 'Ha, same here. Let\'s meet at the park sometime.', 'Sure thing!'],
  };

  /// Send a message. The other side sends a canned reply a few seconds later (demo).
  void send(String threadId, String text) {
    final t = thread(threadId);
    if (t == null || text.trim().isEmpty) return;
    t.msgs.add(Msg(from: 'me', text: text.trim(), t: DateTime.now()));
    save();
    final g = _gen;
    Timer(const Duration(milliseconds: 2600), () {
      final x = thread(threadId);
      if (g != _gen || x == null) return;
      final list = _canned[x.peerType] ?? _canned['neighbour']!;
      x.msgs.add(Msg(from: 'peer', text: list[x.replies % list.length], t: DateTime.now()));
      x.replies++;
      x.unread++;
      save();
    });
  }

  // ------------------------------------------------------------------ sitters

  /// Request a booking (demo payment: nothing is charged). The sitter accepts a few seconds later.
  SitterJob book({required String sitterId, required List<Pet> pets, required String service, required DateTime from, required DateTime to, required double price, required String currency, String notes = '', String card = 'Visa •••• 4242'}) {
    final j = SitterJob(
      id: newId('j'),
      sitterId: sitterId,
      petIds: pets.map((p) => p.id).toList(),
      petNames: pets.map((p) => p.name).join(' & '),
      service: service,
      from: from,
      to: to,
      price: price,
      currency: currency,
      notes: notes.trim(),
      card: card,
    );
    jobs.add(j);
    save();
    final g = _gen;
    Timer(const Duration(seconds: 4), () {
      final x = job(j.id);
      if (g != _gen || x == null || x.status != 'requested') return;
      x.status = 'accepted';
      x.updates.insert(0, JobUpdate(t: DateTime.now(), icon: 'check', text: '${sitter(sitterId)?.firstName ?? 'Your sitter'} accepted. See you ${Fmt.dayLabel(from).toLowerCase()}!'));
      save();
    });
    return j;
  }

  void cancelJob(String jobId) {
    final j = job(jobId);
    if (j == null) return;
    j.status = 'cancelled';
    save();
  }

  /// Demo: start the booking now (a walk starts the live map).
  void startJob(String jobId) {
    final j = job(jobId);
    if (j == null) return;
    j.status = 'active';
    j.step = 0;
    if (j.isWalk) j.walkStart = DateTime.now();
    j.updates.insert(0, JobUpdate(t: DateTime.now(), icon: j.isWalk ? 'walk' : 'home', text: j.isWalk ? 'Picked up ${j.petNames}. Walk started.' : 'Arrived. Hello ${j.petNames}!'));
    save();
  }

  static const _walkScript = [
    ('water', 'Water break in the park.', false),
    ('photo', 'Having the best time. Photo!', true),
    ('check', 'Poo picked up and binned.', false),
    ('play', 'Played fetch for 10 minutes.', false),
    ('pin', 'Heading home now.', false),
  ];
  static const _sitScript = [
    ('photo', 'Nap time in the sunny spot.', true),
    ('play', '15 minutes with the feather toy.', false),
    ('water', 'Fresh water and bowl washed.', false),
    ('photo', 'Says hi! All calm and happy.', true),
    ('food', 'Dinner done, ate everything.', false),
  ];

  /// Demo live timeline: adds the next scripted update for an active job. Returns false when the script is done.
  bool tickJob(String jobId) {
    final j = job(jobId);
    if (j == null || j.status != 'active') return false;
    final script = j.isWalk ? _walkScript : _sitScript;
    if (j.step >= script.length) return false;
    final s = script[j.step++];
    j.updates.insert(0, JobUpdate(t: DateTime.now(), icon: s.$1, text: s.$2, photo: s.$3));
    save();
    return true;
  }

  void finishJob(String jobId) {
    final j = job(jobId);
    if (j == null) return;
    j.status = 'done';
    j.updates.insert(0, JobUpdate(t: DateTime.now(), icon: 'home', text: 'All done. ${j.petNames} is home, happy and has fresh water.'));
    save();
  }

  void rateJob(String jobId, int stars, {String text = '', String by = 'You'}) {
    final j = job(jobId);
    final s = sitter(j?.sitterId);
    if (j == null || s == null) return;
    j.rated = stars;
    s.rating = ((s.rating * s.jobs + stars) / (s.jobs + 1) * 10).round() / 10;
    s.jobs++;
    s.reviews.insert(0, Review(by: by, stars: stars, text: text.isEmpty ? 'Great care for ${j.petNames}.' : text, t: DateTime.now()));
    save();
  }

  void applyAsSitter(SitterApplication a) {
    application = a;
    save();
    final g = _gen;
    Timer(const Duration(seconds: 10), () {
      if (g != _gen || application == null) return;
      application!.status = 'approved';
      save();
    });
  }

  void withdrawApplication() {
    application = null;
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
    _gen++;
    rooms.clear();
    posts.clear();
    lost.clear();
    adopt.clear();
    threads.clear();
    sitters.clear();
    jobs.clear();
    reports.clear();
    tags.clear();
    application = null;
  }

  @override
  Map<String, dynamic> toJson() => {
        'rooms': rooms.map((x) => x.toJson()).toList(),
        'posts': posts.map((x) => x.toJson()).toList(),
        'lost': lost.map((x) => x.toJson()).toList(),
        'adopt': adopt.map((x) => x.toJson()).toList(),
        'threads': threads.map((x) => x.toJson()).toList(),
        'sitters': sitters.map((x) => x.toJson()).toList(),
        'jobs': jobs.map((x) => x.toJson()).toList(),
        'reports': reports.map((x) => x.toJson()).toList(),
        'tags': tags.map((k, v) => MapEntry(k, v.toJson())),
        'application': application?.toJson(),
      };

  @override
  void fromJson(Map<String, dynamic> j) {
    rooms.addAll(_maps(j['rooms']).map(Room.fromJson));
    posts.addAll(_maps(j['posts']).map(Post.fromJson));
    lost.addAll(_maps(j['lost']).map(LostPet.fromJson));
    adopt.addAll(_maps(j['adopt']).map(AdoptListing.fromJson));
    threads.addAll(_maps(j['threads']).map(MsgThread.fromJson));
    sitters.addAll(_maps(j['sitters']).map(Sitter.fromJson));
    jobs.addAll(_maps(j['jobs']).map(SitterJob.fromJson));
    reports.addAll(_maps(j['reports']).map(ContentReport.fromJson));
    ((j['tags'] as Map?) ?? const {}).forEach((k, v) => tags[k as String] = PetTag.fromJson((v as Map).cast<String, dynamic>()));
    application = j['application'] == null ? null : SitterApplication.fromJson((j['application'] as Map).cast<String, dynamic>());
  }

  /// The shared neighbourhood is always there, even for brand-new accounts with nothing saved yet.
  @override
  Future<void> attach(SharedPreferences prefs, String account) async {
    await super.attach(prefs, account);
    if (rooms.isEmpty) {
      _seedWorld();
      notifyListeners();
    }
  }

  /// The neighbourhood (rooms, neighbours' posts, lost & found, rescues, sitters) for every account.
  void _seedWorld() {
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

    Review rv(String by, int s, String t, int daysAgo) => Review(by: by, stars: s, text: t, t: now.subtract(Duration(days: daysAgo)));
    sitters.addAll([
      Sitter(id: 's_priya', name: 'Priya Shah', rating: 5.0, jobs: 58, services: ['Day sitting', 'Drop-in visits'], priceUsd: 20, per: 'day', area: 'Oak Park', distKm: 0.7, species: ['cat', 'dog', 'rabbit'], color: '#2C6FBF', years: 3, repliesIn: 'under an hour',
          about: 'Animal care student. Calm with shy cats and older dogs. Photo update every 2 hours.', reviews: [rv('Omar B.', 5, 'Lovely photo updates and my cat was relaxed the whole time.', 15), rv('Leah T.', 5, 'Kind, on time and great notes.', 40)]),
      Sitter(id: 's_aisha', name: 'Aisha Khan', rating: 4.9, jobs: 212, services: ['Dog walking', 'Overnight sitting'], priceUsd: 45, per: 'night', area: 'Oak Park', distKm: 0.3, species: ['dog'], color: '#2F7A4F', years: 6, repliesIn: 'about an hour',
          about: 'Six years looking after Labradors and Retrievers. Lives 5 minutes from Maple Street. Big garden.', reviews: [rv('Tom H.', 5, 'Max adores her. Always on time.', 8)]),
      Sitter(id: 's_jack', name: 'Jack Miller', rating: 4.8, jobs: 34, services: ['Dog walking'], priceUsd: 18, per: 'walk', area: 'Elm Road', distKm: 1.2, species: ['dog'], color: '#A54B14', years: 2, repliesIn: 'a few hours',
          about: 'Runner and dog lover. Solo walks (no big groups) with a live walk map.', reviews: [rv('Leah T.', 5, 'The live walk map is brilliant.', 4)]),
      Sitter(id: 's_nina', name: 'Nina Svensson', rating: 4.7, jobs: 12, services: ['Holiday care', 'Drop-in visits'], priceUsd: 30, per: 'day', area: 'Birch Lane', distKm: 2.0, species: ['rabbit', 'guinea', 'hamster', 'cat'], color: '#7A4E00', years: 1, repliesIn: 'same day',
          about: 'Small pet specialist with an indoor rabbit room.'),
      Sitter(id: 's_marco', name: 'Marco Diaz', rating: 4.9, jobs: 87, services: ['Dog walking', 'Day sitting', 'Holiday care'], priceUsd: 16, per: 'walk', area: 'Lake Ave', distKm: 1.8, species: ['dog', 'cat'], color: '#1F3A2E', years: 4, repliesIn: 'about an hour',
          about: 'Retired teacher with a big garden and endless patience. Happy with puppies and nervous dogs.', reviews: [rv('Hira A.', 5, 'Biscuit comes home tired and happy.', 11)]),
    ]);
  }

  @override
  void seedDemo(Object services) {
    final s = services as AppServices;
    final now = DateTime.now();
    DateTime h(num hours) => now.subtract(Duration(minutes: (hours * 60).round()));
    final today = DateTime(now.year, now.month, now.day);
    clear();
    _seedWorld();
    final pets = s.pets.pets;
    final dog = pets.where((p) => p.species == 'dog').firstOrNull ?? pets.firstOrNull;
    final cat = pets.where((p) => p.species == 'cat').firstOrNull ?? pets.lastOrNull;
    final me = s.account.firstName;
    final cur = s.currency;
    final region = s.region;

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
      MsgThread(id: 'th_priya', peerType: 'sitter', peerId: 's_priya', peerName: 'Priya Shah', about: cat?.name ?? '', unread: 1, replies: 1, msgs: [
        Msg(from: 'me', text: 'Hi Priya, could you look after ${cat?.name ?? 'my cat'} for a couple of days?', t: h(31)),
        Msg(from: 'peer', text: 'Of course! I\'ll send a photo update every 2 hours.', t: h(30)),
        Msg(from: 'peer', text: '${cat?.name ?? 'She'} is curled up on the sofa. All good here!', t: h(.6)),
      ]),
      MsgThread(id: 'th_shelter', peerType: 'adopt', peerId: 'ad_pumpkin', peerName: 'Shelter Home', about: 'Pumpkin', replies: 1, msgs: [
        Msg(from: 'me', text: 'Hi, is Pumpkin still looking for a home?', t: h(26)),
        Msg(from: 'peer', text: 'Yes! Would you like to visit this weekend?', t: h(25)),
      ]),
      MsgThread(id: 'th_hira', peerType: 'neighbour', peerId: 'hira', peerName: 'Hira (Biscuit)', about: dog?.name ?? '', replies: 1, msgs: [
        Msg(from: 'peer', text: 'Hi! Saw your post. Want to meet at the park for a beagle walk on Saturday?', t: h(20)),
        Msg(from: 'me', text: 'Yes please, ${dog?.name ?? 'we'}\'d love that!', t: h(19)),
      ]),
    ]);

    double price(String id, int units) => CommunityStore.localPrice(sitter(id)!.priceUsd, region) * units;
    if (cat != null) {
      jobs.add(SitterJob(
        id: 'j_priya', sitterId: 's_priya', petIds: [cat.id], petNames: cat.name, service: 'Day sitting', from: today, to: today.add(const Duration(days: 1)),
        price: price('s_priya', 2), currency: cur, status: 'active', created: h(30), step: 0,
        notes: 'Feed ${cat.name} twice a day, fresh water, scoop the litter and play for 15 minutes.',
        updates: [
          JobUpdate(t: h(1.2), icon: 'photo', text: '${cat.name} found the sunny spot by the window.', photo: true),
          JobUpdate(t: h(3), icon: 'play', text: 'Litter scooped and fresh water. 15 minutes with the feather toy.'),
          JobUpdate(t: h(6), icon: 'food', text: 'Arrived. Breakfast done and ${cat.name} ate the whole pouch.'),
        ],
      ));
    }
    if (dog != null) {
      jobs.add(SitterJob(
        id: 'j_jack', sitterId: 's_jack', petIds: [dog.id], petNames: dog.name, service: 'Dog walking', from: today, to: today, price: price('s_jack', 1), currency: cur,
        status: 'accepted', created: h(20), notes: '45-minute walk. No chicken treats please (allergy). Wipe paws when back.',
        updates: [JobUpdate(t: h(19), icon: 'check', text: 'Jack accepted. See you today!')],
      ));
      jobs.add(SitterJob(
        id: 'j_aisha', sitterId: 's_aisha', petIds: [dog.id], petNames: dog.name, service: 'Overnight sitting', from: today.add(const Duration(days: 10)), to: today.add(const Duration(days: 13)),
        price: price('s_aisha', 3), currency: cur, status: 'requested', created: h(5), notes: 'Two walks a day. Chicken-free food only.',
      ));
      jobs.add(SitterJob(
        id: 'j_old', sitterId: 's_marco', petIds: [dog.id], petNames: dog.name, service: 'Dog walking', from: today.subtract(const Duration(days: 9)), to: today.subtract(const Duration(days: 9)),
        price: price('s_marco', 1), currency: cur, status: 'done', rated: 5, created: now.subtract(const Duration(days: 10)), step: 5,
        updates: [JobUpdate(t: now.subtract(const Duration(days: 9)), icon: 'home', text: 'All done. ${dog.name} is home, happy and has fresh water.')],
      ));
    }
    save();
  }
}
