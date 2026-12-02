import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../data/app_services.dart';
import '../../data/repo.dart';

/// A person the pets are shared with (family sharing, local demo only).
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
      FamilyMember(id: j['id'], name: j['name'] ?? '', email: j['email'] ?? '', role: j['role'] ?? 'carer', status: j['status'] ?? 'active', since: parseIso(j['since'] ?? ''));
}

/// A saved card. Only the brand, the last 4 digits and the expiry are kept.
class PayCard {
  PayCard({required this.id, required this.brand, required this.last4, required this.exp, this.isDefault = false});
  final String id;
  final String brand;
  final String last4;
  final String exp; // MM/YY
  bool isDefault;

  String get label => '$brand •••• $last4';
  Map<String, dynamic> toJson() => {'id': id, 'brand': brand, 'last4': last4, 'exp': exp, 'def': isDefault};
  factory PayCard.fromJson(Map<String, dynamic> j) => PayCard(id: j['id'], brand: j['brand'] ?? 'Card', last4: j['last4'] ?? '0000', exp: j['exp'] ?? '', isDefault: j['def'] ?? false);
}

/// A demo receipt (nothing is really charged).
class Payment {
  Payment({required this.id, required this.title, required this.sub, required this.amount, required this.currency, required this.date, this.cardId});
  final String id;
  final String title;
  final String sub;
  final double amount;
  final String currency;
  final DateTime date;
  final String? cardId;

  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'sub': sub, 'amount': amount, 'currency': currency, 'date': date.toIso8601String(), 'card': cardId};
  factory Payment.fromJson(Map<String, dynamic> j) => Payment(
    id: j['id'],
    title: j['title'] ?? '',
    sub: j['sub'] ?? '',
    amount: (j['amount'] as num?)?.toDouble() ?? 0,
    currency: j['currency'] ?? 'USD',
    date: parseIso(j['date'] ?? ''),
    cardId: j['card'],
  );
}

/// Account extras that AccountStore has no fields for: family members, saved cards, receipts and which
/// inbox items were read. Saved on the device per account under `pp:<account>:accountLocal`.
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
  final List<PayCard> cards = [];
  final List<Payment> payments = [];
  final Set<String> readInbox = {};

  String get _key => 'pp:$_account:accountLocal';

  PayCard? get defaultCard => cards.where((c) => c.isDefault).firstOrNull ?? cards.firstOrNull;
  PayCard? card(String? id) => id == null ? null : cards.where((c) => c.id == id).firstOrNull;
  int get familyLimit => _services.account.plus ? 5 : 1;

  void _load() {
    final raw = _services.prefs.getString(_key);
    if (raw == null) {
      if (_account == 'sara@example.com') _seedDemo();
      return;
    }
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      family.addAll(((j['family'] as List?) ?? []).map((e) => FamilyMember.fromJson((e as Map).cast<String, dynamic>())));
      cards.addAll(((j['cards'] as List?) ?? []).map((e) => PayCard.fromJson((e as Map).cast<String, dynamic>())));
      payments.addAll(((j['payments'] as List?) ?? []).map((e) => Payment.fromJson((e as Map).cast<String, dynamic>())));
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
    cards.addAll([PayCard(id: 'c_visa', brand: 'Visa', last4: '4242', exp: '08/28', isDefault: true), PayCard(id: 'c_mc', brand: 'Mastercard', last4: '4444', exp: '02/27')]);
    for (var i = 0; i < 4; i++) {
      payments.add(
        Payment(
          id: 'pay_$i',
          title: 'PawPilot Plus · 1 month',
          sub: 'Monthly membership',
          amount: 6.99,
          currency: 'USD',
          date: now.subtract(Duration(days: 10 + 30 * i)),
          cardId: 'c_visa',
        ),
      );
    }
    save();
  }

  void save() {
    notifyListeners();
    _services.prefs.setString(
      _key,
      jsonEncode({'family': family.map((f) => f.toJson()).toList(), 'cards': cards.map((c) => c.toJson()).toList(), 'payments': payments.map((p) => p.toJson()).toList(), 'read': readInbox.toList()}),
    );
  }

  Map<String, dynamic> toJson() => {'family': family.map((f) => f.toJson()).toList(), 'cards': cards.map((c) => c.toJson()).toList(), 'payments': payments.map((p) => p.toJson()).toList()};

  // ---------------------------------------------------------------- family
  FamilyMember invite(String name, String email, String role) {
    final m = FamilyMember(id: newId('f_'), name: name, email: email, role: role);
    family.add(m);
    save();
    // Demo: the invite is "accepted" a few seconds later.
    Future.delayed(const Duration(seconds: 4), () {
      if (family.contains(m) && m.status == 'pending') {
        m.status = 'active';
        save();
      }
    });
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

  // ---------------------------------------------------------------- cards and receipts
  PayCard addCard(String brand, String last4, String exp) {
    final c = PayCard(id: newId('c_'), brand: brand, last4: last4, exp: exp, isDefault: cards.isEmpty);
    cards.add(c);
    save();
    return c;
  }

  void makeDefault(String id) {
    for (final c in cards) {
      c.isDefault = c.id == id;
    }
    save();
  }

  void removeCard(String id) {
    cards.removeWhere((c) => c.id == id);
    if (cards.isNotEmpty && !cards.any((c) => c.isDefault)) cards.first.isDefault = true;
    save();
  }

  void addPayment(Payment p) {
    payments.insert(0, p);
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
    cards.clear();
    payments.clear();
    readInbox.clear();
    await _services.prefs.remove(_key);
    _cache.remove(_account);
    notifyListeners();
  }
}
