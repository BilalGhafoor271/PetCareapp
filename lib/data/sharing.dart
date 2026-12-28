import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show FileImage;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/avatar/avatar_catalog.dart';
import '../features/health/health_store.dart';
import 'api_client.dart';
import 'pets_store.dart';

/// One person helping with someone's pets (Family and carers): an invite by email, accepted or not.
class Share {
  Share({
    required this.id,
    required this.ownerId,
    required this.ownerName,
    required this.email,
    this.carerId,
    this.carerName,
    this.petIds,
    this.status = 'pending',
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  final String id, ownerId, ownerName, email;
  final String? carerId, carerName;

  /// The pets shared (null = all of the owner's pets, also ones added later).
  final List<String>? petIds;

  /// pending | accepted
  final String status;
  final DateTime createdAt;

  bool get accepted => status == 'accepted';
  bool get allPets => petIds == null;
  bool covers(String petId) => petIds == null || petIds!.contains(petId);

  factory Share.fromJson(Map<String, dynamic> j) => Share(
    id: '${j['id']}',
    ownerId: '${j['owner_id']}',
    ownerName: (j['owner_name'] as String?)?.trim().isNotEmpty == true ? j['owner_name'] : 'Someone',
    email: j['email'] ?? '',
    carerId: j['carer_id'] as String?,
    carerName: j['carer_name'] as String?,
    petIds: (j['pet_ids'] as List?)?.map((e) => '$e').toList(),
    status: j['status'] ?? 'pending',
    createdAt: DateTime.tryParse('${j['created_at']}'),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'owner_id': ownerId,
    'owner_name': ownerName,
    'email': email,
    'carer_id': carerId,
    'carer_name': carerName,
    'pet_ids': petIds,
    'status': status,
    'created_at': createdAt.toIso8601String(),
  };
}

/// The online side of sharing (our server in the app, a fake in tests).
abstract class SharingApi {
  String? get myId;
  Future<Map<String, dynamic>> myShares();
  Future<Share> invite(String email, List<String>? petIds);
  Future<void> answer(String id, bool accept);
  Future<void> remove(String id);
  Future<Share> changePets(String id, List<String>? petIds);

  /// Rows of `shared_pets` this account can read: (owner_id, pet_id, data, updated_at).
  Future<List<Map<String, dynamic>>> sharedPets();
  Future<void> publish(List<Map<String, dynamic>> rows);
  Future<void> unpublish(List<String> petIds);

  /// Care actions not taken in by the owner yet ([owner] = actions on this account's own pets).
  Future<List<Map<String, dynamic>>> openActions({required bool owner});
  Future<void> addActions(List<Map<String, dynamic>> rows);
  Future<void> markApplied(List<String> ids);
  Future<void> uploadPhoto(String petId, Uint8List bytes);
  Future<Uint8List> downloadPhoto(String ownerId, String petId);
}

/// Sharing through our server (pet_invites, shared_pets and pet_actions, guarded by its security rules).
class ApiSharing implements SharingApi {
  ApiSharing(this.db);
  final PetleeApi db;
  static const _t = Duration(seconds: 20);

  @override
  String? get myId => db.currentUser?.id;

  /// The database's own message ("That's your own email") instead of a code.
  static Never _fail(Object e) => throw SharingError(e is DbException ? e.message : 'No connection. Try again.');

  Future<T> _run<T>(Future<T> Function() f) async {
    try {
      return await f().timeout(_t);
    } catch (e) {
      _fail(e);
    }
  }

  Map<String, dynamic> _map(Object? v) => (v as Map).cast<String, dynamic>();

  @override
  Future<Map<String, dynamic>> myShares() => _run(() async => _map(await db.rpc('my_shares')));

  @override
  Future<Share> invite(String email, List<String>? petIds) =>
      _run(() async => Share.fromJson(_map(await db.rpc('invite_carer', params: {'p_email': email, 'p_pet_ids': petIds}))));

  @override
  Future<void> answer(String id, bool accept) => _run(() => db.rpc('answer_invite', params: {'p_id': id, 'p_accept': accept}));

  @override
  Future<void> remove(String id) => _run(() => db.rpc('remove_share', params: {'p_id': id}));

  @override
  Future<Share> changePets(String id, List<String>? petIds) =>
      _run(() async => Share.fromJson(_map(await db.rpc('change_share_pets', params: {'p_id': id, 'p_pet_ids': petIds}))));

  @override
  Future<List<Map<String, dynamic>>> sharedPets() async {
    final me = myId;
    if (me == null) return const [];
    final rows = await _run(() => db.from('shared_pets').select('owner_id, pet_id, data, updated_at').neq('owner_id', me).limit(200));
    return [for (final r in rows) r.cast<String, dynamic>()];
  }

  @override
  Future<void> publish(List<Map<String, dynamic>> rows) => _run(() => db.from('shared_pets').upsert(rows, onConflict: 'owner_id,pet_id'));

  @override
  Future<void> unpublish(List<String> keep) async {
    final me = myId;
    if (me == null) return;
    var q = db.from('shared_pets').delete().eq('owner_id', me);
    if (keep.isNotEmpty) q = q.notIn('pet_id', keep);
    await _run(() => q);
  }

  @override
  Future<List<Map<String, dynamic>>> openActions({required bool owner}) async {
    final me = myId;
    if (me == null) return const [];
    var q = db.from('pet_actions').select('id, owner_id, pet_id, by_user, by_name, kind, data, at').eq('applied', false);
    q = owner ? q.eq('owner_id', me) : q.neq('owner_id', me);
    final rows = await _run(() => q.order('at').limit(500));
    return [for (final r in rows) r.cast<String, dynamic>()];
  }

  @override
  Future<void> addActions(List<Map<String, dynamic>> rows) => _run(() => db.from('pet_actions').insert(rows));

  @override
  Future<void> markApplied(List<String> ids) => _run(() => db.rpc('mark_actions_applied', params: {'p_ids': ids}));

  @override
  Future<void> uploadPhoto(String petId, Uint8List bytes) {
    final png = bytes.length > 8 && bytes[0] == 0x89 && bytes[1] == 0x50;
    return _run(
      () => db.storage
          .from('pet-photos')
          .uploadBinary('$myId/$petId.jpg', bytes, fileOptions: FileOptions(contentType: png ? 'image/png' : 'image/jpeg', upsert: true)),
    );
  }

  @override
  Future<Uint8List> downloadPhoto(String ownerId, String petId) => _run(() => db.storage.from('pet-photos').download('$ownerId/$petId.jpg'));
}

class SharingError implements Exception {
  SharingError(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Family and carers: people this account invited to help with its pets, invites it got, and the
/// pets others share with it.
///
/// Each owner's phone stays the source of truth: it publishes a copy of each shared pet (profile and
/// records) that only that pet's carers can read. Carers never change the owner's data; the care they
/// do (a meal ticked, a dose given…) goes as a small action, which the owner's phone takes in and
/// publishes again. Until then everyone sees the action already.
class SharingStore extends ChangeNotifier {
  SharingApi? _api;
  SharedPreferences? _prefs;
  String _account = 'guest';
  PetsStore? _pets;
  HealthStore? _health;

  /// People this account invited (pending or caring).
  final List<Share> given = [];

  /// Invites this account got and hasn't answered.
  final List<Share> invites = [];

  /// Shares this account accepted (it helps with these owners' pets).
  final List<Share> caring = [];

  /// Shared pets whose reminders are turned off on this phone.
  final Set<String> muted = {};

  bool get online => _api != null;
  bool loading = false;
  String? error;

  // owner side: what was published last (pet id -> json), so only changes are sent
  final Map<String, String> _published = {};
  final Set<String> _photoSent = {};
  // carer side: the shared copies (owner/pet -> row) and care not sent yet
  final Map<String, Map<String, dynamic>> _rows = {};
  final List<Map<String, dynamic>> _outbox = [];
  List<Map<String, dynamic>> _open = [];

  Timer? _tick, _publishSoon, _sendSoon;
  bool _refreshing = false;

  String get _key => 'pp:$_account:sharing';

  /// Connects to [account]'s sharing ([api] null = phone only: no sharing). Shows the shared pets
  /// saved on this phone at once, then refreshes.
  Future<void> attach(SharedPreferences prefs, String account, SharingApi? api, PetsStore pets, HealthStore health) async {
    _pets?.removeListener(_ownChanged);
    _health?.removeListener(_ownChanged);
    _tick?.cancel();
    _publishSoon?.cancel();
    _sendSoon?.cancel();
    _prefs = prefs;
    _account = account;
    _api = api;
    _pets = pets;
    _health = health;
    given.clear();
    invites.clear();
    caring.clear();
    muted.clear();
    _published.clear();
    _photoSent.clear();
    _cleaned = false;
    _showOwner = null;
    _rows.clear();
    _outbox.clear();
    _open = [];
    error = null;
    health.dropShared();
    pets.setShared(const []);
    health.onSharedCare = _queue;
    _loadCache();
    _show();
    pets.addListener(_ownChanged);
    health.addListener(_ownChanged);
    notifyListeners();
    if (api != null) {
      _tick = Timer.periodic(const Duration(seconds: 60), (_) => refresh());
      unawaited(refresh());
    }
  }

  // ---------------------------------------------------------------- actions for the screens

  /// Invites [email] to help with [petIds] (null = all pets). Petlee sends no email: the owner
  /// sends the invite from their phone (WhatsApp, Messages…, see [inviteText]); the invite waits in
  /// the app for whoever signs in with that email.
  Future<Share> invite(String email, List<String>? petIds) async {
    final s = await _need().invite(email.trim(), petIds);
    await refresh();
    return s;
  }

  /// Accepts or declines an invite. On accept, the first of the owner's pets becomes the one shown
  /// (so it's right there on Home); returns the names of the pets now shared with this account.
  Future<List<String>> answer(Share s, bool accept) async {
    await _need().answer(s.id, accept);
    invites.removeWhere((x) => x.id == s.id);
    notifyListeners();
    await refresh();
    if (!accept) return const [];
    final theirs = _pets?.pets.where((p) => p.ownerId == s.ownerId).toList() ?? const [];
    if (theirs.isNotEmpty) {
      _pets!.select(theirs.first.id);
    } else {
      _showOwner = s.ownerId; // not here yet: show the first one when it arrives
    }
    return [for (final p in theirs) p.name];
  }

  String? _showOwner;

  /// Stops a share: the owner removes a carer or cancels an invite, or a carer stops helping.
  Future<void> remove(Share s) async {
    await _need().remove(s.id);
    given.removeWhere((x) => x.id == s.id);
    caring.removeWhere((x) => x.id == s.id);
    notifyListeners();
    await refresh();
  }

  Future<void> changePets(Share s, List<String>? petIds) async {
    await _need().changePets(s.id, petIds);
    await refresh();
  }

  /// The invite the owner sends from their phone (WhatsApp, Messages, Mail…).
  String inviteText(String from, String email, List<String> petNames) {
    final pets = petNames.isEmpty
        ? 'my pets'
        : petNames.length == 1
        ? petNames.first
        : '${petNames.sublist(0, petNames.length - 1).join(', ')} and ${petNames.last}';
    return '$from asked you to help care for $pets on Petlee. Install Petlee, sign up or log in with $email, '
        'and accept the invite on the Family and carers page.';
  }

  bool isMuted(String petId) => muted.contains(petId);

  void setMuted(String petId, bool off) {
    off ? muted.add(petId) : muted.remove(petId);
    _saveCache();
    notifyListeners();
  }

  /// Whether this phone should give reminders for [petId] (own pets always; shared ones unless turned off).
  bool alerts(String petId) => !muted.contains(petId);

  SharingApi _need() {
    final api = _api;
    if (api == null) throw SharingError('Sharing needs an online account.');
    return api;
  }

  // ---------------------------------------------------------------- refresh

  /// Gets the shares, the shared pets and care done by others; publishes this account's shared pets.
  Future<void> refresh() async {
    final api = _api;
    if (api == null || _refreshing) return;
    _refreshing = true;
    loading = true;
    try {
      final r = await api.myShares();
      List<Share> list(String k) => [for (final e in (r[k] as List? ?? const [])) Share.fromJson((e as Map).cast<String, dynamic>())];
      final got = list('received');
      given
        ..clear()
        ..addAll(list('given'));
      invites
        ..clear()
        ..addAll(got.where((s) => !s.accepted));
      caring
        ..clear()
        ..addAll(got.where((s) => s.accepted));

      // owner: take in care done by carers, then publish
      if (given.any((s) => s.accepted)) await _takeIn(api);
      await _publish(api);

      // carer: the shared pets and care not taken in yet
      await _send(api);
      if (caring.isEmpty) {
        _rows.clear();
        _open = [];
      } else {
        final rows = await api.sharedPets();
        _rows
          ..clear()
          ..addEntries(rows.map((r) => MapEntry('${r['owner_id']}/${r['pet_id']}', r)));
        _open = await api.openActions(owner: false);
        await _photos(api);
      }
      _show();
      error = null;
      _saveCache();
    } catch (e) {
      error = e is SharingError ? e.message : 'Could not refresh sharing.';
      debugPrint('Sharing: $e');
    } finally {
      _refreshing = false;
      loading = false;
      notifyListeners();
    }
  }

  /// Puts the shared pets on screen: the owner's copy, plus care done since (by anyone).
  void _show() {
    final pets = _pets, health = _health;
    if (pets == null || health == null) return;
    final ownIds = pets.own.map((p) => p.id).toSet();
    final names = {for (final s in caring) s.ownerId: s.ownerName};
    final shown = <Pet>[];
    for (final row in _rows.values) {
      final owner = '${row['owner_id']}';
      if (!names.containsKey(owner)) continue; // no longer shared
      final data = (row['data'] as Map?)?.cast<String, dynamic>();
      final pj = (data?['pet'] as Map?)?.cast<String, dynamic>();
      if (pj == null || pj['id'] == null || ownIds.contains(pj['id']) || shown.any((p) => p.id == pj['id'])) continue;
      final pet = Pet.fromJson(pj)
        ..ownerId = owner
        ..sharedBy = names[owner];
      final photo = _photoFile(owner, pet.id);
      if (data?['photo'] == true && photo != null && File(photo).existsSync()) {
        pet.photoPath = photo;
      } else if (!isSticker(pet.photoPath) && !(pet.photoPath ?? '').startsWith('asset:')) {
        pet.photoPath = defaultSticker(pet.species, pet.breed)?.path;
      }
      shown.add(pet);
      health.putShared(pet.id, (data?['health'] as Map?)?.cast<String, dynamic>() ?? const {});
    }
    final ids = shown.map((p) => p.id).toSet();
    health.dropShared(health.sharedIds.where((id) => !ids.contains(id)).toList());
    pets.setShared(shown);
    final first = shown.where((p) => p.ownerId == _showOwner).firstOrNull;
    if (first != null) {
      _showOwner = null;
      pets.select(first.id);
    }
    // care done but not taken in by the owner yet: by anyone (online) and by this phone (not sent yet)
    for (final a in [..._open, ..._outbox]) {
      final pet = '${a['pet_id']}';
      if (!ids.contains(pet)) continue;
      health.applyAction(pet, '${a['kind']}', (a['data'] as Map?)?.cast<String, dynamic>() ?? const {}, by: a['by_name'] as String?);
    }
  }

  // ---------------------------------------------------------------- carer: care for a shared pet

  void _queue(String petId, String kind, Map<String, dynamic> data) {
    final owner = _pets?.byId(petId)?.ownerId;
    if (owner == null) return;
    _outbox.add({'owner_id': owner, 'pet_id': petId, 'kind': kind, 'data': data, 'at': DateTime.now().toUtc().toIso8601String()});
    _saveCache();
    _sendSoon?.cancel();
    _sendSoon = Timer(const Duration(seconds: 1), () async {
      final api = _api;
      if (api == null) return;
      try {
        await _send(api);
        _saveCache();
      } catch (e) {
        debugPrint('Sharing: could not send care: $e'); // kept, sent on the next refresh
      }
    });
  }

  Future<void> _send(SharingApi api) async {
    if (_outbox.isEmpty) return;
    final rows = List<Map<String, dynamic>>.of(_outbox);
    await api.addActions(rows);
    _outbox.removeWhere(rows.contains);
    _open.addAll(rows); // shown until the owner's copy has them
  }

  // ---------------------------------------------------------------- owner: take in care and publish

  Future<void> _takeIn(SharingApi api) async {
    final health = _health!, pets = _pets!;
    final rows = await api.openActions(owner: true);
    if (rows.isEmpty) return;
    final done = <String>[];
    for (final a in rows) {
      final pet = '${a['pet_id']}';
      if (pets.byId(pet) != null && !pets.byId(pet)!.isShared) {
        try {
          health.applyAction(pet, '${a['kind']}', (a['data'] as Map?)?.cast<String, dynamic>() ?? const {}, by: a['by_name'] as String?, pets: pets);
        } catch (e) {
          debugPrint('Sharing: could not take in ${a['kind']}: $e');
        }
      }
      done.add('${a['id']}'); // also for removed pets: nothing to take in
    }
    await api.markApplied(done);
  }

  /// Which of this account's pets are shared (invited or accepted). They are published as soon as
  /// someone is invited, so they are there the moment the invite is accepted; the database lets
  /// only a carer who accepted read them.
  Set<String> get sharedOut {
    final mine = _pets?.own.map((p) => p.id).toList() ?? const [];
    final out = <String>{};
    for (final s in given) {
      out.addAll(mine.where(s.covers));
    }
    return out;
  }

  Map<String, dynamic> _slice(Pet p) => {
    'pet': p.toJson(),
    'health': _health!.petSlice(p.id),
    'photo': _ownPhoto(p) != null,
  };

  String? _ownPhoto(Pet p) {
    final path = p.photoPath;
    if (path == null || isSticker(path) || path.startsWith('asset:') || isAppPicture(path)) return null;
    return File(path).existsSync() ? path : null;
  }

  Future<void> _publish(SharingApi api) async {
    final pets = _pets;
    if (pets == null) return;
    final out = sharedOut;
    final rows = <Map<String, dynamic>>[];
    final sent = <String, String>{};
    for (final p in pets.own.where((p) => out.contains(p.id))) {
      final data = _slice(p);
      final text = jsonEncode(data);
      if (_published[p.id] == text) continue;
      rows.add({'owner_id': api.myId, 'pet_id': p.id, 'data': data, 'updated_at': DateTime.now().toUtc().toIso8601String()});
      sent[p.id] = text;
      final photo = _ownPhoto(p);
      if (photo != null && !_photoSent.contains(photo)) {
        try {
          await api.uploadPhoto(p.id, await File(photo).readAsBytes());
          _photoSent.add(photo);
        } catch (e) {
          debugPrint('Sharing: photo of ${p.name}: $e');
        }
      }
    }
    if (rows.isNotEmpty) await api.publish(rows);
    _published.addAll(sent);
    // pets no longer shared (or removed): take their copies down (and once per start, in case
    // something was left online by an earlier run)
    final gone = _published.keys.where((id) => !out.contains(id)).toList();
    if (gone.isNotEmpty || !_cleaned) {
      await api.unpublish(out.toList());
      _cleaned = true;
      for (final id in gone) {
        _published.remove(id);
      }
    }
  }

  bool _cleaned = false;

  /// The owner changed something: publish soon (only the pets someone cares for, only if changed).
  void _ownChanged() {
    final api = _api;
    if (api == null || sharedOut.isEmpty) return;
    _publishSoon?.cancel();
    _publishSoon = Timer(const Duration(seconds: 3), () async {
      try {
        await _publish(api);
      } catch (e) {
        debugPrint('Sharing: publish: $e');
      }
    });
  }

  // ---------------------------------------------------------------- shared pets' photos

  String? _dir;
  String? _photoFile(String owner, String pet) => _dir == null ? null : '$_dir/${owner}_$pet.jpg';

  Future<void> _photos(SharingApi api) async {
    try {
      _dir ??= '${(await getApplicationDocumentsDirectory()).path}/shared_photos';
    } catch (_) {
      return; // no documents folder (tests)
    }
    for (final row in _rows.values) {
      final data = row['data'];
      if (data is! Map || data['photo'] != true) continue;
      final pet = (data['pet'] as Map?)?['id'];
      final file = File(_photoFile('${row['owner_id']}', '$pet')!);
      final stamp = '${row['updated_at']}';
      if (file.existsSync() && _prefs?.getString('${file.path}:t') == stamp) continue;
      try {
        final bytes = await api.downloadPhoto('${row['owner_id']}', '$pet');
        await file.parent.create(recursive: true);
        await file.writeAsBytes(bytes);
        await _prefs?.setString('${file.path}:t', stamp);
        unawaited(FileImage(file).evict());
      } catch (e) {
        debugPrint('Sharing: photo: $e');
      }
    }
  }

  // ---------------------------------------------------------------- saved on this phone

  void _loadCache() {
    final raw = _prefs?.getString(_key);
    if (raw == null) return;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      List<Share> list(String k) => [for (final e in (j[k] as List? ?? const [])) Share.fromJson((e as Map).cast<String, dynamic>())];
      given.addAll(list('given'));
      invites.addAll(list('invites'));
      caring.addAll(list('caring'));
      muted.addAll([for (final e in (j['muted'] as List? ?? const [])) '$e']);
      for (final r in (j['rows'] as List? ?? const [])) {
        final m = (r as Map).cast<String, dynamic>();
        _rows['${m['owner_id']}/${m['pet_id']}'] = m;
      }
      _outbox.addAll([for (final e in (j['outbox'] as List? ?? const [])) (e as Map).cast<String, dynamic>()]);
      _open = [for (final e in (j['open'] as List? ?? const [])) (e as Map).cast<String, dynamic>()];
      _dir = j['dir'] as String?;
    } catch (e) {
      debugPrint('Sharing: could not read the saved copy: $e');
    }
  }

  void _saveCache() {
    _prefs?.setString(
      _key,
      jsonEncode({
        'given': given.map((s) => s.toJson()).toList(),
        'invites': invites.map((s) => s.toJson()).toList(),
        'caring': caring.map((s) => s.toJson()).toList(),
        'muted': muted.toList(),
        'rows': _rows.values.toList(),
        'outbox': _outbox,
        'open': _open,
        'dir': _dir,
      }),
    );
  }

  bool _disposed = false;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _api = null;
    _tick?.cancel();
    _publishSoon?.cancel();
    _sendSoon?.cancel();
    super.dispose();
  }
}
