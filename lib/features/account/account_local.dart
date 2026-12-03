import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../data/app_services.dart';
import '../../data/repo.dart';

/// Someone who helps care for the pets on this phone (partner, family member, pet sitter).
class FamilyMember {
  FamilyMember({required this.id, required this.name, required this.email, this.role = 'carer', this.status = 'pending', DateTime? since}) : since = since ?? DateTime.now();
  final String id;
  String name;
  String email;
  String role; // key into content.json FROLE: co | carer | view
  String status; // pending | active
  DateTime since;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'email': email, 'role': role, 'status': status, 'since': since.toIso8601String()};
  factory FamilyMember.fromJson(Map<String, dynamic> j) =>
      FamilyMember(id: j['id'], name: j['name'] ?? '', email: j['email'] ?? '', role: j['role'] ?? 'carer', status: 'active', since: parseIso(j['since'] ?? ''));
}

/// Account extras that AccountStore has no fields for: family members and which inbox items were read. Saved on the device per account under `pp:<account>:accountLocal`.
class AccountLocal extends ChangeNotifier {
  AccountLocal._(this._services, this._account) {
    _load();
  }

  static final Map<String, AccountLocal> _cache = {};

  /// The extras for the signed-in account.
  static AccountLocal of(AppServices s) {
    final acct = s.currentAccount.isEmpty ? 'guest' : s.currentAccount;
    return _cache.putIfAbsent(acct, () => AccountLocal._(s, acct));
  }

  final AppServices _services;
  final String _account;

  final List<FamilyMember> family = [];
  final Set<String> readInbox = {};

  String get _key => 'pp:$_account:accountLocal';

  /// How many people the pets can be shared with.
  static const familyLimit = 5;

  void _load() {
    final raw = _services.prefs.getString(_key);
    if (raw == null) {
      if (_account == 'sara@example.com') _seedDemo();
      return;
    }
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      family.addAll(((j['family'] as List?) ?? []).map((e) => FamilyMember.fromJson((e as Map).cast<String, dynamic>())));
      readInbox.addAll(((j['read'] as List?) ?? []).cast<String>());
    } catch (e) {
      debugPrint('Could not read account extras: $e');
    }
  }

  void _seedDemo() {
    final now = DateTime.now();
    family.addAll([
      FamilyMember(id: 'f_ali', name: 'Ali Khan', email: 'ali@example.com', role: 'co', status: 'active', since: now.subtract(const Duration(days: 300))),
      FamilyMember(id: 'f_mom', name: 'Mom', email: 'linda@example.com', role: 'carer', status: 'active', since: now.subtract(const Duration(days: 120))),
    ]);
    save();
  }

  void save() {
    // Check-ins (Health) pick from these names.
    final names = family.map((f) => f.name.trim().split(' ').first).where((n) => n.isNotEmpty).toList();
    final a = _services.account;
    if (a.helpers.join('|') != names.join('|')) a.set((x) => x.helpers = names);
    notifyListeners();
    _services.prefs.setString(
      _key,
      jsonEncode({'family': family.map((f) => f.toJson()).toList(), 'read': readInbox.toList()}),
    );
  }

  Map<String, dynamic> toJson() => {'family': family.map((f) => f.toJson()).toList()};

  // ---------------------------------------------------------------- family
  /// Add a helper who uses this phone. No invite or email: there is no server.
  FamilyMember addHelper(String name, String role) {
    final m = FamilyMember(id: newId('f_'), name: name.trim(), email: '', role: role, status: 'active');
    family.add(m);
    save();
    return m;
  }

  void setRole(String id, String role) {
    family.where((f) => f.id == id).firstOrNull?.role = role;
    save();
  }

  void removeMember(String id) {
    family.removeWhere((f) => f.id == id);
    save();
  }

  // ---------------------------------------------------------------- inbox
  void markRead(Iterable<String> ids) {
    readInbox.addAll(ids);
    save();
  }

  /// Remove everything (used before deleting the account).
  Future<void> wipe() async {
    family.clear();
    readInbox.clear();
    await _services.prefs.remove(_key);
    _cache.remove(_account);
    notifyListeners();
  }
}
