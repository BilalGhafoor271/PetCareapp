import 'package:flutter/foundation.dart';

import '../chat/chat_hub.dart';

/// The admin portal's calls to Supabase. Every function checks on the server that the caller is
/// on the Petlee team (supabase/migrations/20261216220000_admin_portal.sql); errors come back as
/// [ChatError] with a message to show.
class AdminApi {
  AdminApi(this.hub);
  final ChatHub hub;

  /// Tests answer the calls themselves (function name, parameters → the server's reply).
  @visibleForTesting
  static Future<dynamic> Function(String fn, Map<String, dynamic>? params)? fake;

  Future<dynamic> _call(String fn, [Map<String, dynamic>? params]) {
    final f = fake;
    return f != null ? f(fn, params) : hub.adminCall(fn, params);
  }

  Future<AdminStats> stats() async => AdminStats(_map(await _call('admin_stats')));

  /// [filter]: 'all', 'reported', 'suspended' or 'admins'.
  Future<List<AdminPerson>> people(String q, {String filter = 'all'}) async =>
      [for (final x in await _list('admin_find_people', {'p_q': q, 'p_filter': filter})) AdminPerson(x)];

  Future<AdminPersonDetail> person(String id) async => AdminPersonDetail(_map(await _call('admin_person', {'p_user': id})));

  /// Their latest messages. Looking is written to the activity log.
  /// [before]: the older page, before this time (only the first page is logged).
  Future<List<AdminMessage>> messagesOf(String id, {DateTime? before, int limit = 20}) async =>
      [for (final x in await _list('admin_person_messages', {'p_user': id, 'p_before': before?.toUtc().toIso8601String(), 'p_limit': limit})) AdminMessage(x)];

  /// [days] null: until lifted.
  Future<void> suspend(String id, {required String reason, int? days}) => _call('admin_suspend', {'p_user': id, 'p_reason': reason, 'p_days': days});
  Future<void> unsuspend(String id) => _call('admin_unsuspend', {'p_user': id});

  Future<List<AdminCommunity>> communities(String q) async => [for (final x in await _list('admin_communities', {'p_q': q})) AdminCommunity(x)];
  Future<List<AdminGroup>> groups(String communityId) async => [for (final x in await _list('admin_community_groups', {'p_id': communityId})) AdminGroup(x)];
  Future<void> deleteCommunity(String id) => _call('admin_delete_community', {'p_id': id});
  Future<void> deleteGroup(String id) => _call('admin_delete_group', {'p_id': id});

  /// [kind]: 'lost' (lost and found) or 'breed'.
  Future<List<AdminPost>> posts(String kind) async => [for (final x in await _list('admin_posts', {'p_kind': kind})) AdminPost(x)];
  Future<AdminPostDetail> post(String kind, String id) async => AdminPostDetail(((await _call('admin_post', {'p_kind': kind, 'p_id': id})) as Map).cast<String, dynamic>());
  Future<void> removePost(String kind, String id) => _call('admin_remove_post', {'p_kind': kind, 'p_id': id});

  Future<List<AdminEntry>> admins() async => [for (final x in await _list('admin_list')) AdminEntry(x)];

  /// By email or @username; the account must exist.
  Future<void> addAdmin(String who) => _call('admin_add', {'p_who': who.trim()});

  /// Owner only.
  Future<void> removeAdmin(String id) => _call('admin_remove', {'p_user': id});

  Future<List<LogEntry>> log({int limit = 150}) async => [for (final x in await _list('admin_log_list', {'p_limit': limit})) LogEntry(x)];

  Future<List<Map<String, dynamic>>> _list(String fn, [Map<String, dynamic>? params]) async =>
      [for (final x in (await _call(fn, params) as List? ?? const [])) (x as Map).cast<String, dynamic>()];

  static Map<String, dynamic> _map(dynamic v) => (v as Map? ?? const {}).cast<String, dynamic>();
}

DateTime? _t(dynamic v) => v == null ? null : DateTime.tryParse(v as String)?.toLocal();
int _i(dynamic v) => v is int ? v : (v is num ? v.toInt() : int.tryParse('$v') ?? 0);

/// "sara.k•••@gmail.com": enough to recognise an email without showing all of it.
String maskEmail(String? email) {
  if (email == null || !email.contains('@')) return email ?? '';
  final at = email.indexOf('@');
  final name = email.substring(0, at);
  final keep = name.length <= 3 ? 1 : (name.length / 2).ceil().clamp(1, 7);
  return '${name.substring(0, keep)}•••${email.substring(at)}';
}

class AdminStats {
  AdminStats(Map<String, dynamic> r)
      : people = _i(r['people']),
        peopleWeek = _i(r['people_week']),
        communities = _i(r['communities']),
        groups = _i(r['groups']),
        messagesToday = _i(r['messages_today']),
        messagesWeek = _i(r['messages_week']),
        openReports = _i(r['open_reports']),
        suspended = _i(r['suspended']),
        lost = _i(r['lost']),
        breed = _i(r['breed']),
        admins = _i(r['admins']);
  final int people, peopleWeek, communities, groups, messagesToday, messagesWeek, openReports, suspended, lost, breed, admins;
}

class AdminPerson {
  AdminPerson(Map<String, dynamic> r)
      : id = r['id'] as String,
        name = r['name'] as String? ?? '',
        username = r['username'] as String?,
        email = r['email'] as String?,
        joined = _t(r['joined']),
        lastSeen = _t(r['last_seen']),
        reports = _i(r['reports']),
        suspended = r['suspended'] == true,
        suspendedUntil = _t(r['suspended_until']),
        role = r['role'] as String?;
  final String id, name;
  final String? username, email, role;
  final DateTime? joined, lastSeen, suspendedUntil;
  final int reports;
  final bool suspended;
  String get display => name.isNotEmpty ? name : (username != null ? '@$username' : 'No name');
}

class AdminPersonDetail extends AdminPerson {
  AdminPersonDetail(super.r)
      : suspendedReason = r['suspended_reason'] as String? ?? '',
        suspendedBy = r['suspended_by'] as String?,
        reportsSent = _i(r['reports_sent']),
        blockedBy = _i(r['blocked_by']),
        reported = _i(r['reported']),
        communities = [for (final x in (r['communities'] as List? ?? const [])) ((x as Map)['name'] as String? ?? '', x['role'] as String? ?? 'member')],
        reportList = [for (final x in (r['reports'] as List? ?? const [])) PersonReport((x as Map).cast<String, dynamic>())];
  final String suspendedReason;
  final String? suspendedBy;
  final int reportsSent, blockedBy, reported;
  final List<(String, String)> communities; // name, role
  final List<PersonReport> reportList;
}

class PersonReport {
  PersonReport(Map<String, dynamic> r)
      : reason = r['reason'] as String? ?? '',
        note = r['note'] as String? ?? '',
        status = r['status'] as String? ?? 'open',
        by = r['by'] as String? ?? '',
        at = _t(r['at']) ?? DateTime.now();
  final String reason, note, status, by;
  final DateTime at;
}

class AdminMessage {
  AdminMessage(Map<String, dynamic> r)
      : id = r['id'] as String? ?? '',
        chat = r['chat_name'] as String? ?? '',
        body = r['body'] as String? ?? '',
        photo = r['photo'] != null,
        deleted = r['deleted'] == true,
        at = _t(r['created_at']) ?? DateTime.now();
  final String id, chat, body;
  final bool photo, deleted;
  final DateTime at;
}

class AdminCommunity {
  AdminCommunity(Map<String, dynamic> r)
      : id = r['id'] as String,
        name = r['name'] as String? ?? '',
        owner = r['owner_name'] as String? ?? '',
        members = _i(r['members']),
        groups = _i(r['groups']),
        isPublic = r['is_public'] == true,
        created = _t(r['created_at']),
        openReports = _i(r['open_reports']);
  final String id, name, owner;
  final int members, groups, openReports;
  final bool isPublic;
  final DateTime? created;
}

class AdminGroup {
  AdminGroup(Map<String, dynamic> r)
      : id = r['id'] as String,
        kind = r['kind'] as String? ?? 'group',
        name = r['name'] as String? ?? '',
        members = _i(r['members']),
        messages = _i(r['messages']);
  final String id, kind, name;
  final int members, messages;
  bool get isAnnounce => kind == 'announce';
}

class AdminPost {
  AdminPost(Map<String, dynamic> r)
      : id = r['id'] as String,
        kind = r['kind'] as String? ?? '',
        title = r['title'] as String? ?? '',
        place = r['place'] as String? ?? '',
        userId = r['user_id'] as String?,
        userName = r['user_name'] as String? ?? '',
        username = r['username'] as String?,
        photo = r['photo'] as String?,
        at = _t(r['created_at']) ?? DateTime.now(),
        reports = _i(r['reports']);
  final String id, kind, title, place, userName;
  final String? userId, username, photo;
  final DateTime at;
  final int reports;
}

/// One post in full ([AdminApi.post]): what the poster wrote, sightings, reports about it.
class AdminPostDetail {
  AdminPostDetail(Map<String, dynamic> r)
      : id = r['id'] as String,
        kind = r['kind'] as String? ?? '',
        name = r['name'] as String? ?? '',
        species = r['species'] as String? ?? 'dog',
        breed = r['breed'] as String? ?? '',
        sex = r['sex'] as String?,
        ageYears = (r['age_years'] as num?)?.toDouble(),
        area = r['area'] as String? ?? '',
        description = r['description'] as String? ?? '',
        phone = r['phone'] as String? ?? '',
        status = r['status'] as String? ?? 'open',
        photo = r['photo'] as String?,
        avatarId = r['avatar_id'] as String?,
        lat = (r['lat'] as num?)?.toDouble(),
        lng = (r['lng'] as num?)?.toDouble(),
        traits = [for (final t in (r['traits'] as List?) ?? const []) '$t'],
        at = _t(r['created_at']) ?? DateTime.now(),
        updated = _t(r['updated_at']),
        userId = r['user_id'] as String?,
        userName = r['user_name'] as String? ?? '',
        username = r['username'] as String?,
        sightings = [
          for (final x in (r['sightings'] as List?) ?? const [])
            (by: (x as Map)['by'] as String? ?? '', userId: x['user_id'] as String?, text: x['text'] as String? ?? '', at: _t(x['at']) ?? DateTime.now())
        ],
        reports = [for (final x in (r['reports'] as List?) ?? const []) PersonReport((x as Map).cast<String, dynamic>())];
  final String id, kind, name, species, breed, area, description, phone, status, userName;
  final String? sex, photo, avatarId, userId, username;
  final double? ageYears, lat, lng;
  final List<String> traits;
  final DateTime at;
  final DateTime? updated;
  final List<({String by, String? userId, String text, DateTime at})> sightings;
  final List<PersonReport> reports;
}

class AdminEntry {
  AdminEntry(Map<String, dynamic> r)
      : id = r['user_id'] as String,
        name = r['name'] as String? ?? '',
        username = r['username'] as String?,
        email = r['email'] as String?,
        role = r['role'] as String? ?? 'admin',
        addedBy = r['added_by'] as String?,
        addedAt = _t(r['added_at']);
  final String id, name, role;
  final String? username, email, addedBy;
  final DateTime? addedAt;
  bool get isOwner => role == 'owner';
}

class LogEntry {
  LogEntry(Map<String, dynamic> r)
      : admin = r['admin_name'] as String? ?? '',
        action = r['action'] as String? ?? '',
        targetKind = r['target_kind'] as String? ?? '',
        targetId = r['target_id'] as String?,
        target = r['target_name'] as String? ?? '',
        detail = r['detail'] as String? ?? '',
        at = _t(r['at']) ?? DateTime.now();
  final String admin, action, targetKind, target, detail;
  final String? targetId;
  final DateTime at;

  /// "suspended", "removed a message by", … (the admin's name goes before, the target after).
  String get verb => switch (action) {
        'suspended' => 'suspended',
        'unsuspended' => 'lifted the suspension of',
        'viewed_messages' => 'looked at the messages of',
        'removed_message' => 'removed a message by',
        'removed_lost' || 'removed_breed' || 'removed_post' => 'removed the post',
        'removed_group' || 'deleted_group' => 'deleted the group',
        'deleted_community' => 'deleted the community',
        'dismissed_report' => 'dismissed a report about',
        'added_admin' => 'made an admin:',
        'removed_admin' => 'removed as admin:',
        _ => action.replaceAll('_', ' '),
      };
}
