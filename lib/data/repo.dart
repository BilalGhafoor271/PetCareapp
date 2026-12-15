import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Base class for every feature's data store. Data is saved on the device as JSON,
/// separately for each signed-in account (key = `pp:<account>:<storeKey>`).
///
/// A store: extends Repo, sets [storeKey], implements [toJson]/[fromJson]/[clear],
/// calls [save] after every change (which also notifies listeners), and may implement [seedDemo].
abstract class Repo extends ChangeNotifier {
  String get storeKey;

  SharedPreferences? _prefs;
  String _account = 'guest';

  /// Called after every [save] (the cloud sync uses it to copy the change online).
  void Function(Repo store)? onSaved;

  /// When this store last changed on this phone (ms since 1970), 0 if never saved.
  int get stamp => _prefs?.getInt('$_key:t') ?? 0;

  String get account => _account;

  Map<String, dynamic> toJson();
  void fromJson(Map<String, dynamic> json);

  /// Reset to an empty state (new account, sign out, delete).
  void clear();

  /// Fill with the demo content (called by AppServices.startDemo after pets are seeded).
  void seedDemo(Object services) {}

  Future<void> attach(SharedPreferences prefs, String account) async {
    _prefs = prefs;
    _account = account;
    clear();
    final raw = prefs.getString(_key);
    if (raw != null) {
      try {
        fromJson(jsonDecode(raw) as Map<String, dynamic>);
      } catch (e) {
        debugPrint('Could not read $storeKey: $e');
      }
    }
    notifyListeners();
  }

  String get _key => 'pp:$_account:$storeKey';

  /// Persist and notify listeners.
  void save() {
    notifyListeners();
    _prefs?.setString(_key, jsonEncode(toJson()));
    _prefs?.setInt('$_key:t', DateTime.now().millisecondsSinceEpoch);
    onSaved?.call(this);
  }

  /// Takes a newer copy from the cloud: loads it, saves it on the phone with its own time,
  /// and does not send it back.
  void takeCloudCopy(Map<String, dynamic> json, int changedAt) {
    clear();
    try {
      fromJson(json);
    } catch (e) {
      debugPrint('Could not read cloud copy of $storeKey: $e');
      return;
    }
    _prefs?.setString(_key, jsonEncode(toJson()));
    _prefs?.setInt('$_key:t', changedAt);
    notifyListeners();
  }

  Future<void> wipe() async {
    clear();
    await _prefs?.remove(_key);
    await _prefs?.remove('$_key:t');
    notifyListeners();
  }
}

/// Small helpers for JSON-safe ids and dates.
String newId([String prefix = '']) => '$prefix${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${(DateTime.now().hashCode & 0xfff).toRadixString(36)}';
String isoDate(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
DateTime parseIso(String s) => DateTime.tryParse(s) ?? DateTime.now();
String todayIso() => isoDate(DateTime.now());
