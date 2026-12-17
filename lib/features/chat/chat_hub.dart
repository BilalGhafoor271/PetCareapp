import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/backend_config.dart';
import '../../data/photo_cache.dart';
import '../community/community_store.dart' show newUuid;

// Communities, groups and direct messages, shared through Supabase (see the migration
// 20261216120000_communities.sql: every rule is checked there, the app only asks).

DateTime _t(dynamic v) => v is String ? (DateTime.tryParse(v)?.toLocal() ?? DateTime.now()) : DateTime.now();
int _i(dynamic v) => (v as num?)?.toInt() ?? 0;

/// One chat in the list: a community's announcements or group, or a direct message.
class ChatSummary {
  ChatSummary(Map<String, dynamic> r)
      : id = r['chat_id'] as String,
        kind = r['kind'] as String? ?? 'group',
        name = r['name'] as String? ?? '',
        avatarId = r['avatar_id'] as String?,
        communityId = r['community_id'] as String?,
        communityName = r['community_name'] as String? ?? '',
        communityAvatar = r['community_avatar'] as String?,
        peerId = r['peer_id'] as String?,
        adminsOnly = r['admins_only'] as bool? ?? false,
        role = r['role'] as String?,
        lastAt = _t(r['last_at']),
        lastBody = r['last_body'] as String?,
        lastKind = r['last_kind'] as String?,
        lastPhoto = r['last_photo'] as bool? ?? false,
        lastDeleted = r['last_deleted'] as bool? ?? false,
        lastBy = r['last_by'] as String?,
        lastMine = r['last_mine'] as bool? ?? false,
        unread = _i(r['unread']);

  final String id, kind, name, communityName;
  final String? avatarId, communityId, communityAvatar, peerId, role, lastBody, lastKind, lastBy;
  final bool adminsOnly, lastPhoto, lastDeleted, lastMine;
  final DateTime lastAt;
  final int unread;

  bool get isDm => kind == 'dm';
  bool get isAnnounce => kind == 'announce';
  bool get isAdmin => role == 'owner' || role == 'admin';

  /// Whether the user may write here (the server also checks mutes).
  bool get canSend => isDm || isAdmin || !(isAnnounce || adminsOnly);

  /// "Ali: See you at the park", "You sent a photo", "This message was deleted".
  String get preview {
    if (lastKind == null) return isDm ? 'Say hello' : 'No messages yet';
    if (lastKind == 'system') return lastBody ?? '';
    if (lastDeleted) return 'This message was deleted';
    final who = lastMine ? 'You' : (isDm ? null : (lastBy ?? 'Someone'));
    final what = lastPhoto && (lastBody ?? '').isEmpty ? 'sent a photo' : (lastBody ?? '');
    if (who == null) return lastPhoto && (lastBody ?? '').isEmpty ? 'Photo' : what;
    return lastPhoto && (lastBody ?? '').isEmpty ? '$who $what' : '$who: $what';
  }
}

/// A community the user is in.
class Community {
  Community(Map<String, dynamic> r)
      : id = r['id'] as String,
        name = r['name'] as String? ?? '',
        description = r['description'] as String? ?? '',
        avatarId = r['avatar_id'] as String?,
        isPublic = r['is_public'] as bool? ?? false,
        needsApproval = r['needs_approval'] as bool? ?? true,
        membersInvite = r['members_invite'] as bool? ?? false,
        membersCreateGroups = r['members_create_groups'] as bool? ?? false,
        linkToken = r['link_token'] as String?,
        role = r['role'] as String? ?? 'member',
        members = _i(r['members']),
        requests = _i(r['requests']);

  final String id, name, description, role;
  final String? avatarId, linkToken;
  final bool isPublic, needsApproval, membersInvite, membersCreateGroups;
  final int members, requests;

  bool get isOwner => role == 'owner';
  bool get isAdmin => role == 'owner' || role == 'admin';
  bool get canInvite => isAdmin || membersInvite;
  bool get canCreateGroups => isAdmin || membersCreateGroups;
}

/// A group (or the announcements) inside a community.
class GroupInfo {
  GroupInfo(Map<String, dynamic> r)
      : id = r['chat_id'] as String,
        kind = r['kind'] as String? ?? 'group',
        name = r['name'] as String? ?? '',
        avatarId = r['avatar_id'] as String?,
        adminsOnly = r['admins_only'] as bool? ?? false,
        members = _i(r['members']),
        joined = r['joined'] as bool? ?? false;
  final String id, kind, name;
  final String? avatarId;
  final bool adminsOnly, joined;
  final int members;
  bool get isAnnounce => kind == 'announce';
}

/// A person in a community, in a search, or waiting (request, invite, blocked).
class Person {
  Person(Map<String, dynamic> r)
      : id = (r['user_id'] ?? r['id']) as String,
        name = r['name'] as String? ?? 'Petlee user',
        avatarId = r['avatar_id'] as String?,
        role = r['role'] as String? ?? 'member',
        mutedUntil = r['muted_until'] == null ? null : _t(r['muted_until']),
        what = r['what'] as String? ?? '',
        note = r['note'] as String? ?? '',
        username = r['username'] as String?;
  final String id, name, role, what, note;
  final String? avatarId;

  /// Their unique @username, when they chose one.
  final String? username;
  String get handle => username == null ? '' : '@$username';
  final DateTime? mutedUntil;
  bool get isAdmin => role == 'owner' || role == 'admin';
  bool get muted => mutedUntil != null && mutedUntil!.isAfter(DateTime.now());
}

/// An invitation waiting for the user.
class Invite {
  Invite(Map<String, dynamic> r)
      : communityId = r['community_id'] as String,
        name = r['name'] as String? ?? '',
        avatarId = r['avatar_id'] as String?,
        members = _i(r['members']),
        invitedBy = r['invited_by'] as String? ?? 'Someone';
  final String communityId, name, invitedBy;
  final String? avatarId;
  final int members;
}

/// What someone sees before joining (from the invite link or search).
class CommunityPreview {
  CommunityPreview(Map<String, dynamic> r)
      : id = r['id'] as String,
        name = r['name'] as String? ?? '',
        description = r['description'] as String? ?? '',
        avatarId = r['avatar_id'] as String?,
        needsApproval = r['needs_approval'] as bool? ?? true,
        members = _i(r['members']),
        status = r['status'] as String? ?? 'none';
  final String id, name, description, status; // status: member | invited | requested | banned | none
  final String? avatarId;
  final bool needsApproval;
  final int members;
}

class ChatMessage {
  ChatMessage(Map<String, dynamic> r)
      : id = r['id'] as String,
        chatId = r['chat_id'] as String,
        userId = r['user_id'] as String?,
        kind = r['kind'] as String? ?? 'text',
        body = r['body'] as String? ?? '',
        photo = r['photo'] as String?,
        replyTo = r['reply_to'] as String?,
        deleted = r['deleted'] as bool? ?? false,
        at = _t(r['created_at']);
  final String id, chatId, kind, body;
  final String? userId, photo, replyTo;
  final bool deleted;
  final DateTime at;
  bool get system => kind == 'system';
}

/// A name and avatar for a user id.
class Profile {
  const Profile(this.name, this.avatarId, [this.username]);
  final String name;
  final String? avatarId;
  final String? username;
}

/// The user's chats and communities, live. Created when signed in to an online account.
class ChatHub extends ChangeNotifier {
  ChatHub();

  SupabaseClient? _db;
  RealtimeChannel? _live;
  final photos = CloudPhotoCache('chat_photos');

  List<ChatSummary> chats = const [];
  List<Community> communities = const [];
  List<Invite> invites = const [];
  final profiles = <String, Profile>{};

  /// People the user blocked (their messages are hidden; direct chats stop both ways).
  Set<String> blocked = const {};

  /// The user's own @username, or null until they choose one.
  String? myUsername;
  bool myUsernameLoaded = false;

  /// Agreed to the community rules (once per account; saved online, so not asked again).
  bool rulesAgreed = false;

  /// On the Petlee team: sees every report and decides ([adminReports], [adminDecide]).
  bool isAdmin = false;

  /// 'owner' or 'admin' on the Petlee team (null: neither). Only the owner removes admins.
  String? adminRole;
  bool get isOwner => adminRole == 'owner';

  /// Open reports waiting for the team (admins only).
  int openReports = 0;

  /// Muted chats: chat id → muted until (null: until turned back on).
  Map<String, DateTime?> mutes = const {};

  /// Suspended for breaking the rules: can read, but not send or post.
  bool suspended = false;

  /// When the suspension ends by itself (null: until the team lifts it).
  DateTime? suspendedUntil;

  /// A message from someone else arrived (not in the chat that is open on screen).
  void Function(ChatMessage m)? onIncoming;

  /// True once the lists have been loaded at least once.
  bool loaded = false;

  /// Why the last load failed, or null.
  String? problem;

  /// Messages of the open chats, newest last.
  final _open = <String, List<ChatMessage>>{};
  final _openListeners = <String, int>{};

  String? get myId => _db?.auth.currentUser?.id;
  bool get online => _db != null && myId != null;

  int get unread => chats.fold(0, (n, c) => n + c.unread);
  int get unreadDirect => chats.where((c) => c.isDm).fold(0, (n, c) => n + c.unread);

  /// Starts for the signed-in user (null: stops, signed out).
  void bind(SupabaseClient? db) {
    if (identical(db, _db) && _live != null) return;
    _live?.unsubscribe();
    _live = null;
    _db = db;
    chats = const [];
    communities = const [];
    invites = const [];
    blocked = const {};
    myUsername = null;
    myUsernameLoaded = false;
    isAdmin = suspended = rulesAgreed = false;
    adminRole = null;
    suspendedUntil = null;
    mutes = const {};
    openReports = 0;
    _open.clear();
    loaded = false;
    photos.download = db == null ? null : (key) => db.storage.from('chat-photos').download(key).timeout(const Duration(seconds: 30));
    notifyListeners();
    if (db == null || myId == null) return;
    // every new or changed message in the user's chats (Row Level Security only sends those)
    _live = db
        .channel('chat-messages')
        .onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: 'messages', callback: _onChange)
        .subscribe();
    unawaited(refresh());
  }

  void _onChange(PostgresChangePayload p) {
    final row = p.newRecord.isNotEmpty ? p.newRecord : p.oldRecord;
    if (row['id'] == null || row['chat_id'] == null) return;
    final m = ChatMessage(row);
    if (p.eventType == PostgresChangeEvent.insert && !m.system && m.userId != null && m.userId != myId && !blocked.contains(m.userId) && !isMuted(m.chatId) && (_openListeners[m.chatId] ?? 0) == 0) {
      onIncoming?.call(m);
    }
    final list = _open[m.chatId];
    if (list != null) {
      final i = list.indexWhere((x) => x.id == m.id);
      if (i >= 0) {
        list[i] = m;
      } else {
        list.add(m);
        list.sort((a, b) => a.at.compareTo(b.at));
      }
      final uid = m.userId;
      if (uid != null && !profiles.containsKey(uid)) unawaited(_loadProfiles({uid}));
      if (_openListeners[m.chatId] != null && _openListeners[m.chatId]! > 0) unawaited(markRead(m.chatId));
    }
    _soon();
  }

  Timer? _debounce;
  void _soon() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () => unawaited(refresh()));
    notifyListeners();
  }

  /// Loads the chat list, communities and invitations.
  Future<void> refresh() async {
    final db = _db;
    if (db == null || myId == null) return;
    try {
      final r = await Future.wait(<Future<dynamic>>[
        db.rpc('my_chats'),
        db.rpc('my_communities'),
        db.rpc('my_invites'),
        db.rpc('my_blocks'),
        db.from('profiles').select('username, rules_agreed_at').eq('id', myId!).maybeSingle(),
        db.rpc('my_admin_role'),
        db.rpc('my_suspension'),
        db.rpc('my_mutes'),
      ]).timeout(const Duration(seconds: 20));
      chats = [for (final x in r[0] as List) ChatSummary((x as Map).cast<String, dynamic>())];
      communities = [for (final x in r[1] as List) Community((x as Map).cast<String, dynamic>())];
      invites = [for (final x in r[2] as List) Invite((x as Map).cast<String, dynamic>())];
      blocked = {for (final x in r[3] as List) (x as Map)['user_id'] as String};
      myUsername = (r[4] as Map?)?['username'] as String?;
      rulesAgreed = (r[4] as Map?)?['rules_agreed_at'] != null;
      myUsernameLoaded = true;
      adminRole = r[5] as String?;
      isAdmin = adminRole != null;
      final sus = r[6] as Map?;
      suspended = sus != null;
      suspendedUntil = sus?['until'] == null ? null : DateTime.parse(sus!['until'] as String).toLocal();
      mutes = {for (final x in r[7] as List) (x as Map)['chat_id'] as String: x['until'] == null ? null : DateTime.parse(x['until'] as String).toLocal()};
      if (isAdmin) openReports = (await db.rpc('admin_reports', params: {'p_open': true}).timeout(const Duration(seconds: 20)) as List).length;
      problem = null;
      loaded = true;
    } catch (e) {
      problem = 'Could not load your chats. Check your internet connection.';
      debugPrint('Chats: $e');
    }
    notifyListeners();
  }

  /// Calls a database function; returns its result, or throws a [ChatError] with a message to show.
  Future<dynamic> _call(String fn, [Map<String, dynamic>? params]) async {
    final db = _db;
    if (db == null) throw const ChatError('Sign in to an online account to use chats');
    try {
      return await db.rpc(fn, params: params).timeout(const Duration(seconds: 20));
    } on PostgrestException catch (e) {
      throw ChatError(_friendly(e.message));
    } on TimeoutException {
      throw const ChatError('No answer from the internet. Try again.');
    } on SocketException {
      throw const ChatError('No internet connection');
    }
  }

  static String _friendly(String m) {
    if (m.contains('profiles_username_key')) return 'That username is taken. Try another one';
    if (m.contains('violates check constraint')) return 'Please check what you typed';
    if (m.contains('JWT') || m.contains('not authenticated')) return 'Please sign in again';
    return m;
  }

  ChatSummary? chat(String id) => chats.where((c) => c.id == id).firstOrNull;
  Community? community(String? id) => communities.where((c) => c.id == id).firstOrNull;
  List<ChatSummary> chatsOf(String communityId) => chats.where((c) => c.communityId == communityId).toList();

  // ---------------------------------------------------------------- communities

  Future<String> createCommunity({required String name, String description = '', String? avatarId, bool isPublic = false}) async {
    final id = await _call('create_community', {'p_name': name.trim(), 'p_description': description.trim(), 'p_avatar_id': avatarId, 'p_public': isPublic}) as String;
    await refresh();
    return id;
  }

  Future<void> updateCommunity(Community c, {String? name, String? description, String? avatarId, bool? isPublic, bool? needsApproval, bool? membersInvite, bool? membersCreateGroups}) async {
    await _call('update_community', {
      'p_id': c.id,
      'p_name': name ?? c.name,
      'p_description': description ?? c.description,
      'p_avatar_id': avatarId ?? c.avatarId,
      'p_public': isPublic ?? c.isPublic,
      'p_needs_approval': needsApproval ?? c.needsApproval,
      'p_members_invite': membersInvite ?? c.membersInvite,
      'p_members_create_groups': membersCreateGroups ?? c.membersCreateGroups,
    });
    await refresh();
  }

  /// The invite link's token: [on] false turns it off (null), [fresh] makes a new one.
  Future<String?> inviteLink(String communityId, {bool on = true, bool fresh = false}) async {
    final t = await _call('community_link', {'p_id': communityId, 'p_on': on, 'p_new': fresh}) as String?;
    await refresh();
    return t;
  }

  /// The link people tap to join (see [BackendConfig.inviteLinkBase]).
  static String linkFor(String token) => '${BackendConfig.inviteLinkBase}$token';

  /// The token in a pasted or tapped invite link, or null.
  static String? tokenIn(String text) => RegExp(r'join/([a-z0-9]{20})\b').firstMatch(text.trim())?.group(1) ?? (RegExp(r'^[a-z0-9]{20}$').hasMatch(text.trim()) ? text.trim() : null);

  Future<CommunityPreview?> preview({String? id, String? token}) async {
    final r = await _call('community_preview', {'p_id': id, 'p_token': token});
    return r == null ? null : CommunityPreview((r as Map).cast<String, dynamic>());
  }

  /// Joins (or asks to join): 'joined' | 'requested' | 'member'.
  Future<String> join({String? id, String? token, String note = ''}) async {
    final r = await _call('join_community', {'p_id': id, 'p_token': token, 'p_note': note.trim()}) as String;
    await refresh();
    return r;
  }

  Future<void> cancelRequest(String id) => _call('cancel_request', {'p_id': id});

  Future<List<CommunityPreview>> findCommunities(String q) async {
    final r = await _call('find_communities', {'p_query': q.trim()}) as List;
    return [for (final x in r) CommunityPreview({...(x as Map).cast<String, dynamic>(), 'needs_approval': true})];
  }

  Future<List<Person>> findPeople(String q) async {
    if (q.trim().length < 2) return const [];
    final r = await _call('find_people', {'p_query': q.trim()}) as List;
    return [for (final x in r) Person((x as Map).cast<String, dynamic>())];
  }

  Future<int> invite(String communityId, List<String> users) async => _i(await _call('invite_people', {'p_id': communityId, 'p_users': users}));
  Future<void> cancelInvite(String communityId, String user) => _call('cancel_invite', {'p_id': communityId, 'p_user': user});

  Future<void> answerInvite(String communityId, bool accept) async {
    await _call('respond_invite', {'p_id': communityId, 'p_accept': accept});
    await refresh();
  }

  Future<void> answerRequest(String communityId, String user, bool approve) async {
    await _call('respond_request', {'p_id': communityId, 'p_user': user, 'p_approve': approve});
    await refresh();
  }

  Future<List<GroupInfo>> groups(String communityId) async {
    final r = await _call('community_groups', {'p_id': communityId}) as List;
    return [for (final x in r) GroupInfo((x as Map).cast<String, dynamic>())];
  }

  Future<List<Person>> people(String communityId) async {
    final r = await _call('community_people', {'p_id': communityId}) as List;
    final l = [for (final x in r) Person((x as Map).cast<String, dynamic>())];
    for (final p in l) {
      profiles[p.id] = Profile(p.name, p.avatarId);
    }
    return l;
  }

  /// For admins: join requests, invitations sent and blocked people.
  Future<List<Person>> waiting(String communityId) async {
    final r = await _call('community_waiting', {'p_id': communityId}) as List;
    return [for (final x in r) Person((x as Map).cast<String, dynamic>())];
  }

  Future<void> removeMember(String communityId, String user, {bool block = false}) => _call('remove_member', {'p_id': communityId, 'p_user': user, 'p_ban': block});
  Future<void> unblock(String communityId, String user) => _call('unban_member', {'p_id': communityId, 'p_user': user});
  Future<void> setAdmin(String communityId, String user, bool admin) => _call('set_admin', {'p_id': communityId, 'p_user': user, 'p_admin': admin});
  Future<void> mute(String communityId, String user, int hours) => _call('mute_member', {'p_id': communityId, 'p_user': user, 'p_hours': hours});

  Future<void> makeOwner(String communityId, String user) async {
    await _call('transfer_owner', {'p_id': communityId, 'p_user': user});
    await refresh();
  }

  Future<void> leave(String communityId) async {
    await _call('leave_community', {'p_id': communityId});
    await refresh();
  }

  Future<void> deleteCommunity(String communityId) async {
    await _call('delete_community', {'p_id': communityId});
    await refresh();
  }

  // ---------------------------------------------------------------- groups

  Future<String> createGroup(String communityId, String name, {String? avatarId, bool adminsOnly = false}) async {
    final id = await _call('create_group', {'p_id': communityId, 'p_name': name.trim(), 'p_avatar_id': avatarId, 'p_admins_only': adminsOnly}) as String;
    await refresh();
    return id;
  }

  Future<void> updateGroup(String chatId, String name, bool adminsOnly) async {
    await _call('update_group', {'p_chat': chatId, 'p_name': name.trim(), 'p_admins_only': adminsOnly});
    await refresh();
  }

  Future<void> deleteGroup(String chatId) async {
    await _call('delete_group', {'p_chat': chatId});
    await refresh();
  }

  Future<void> joinGroup(String chatId) async {
    await _call('join_group', {'p_chat': chatId});
    await refresh();
  }

  Future<void> leaveGroup(String chatId) async {
    await _call('leave_group', {'p_chat': chatId});
    await refresh();
  }

  // ---------------------------------------------------------------- direct messages

  /// The direct chat with [userId] (made the first time).
  Future<String> directChat(String userId) async {
    final id = await _call('start_dm', {'p_user': userId}) as String;
    await refresh();
    return id;
  }

  // ---------------------------------------------------------------- messages

  /// The open chat's messages (oldest first), or null before they are loaded.
  List<ChatMessage>? messages(String chatId) => _open[chatId];

  /// A chat screen opened: load its newest messages and keep them live.
  Future<void> open(String chatId) async {
    _openListeners[chatId] = (_openListeners[chatId] ?? 0) + 1;
    await _loadLatest(chatId);
    await markRead(chatId);
  }

  void close(String chatId) {
    final n = (_openListeners[chatId] ?? 1) - 1;
    if (n <= 0) {
      _openListeners.remove(chatId);
      _open.remove(chatId);
    } else {
      _openListeners[chatId] = n;
    }
  }

  Future<void> _loadLatest(String chatId) async {
    final db = _db;
    if (db == null) return;
    try {
      final r = await db.from('messages').select().eq('chat_id', chatId).order('created_at', ascending: false).limit(80).timeout(const Duration(seconds: 20));
      final list = [for (final x in r.reversed) ChatMessage(x)];
      final known = _open[chatId] ?? const [];
      // keep anything that arrived live while loading
      for (final m in known) {
        if (!list.any((x) => x.id == m.id)) list.add(m);
      }
      list.sort((a, b) => a.at.compareTo(b.at));
      _open[chatId] = list;
      await _loadProfiles({for (final m in list) ?m.userId});
      notifyListeners();
    } catch (e) {
      debugPrint('Chats: could not load messages: $e');
      _open[chatId] ??= [];
      notifyListeners();
    }
  }

  /// Older messages, before the oldest one shown. False when there are none.
  Future<bool> loadEarlier(String chatId) async {
    final db = _db;
    final list = _open[chatId];
    if (db == null || list == null || list.isEmpty) return false;
    final r = await db.from('messages').select().eq('chat_id', chatId).lt('created_at', list.first.at.toUtc().toIso8601String()).order('created_at', ascending: false).limit(80);
    if (r.isEmpty) return false;
    list.insertAll(0, [for (final x in r.reversed) ChatMessage(x)]);
    await _loadProfiles({for (final m in list) ?m.userId});
    notifyListeners();
    return true;
  }

  /// Loads names, avatars and usernames that aren't known yet.
  Future<void> ensureProfiles(Set<String> ids) async {
    if (ids.any((i) => !profiles.containsKey(i))) await _loadProfiles(ids);
  }

  final _asking = <String>{};

  Future<void> _loadProfiles(Set<String> ids) async {
    final db = _db;
    final missing = ids.where((i) => !profiles.containsKey(i) && !_asking.contains(i)).toList();
    if (db == null || missing.isEmpty) return;
    _asking.addAll(missing);
    try {
      final r = await db.from('profiles').select('id, name, avatar_id, username').inFilter('id', missing);
      for (final p in r) {
        profiles[p['id'] as String] = Profile((p['name'] as String?)?.trim().isNotEmpty == true ? p['name'] as String : 'Petlee user', p['avatar_id'] as String?, p['username'] as String?);
      }
      for (final i in missing) {
        profiles.putIfAbsent(i, () => const Profile('Petlee user', null));
      }
      notifyListeners();
    } catch (_) {
    } finally {
      _asking.removeAll(missing);
    }
  }

  /// Sends a message (text and/or a photo on the phone). Throws [ChatError] when it can't.
  Future<void> send(String chatId, {String text = '', File? photo, String? replyTo}) async {
    final db = _db;
    final me = myId;
    if (db == null || me == null) throw const ChatError('Sign in to an online account to use chats');
    String? key;
    if (photo != null) {
      final bytes = await photo.readAsBytes();
      final png = bytes.length > 8 && bytes[0] == 0x89 && bytes[1] == 0x50;
      key = '$chatId/${newUuid()}.${png ? 'png' : 'jpg'}';
      try {
        await db.storage.from('chat-photos').uploadBinary(key, bytes, fileOptions: FileOptions(contentType: png ? 'image/png' : 'image/jpeg')).timeout(const Duration(seconds: 60));
      } catch (e) {
        throw const ChatError('Could not send the photo. Try again.');
      }
    }
    try {
      final row = await db
          .from('messages')
          .insert({'chat_id': chatId, 'user_id': me, 'body': text.trim(), 'photo': key, 'reply_to': replyTo})
          .select()
          .single()
          .timeout(const Duration(seconds: 20));
      _onChange(PostgresChangePayload(schema: 'public', table: 'messages', commitTimestamp: DateTime.now(), eventType: PostgresChangeEvent.insert, newRecord: row, oldRecord: const {}, errors: null));
    } on PostgrestException catch (e) {
      throw ChatError(e.code == '42501' ? 'You can\'t send messages here' : _friendly(e.message));
    } on TimeoutException {
      throw const ChatError('No answer from the internet. Try again.');
    }
  }

  Future<void> deleteMessage(String id) => _call('delete_message', {'p_id': id});

  // ---------------------------------------------------------------- mute

  /// Whether new messages in this chat stay quiet (no notification).
  bool isMuted(String chatId) {
    if (!mutes.containsKey(chatId)) return false;
    final until = mutes[chatId];
    return until == null || until.isAfter(DateTime.now());
  }

  /// When a timed mute ends (null: not muted, or muted until turned back on).
  DateTime? mutedUntil(String chatId) => isMuted(chatId) ? mutes[chatId] : null;

  /// Mutes chats for [time] (null: until turned back on); [time] zero unmutes.
  Future<void> muteChats(Iterable<String> chatIds, Duration? time) async {
    final ids = chatIds.toList();
    final unmute = time == Duration.zero;
    final hours = time == null ? 0 : (time.inMinutes / 60).ceil();
    for (final id in ids) {
      await _call('mute_chat', {'p_chat': id, 'p_hours': unmute ? null : hours});
    }
    final next = Map<String, DateTime?>.of(mutes);
    for (final id in ids) {
      if (unmute) {
        next.remove(id);
      } else {
        next[id] = time == null ? null : DateTime.now().add(time);
      }
    }
    mutes = next;
    notifyListeners();
  }

  Future<void> unmuteChats(Iterable<String> chatIds) => muteChats(chatIds, Duration.zero);

  /// Marks every chat in the list as read.
  Future<void> markAllRead(Iterable<String> chatIds) async {
    for (final id in chatIds.toList()) {
      await _call('mark_read', {'p_chat': id});
    }
    await refresh();
  }

  Future<void> markRead(String chatId) async {
    try {
      await _call('mark_read', {'p_chat': chatId});
      final i = chats.indexWhere((c) => c.id == chatId);
      if (i >= 0 && chats[i].unread > 0) unawaited(refresh());
    } catch (_) {}
  }

  // ---------------------------------------------------------------- profile

  /// Saves the user's public name and avatar (shown to people in their chats).
  Future<void> saveProfile(String name, String? avatarId) async {
    final db = _db;
    final me = myId;
    if (db == null || me == null) return;
    try {
      await db.from('profiles').upsert({'id': me, 'name': name.trim(), 'avatar_id': avatarId, 'updated_at': DateTime.now().toUtc().toIso8601String()});
      profiles[me] = Profile(name.trim(), avatarId);
    } catch (e) {
      debugPrint('Chats: could not save profile: $e');
    }
  }

  Profile profileOf(String? id) => id == null ? const Profile('Petlee user', null) : (profiles[id] ?? const Profile('', null));

  // ---------------------------------------------------------------- usernames

  /// 3 to 20 lowercase letters, numbers, dots or underscores.
  static String? usernameProblem(String u) {
    final t = u.trim().toLowerCase();
    if (t.length < 3) return 'At least 3 characters';
    if (t.length > 20) return 'At most 20 characters';
    if (!RegExp(r'^[a-z0-9_.]+$').hasMatch(t)) return 'Only letters, numbers, dots and underscores';
    return null;
  }

  /// Whether nobody has this username yet (works before signing in).
  static Future<bool?> usernameFree(SupabaseClient db, String u) async {
    try {
      return await db.rpc('username_available', params: {'p_username': u.trim().toLowerCase()}).timeout(const Duration(seconds: 10)) as bool;
    } catch (e) {
      debugPrint('Username check: $e');
      return null;
    }
  }

  /// Usernames made from someone's name, email and pet ("sara.khan", "sara.and.milo",
  /// "sarakhan7"...), best first. Only well-formed ones; not checked online.
  static List<String> usernameIdeas({String name = '', String email = '', String pet = '', int seed = 0}) {
    List<String> words(String s) => s.toLowerCase().split(RegExp(r'[^a-z0-9]+')).where((w) => w.isNotEmpty).toList();
    final n = words(name), p = words(pet);
    final mail = email.split('@').first.toLowerCase().replaceAll(RegExp(r'[^a-z0-9_.]'), '').replaceAll(RegExp(r'^[._]+|[._]+$'), '');
    final first = n.isNotEmpty ? n.first : (words(mail).isNotEmpty ? words(mail).first : 'petlee');
    final last = n.length > 1 ? n.last : '';
    final r = (seed.abs() % 90) + 10; // two digits that change with [seed]
    final out = <String>[
      if (last.isNotEmpty) '$first.$last',
      if (p.isNotEmpty) '$first.and.${p.first}',
      if (last.isNotEmpty) '$first$last',
      if (mail.isNotEmpty) mail,
      if (last.isNotEmpty) '${first}_$last',
      if (p.isNotEmpty) '${p.first}.${first[0]}',
      first,
      '$first$r',
      if (last.isNotEmpty) '$first.$last$r',
      '$first.pets',
      '$first${r + 7}',
      '$first.${(r * 7) % 900 + 100}',
    ];
    final seen = <String>{};
    return [
      for (final u in out.map((u) => u.length > 20 ? u.substring(0, 20).replaceAll(RegExp(r'[._]+$'), '') : u))
        if (usernameProblem(u) == null && seen.add(u)) u,
    ];
  }

  /// Up to [count] of [usernameIdeas] that nobody has yet (checked online, together).
  static Future<List<String>> suggestUsernames(SupabaseClient db, {String name = '', String email = '', String pet = '', int count = 3}) async {
    final ideas = usernameIdeas(name: name, email: email, pet: pet, seed: DateTime.now().millisecond);
    final free = await Future.wait(ideas.map((u) => usernameFree(db, u)));
    return [for (final (i, u) in ideas.indexed) if (free[i] == true) u].take(count).toList();
  }

  /// Saves that the user agreed to the community rules (kept true here even if saving fails;
  /// it is sent again next time).
  Future<void> agreeRules() async {
    if (!rulesAgreed) {
      rulesAgreed = true;
      notifyListeners();
    }
    try {
      await _call('agree_rules');
    } catch (e) {
      debugPrint('Rules: $e');
    }
  }

  Future<void> setUsername(String u) async {
    myUsername = await _call('set_username', {'p_username': u.trim().toLowerCase()}) as String;
    myUsernameLoaded = true;
    final me = myId;
    if (me != null) profiles.remove(me);
    notifyListeners();
  }

  // ---------------------------------------------------------------- the Petlee team (admins)

  /// Reports for the team: open ones, or ones already decided.
  Future<List<AdminReport>> adminReports({bool open = true}) async {
    final rows = await _call('admin_reports', {'p_open': open}) as List;
    final list = [for (final x in rows) AdminReport((x as Map).cast<String, dynamic>())];
    if (open && openReports != list.length) {
      openReports = list.length;
      notifyListeners();
    }
    return list;
  }

  /// The messages around a report (the reported one marked).
  Future<List<ReportContextLine>> reportContext(String reportId) async {
    final rows = await _call('admin_report_context', {'p_report': reportId}) as List;
    return [for (final x in rows) ReportContextLine((x as Map).cast<String, dynamic>())];
  }

  /// The team's decision: 'dismiss', 'remove', 'suspend' (for [days], null: until lifted) or 'unsuspend'.
  Future<void> adminDecide(String reportId, String action, {String reason = '', int? days}) async {
    await _call('admin_decide', {'p_report': reportId, 'p_action': action, 'p_reason': reason, 'p_days': days});
  }

  /// Any other admin portal function (see features/admin/admin_api.dart); errors as [ChatError].
  Future<dynamic> adminCall(String fn, [Map<String, dynamic>? params]) => _call(fn, params);

  // ---------------------------------------------------------------- blocking and reports

  bool isBlocked(String? userId) => userId != null && blocked.contains(userId);

  Future<void> blockUser(String userId) async {
    final db = _db;
    if (db == null) throw const ChatError('Sign in to an online account to use chats');
    try {
      await db.from('user_blocks').upsert({'user_id': myId, 'blocked_id': userId}, ignoreDuplicates: true).timeout(const Duration(seconds: 20));
    } catch (e) {
      throw ChatError('Could not block. ${e is PostgrestException ? _friendly(e.message) : 'Check your internet connection.'}');
    }
    blocked = {...blocked, userId};
    notifyListeners();
    unawaited(refresh());
  }

  Future<void> unblockUser(String userId) async {
    final db = _db;
    if (db == null) throw const ChatError('Sign in to an online account to use chats');
    try {
      await db.from('user_blocks').delete().eq('user_id', myId!).eq('blocked_id', userId).timeout(const Duration(seconds: 20));
    } catch (e) {
      throw const ChatError('Could not unblock. Check your internet connection.');
    }
    blocked = {...blocked}..remove(userId);
    notifyListeners();
    unawaited(refresh());
  }

  Future<List<Person>> blockedPeople() async => [for (final x in await _call('my_blocks') as List) Person((x as Map).cast<String, dynamic>())];

  /// Sends a report to the Petlee team. [kind]: user, message, group, community, breed, lost, adopt.
  Future<void> report({required String kind, required String ref, required String reason, String note = '', String? userId, String snapshot = ''}) async {
    final db = _db;
    if (db == null || myId == null) throw const ChatError('Sign in to an online account to report');
    String cut(String s, int n) => s.length > n ? s.substring(0, n) : s;
    try {
      await db.from('reports').insert({
        'reporter_id': myId,
        'kind': kind,
        'ref': cut(ref, 80),
        'reported_user': ?userId,
        'reason': cut(reason, 80),
        'note': cut(note.trim(), 1000),
        'snapshot': cut(snapshot, 2000),
      }).timeout(const Duration(seconds: 20));
    } catch (e) {
      debugPrint('Report: $e');
      throw const ChatError('Could not send the report. Check your internet connection.');
    }
  }

  @override
  void dispose() {
    _live?.unsubscribe();
    _debounce?.cancel();
    super.dispose();
  }
}

/// A message to show when a chat action is not possible.
/// A report, as the Petlee team sees it.
class AdminReport {
  AdminReport(Map<String, dynamic> j)
      : id = j['id'] as String,
        kind = j['kind'] as String,
        ref = j['ref'] as String,
        reason = j['reason'] as String,
        note = j['note'] as String? ?? '',
        snapshot = j['snapshot'] as String? ?? '',
        at = DateTime.parse(j['created_at'] as String).toLocal(),
        status = j['status'] as String,
        reporterId = j['reporter_id'] as String?,
        reporterName = j['reporter_name'] as String? ?? '',
        reporterUsername = j['reporter_username'] as String?,
        userId = j['user_id'] as String?,
        userName = j['user_name'] as String? ?? '',
        userUsername = j['user_username'] as String?,
        userReports = (j['user_reports'] as num?)?.toInt() ?? 0,
        userSuspended = j['user_suspended'] == true;
  final String id, kind, ref, reason, note, snapshot, status;
  final DateTime at;
  final String? reporterId, reporterUsername, userId, userUsername;
  final String reporterName, userName;
  final int userReports;
  final bool userSuspended;

  bool get open => status == 'open';

  /// Whether "Remove" can take the reported thing down.
  bool get removable => const {'message', 'lost', 'breed', 'group'}.contains(kind) && RegExp(r'^[0-9a-f-]{36}$').hasMatch(ref);
}

/// One message shown around a report.
class ReportContextLine {
  ReportContextLine(Map<String, dynamic> j)
      : id = j['id'] as String,
        userId = j['user_id'] as String?,
        name = j['user_name'] as String? ?? '',
        body = j['body'] as String? ?? '',
        photo = j['photo'] != null,
        deleted = j['deleted'] == true,
        at = DateTime.parse(j['created_at'] as String).toLocal(),
        reported = j['is_reported'] == true;
  final String id, name, body;
  final String? userId;
  final bool photo, deleted, reported;
  final DateTime at;
}

class ChatError implements Exception {
  const ChatError(this.message);
  final String message;
  @override
  String toString() => message;
}
