import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/community/community_store.dart';
import 'backend_config.dart';
import 'repo.dart';

/// Accounts and data sync through the online Supabase project.
///
/// The phone stays the main copy: every store still saves on the phone first, so the app works
/// without internet. When online, each changed store is copied to the `user_stores` table (a few
/// seconds after the change), and on sign-in or when the app comes back to the front, any newer
/// copy from another phone is taken. If both changed, the newest change wins.
class Cloud with WidgetsBindingObserver implements LostRemote {
  Cloud._(this._db);
  final SupabaseClient _db;

  /// Connects to the project, or returns null (then the app runs on the phone only, as in tests).
  static Future<Cloud?> start() async {
    try {
      await Supabase.initialize(url: BackendConfig.url, publishableKey: BackendConfig.publishableKey);
      final c = Cloud._(Supabase.instance.client);
      WidgetsBinding.instance.addObserver(c);
      return c;
    } catch (e) {
      debugPrint('Cloud unavailable: $e');
      return null;
    }
  }

  User? get user => _db.auth.currentUser;

  /// The Supabase client, for the chats (see ChatHub).
  SupabaseClient get client => _db;
  String? get email => user?.email?.trim().toLowerCase();

  // ---------------------------------------------------------------- accounts

  /// Shown when the email has an account but the password is wrong (callers compare against it).
  static const wrongPassword = 'Wrong password. Please try again.';

  /// Shown when no account has this email.
  static const noAccount = 'No account with this email. Check it, or create an account.';

  // Supabase says only "invalid credentials" (it does not tell which); this is that, until
  // signIn has asked which one it was
  static const _badLogin = 'Wrong email or password. Please try again.';
  static const offline = 'No internet connection. Connect and try again.';

  /// Turns any error into a short message for people.
  static String why(Object e) {
    if (e is AuthRetryableFetchException || e is SocketException || e is TimeoutException || e is HttpException) return offline;
    if (e is AuthException) {
      final code = e.code ?? '';
      if (code == 'invalid_credentials') return _badLogin;
      if (code == 'user_already_exists' || code == 'email_exists') return 'An account with this email already exists. Log in instead.';
      if (code == 'weak_password') return 'Choose a stronger password: at least 8 characters.';
      if (code.startsWith('over_')) return 'Too many tries. Wait a few minutes and try again.';
      if (code == 'otp_expired') return 'That code is not right or has expired. Ask for a new one.';
      if (code == 'email_address_invalid' || code == 'validation_failed') return 'Please check your email address.';
      if (code == 'email_provider_disabled' || code == 'signup_disabled') return 'Sign-up is turned off right now. Please try again later.';
      return e.message;
    }
    final s = e.toString();
    if (s.contains('SocketException') || s.contains('ClientException') || s.contains('Failed host lookup')) return offline;
    return 'Something went wrong. Please try again.';
  }

  Future<String?> _try(Future<void> Function() run) async {
    try {
      await run().timeout(const Duration(seconds: 20));
      return null;
    } catch (e) {
      debugPrint('Cloud: $e');
      return why(e);
    }
  }

  Future<String?> signUp(String email, String password, {String? name}) => _try(() async {
    final r = await _db.auth.signUp(email: email, password: password, data: {'name': ?name});
    // "Confirm email" is off in the project, so a session comes straight back. If it is ever
    // turned on, there is no session until the person clicks the link in the email.
    if (r.session == null) throw const AuthException('Check your email to confirm your account, then log in.');
  });

  static const noUsername = 'No account with this username. Check it, or create an account.';

  /// The email behind a @username, given only with the right password (so a username never
  /// reveals an email). Returns (email, null) or (null, a message to show).
  Future<(String?, String?)> emailForUsername(String username, String password) async {
    try {
      final r = await _db.rpc('login_email', params: {'p_username': username, 'p_password': password}).timeout(const Duration(seconds: 20));
      final email = r is Map ? r['email'] : null;
      if (email is String) return (email, null);
      return (null, r is Map && r['error'] == 'wrong_password' ? wrongPassword : noUsername);
    } on PostgrestException catch (e) {
      debugPrint('Cloud: $e');
      return (null, e.message.startsWith('Too many') ? e.message : 'Something went wrong. Please try again.');
    } catch (e) {
      debugPrint('Cloud: $e');
      return (null, why(e));
    }
  }

  /// Logs in. On a failed login it says whether the password was wrong or there is no account
  /// with this email ([wrongPassword], [noAccount]).
  Future<String?> signIn(String email, String password) async {
    final err = await _try(() => _db.auth.signInWithPassword(email: email, password: password));
    if (err != _badLogin) return err;
    try {
      final known = await _db.rpc('email_registered', params: {'p_email': email}).timeout(const Duration(seconds: 10));
      return known == true ? wrongPassword : noAccount;
    } catch (e) {
      debugPrint('Cloud: $e');
      return err; // could not ask: say it could be either
    }
  }

  Future<void> signOut() async {
    await flush();
    try {
      await _db.auth.signOut();
    } catch (e) {
      debugPrint('Cloud sign out: $e'); // the session is removed from the phone anyway
    }
    _dirty.clear();
    _services = null;
  }

  /// Checks the current password, then sets the new one.
  Future<String?> changePassword(String current, String next) async {
    final e = email;
    if (e == null) return 'Please log in again first.';
    final check = await signIn(e, current);
    if (check == wrongPassword) return 'Your current password is not right.';
    if (check != null) return check;
    return _try(() => _db.auth.updateUser(UserAttributes(password: next)));
  }

  /// Forgot password, step 1: emails a 6-digit code.
  Future<String?> sendResetCode(String email) => _try(() => _db.auth.resetPasswordForEmail(email));

  /// Forgot password, step 2: the code from the email and the new password. Signs in.
  Future<String?> resetWithCode(String email, String code, String newPassword) => _try(() async {
    await _db.auth.verifyOTP(type: OtpType.recovery, email: email, token: code.trim());
    await _db.auth.updateUser(UserAttributes(password: newPassword));
  });

  /// Deletes the login and every synced row (the database does the rest).
  Future<String?> deleteAccount() async {
    final err = await _try(() => _db.rpc('delete_my_account'));
    if (err == null) {
      _dirty.clear();
      _services = null;
      try {
        await _db.auth.signOut(scope: SignOutScope.local);
      } catch (_) {}
    }
    return err;
  }

  // ---------------------------------------------------------------- sync

  List<Repo> _stores = const [];
  SharedPreferences? _prefs;
  String? _account; // the phone's account key the stores are attached to
  Object? _services;
  final _dirty = <String>{};
  Timer? _soon, _retry;
  bool _syncing = false;

  bool get _active => _services != null && _account != null && user != null && email == _account;

  /// Starts syncing [stores] for [account] (the signed-in email). Call after the stores are attached.
  void bind(Object services, SharedPreferences prefs, List<Repo> stores, String account) {
    _services = services;
    _prefs = prefs;
    _stores = stores;
    _account = account;
    _dirty
      ..clear()
      ..addAll(_loadDirty());
    for (final s in stores) {
      s.onSaved = _changed;
    }
  }

  void unbind() {
    for (final s in _stores) {
      s.onSaved = null;
    }
    _services = null;
  }

  void _changed(Repo s) {
    if (!_active) return;
    _dirty.add(s.storeKey);
    _saveDirty();
    _soon?.cancel();
    _soon = Timer(const Duration(seconds: 2), flush);
  }

  /// Sends every store changed on this phone and not sent yet.
  Future<void> flush() async {
    _soon?.cancel();
    if (!_active || _dirty.isEmpty) return;
    final uid = user!.id;
    final keys = _dirty.toList();
    final rows = [
      for (final s in _stores)
        if (keys.contains(s.storeKey))
          {
            'user_id': uid,
            'store_key': s.storeKey,
            'data': s.toJson(),
            'updated_at': DateTime.fromMillisecondsSinceEpoch(s.stamp == 0 ? DateTime.now().millisecondsSinceEpoch : s.stamp).toUtc().toIso8601String(),
          },
    ];
    try {
      await _db.from('user_stores').upsert(rows, onConflict: 'user_id,store_key').timeout(const Duration(seconds: 20));
      _dirty.removeAll(keys);
      _saveDirty();
    } catch (e) {
      debugPrint('Cloud: could not send ${keys.join(', ')}: $e');
      _retryLater();
    }
  }

  /// Takes newer copies from the cloud and sends newer copies from this phone.
  Future<void> syncNow() async {
    if (!_active || _syncing) return;
    _syncing = true;
    try {
      final rows = await _db.from('user_stores').select('store_key, data, updated_at').timeout(const Duration(seconds: 20));
      final remote = {for (final r in rows) r['store_key'] as String: r};
      for (final s in _stores) {
        final r = remote[s.storeKey];
        final remoteAt = r == null ? 0 : DateTime.parse(r['updated_at'] as String).millisecondsSinceEpoch;
        if (r != null && remoteAt > s.stamp) {
          final data = r['data'];
          s.takeCloudCopy(data is String ? jsonDecode(data) as Map<String, dynamic> : (data as Map).cast<String, dynamic>(), remoteAt);
          _dirty.remove(s.storeKey);
        } else if (s.stamp > remoteAt) {
          _dirty.add(s.storeKey);
        }
      }
      _saveDirty();
      await flush();
    } catch (e) {
      debugPrint('Cloud: sync failed: $e');
      _retryLater();
    } finally {
      _syncing = false;
    }
  }

  void _retryLater() {
    _retry?.cancel();
    _retry = Timer(const Duration(seconds: 30), syncNow);
  }

  /// Called when the app comes back to the front (to refresh shared things like Lost & found).
  void Function()? onResume;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      syncNow();
      onResume?.call();
    }
    if (state == AppLifecycleState.paused) flush();
  }

  // ---------------------------------------------------------------- Lost & found (shared)

  @override
  String? get myId => user?.id;

  Future<bool> _ok(Future<void> Function() run) async => await _try(run) == null;

  @override
  Future<List<Map<String, dynamic>>> fetchLost() async {
    final since = DateTime.now().subtract(const Duration(days: 30)).toUtc().toIso8601String();
    final rows = await _db
        .from('lost_found')
        .select('*, lost_found_sightings(*)')
        .or('status.eq.open,updated_at.gte.$since')
        .order('created_at', ascending: false)
        .limit(300)
        .timeout(const Duration(seconds: 20));
    return [for (final r in rows) r.cast<String, dynamic>()];
  }

  @override
  Future<bool> putLost(Map<String, dynamic> row) => _ok(() => _db.from('lost_found').upsert(row));

  @override
  Future<bool> setLost(String id, Map<String, dynamic> changes) => _ok(() => _db.from('lost_found').update(changes).eq('id', id));

  @override
  Future<bool> removeLost(String id) => _ok(() => _db.from('lost_found').delete().eq('id', id));

  @override
  Future<bool> addLostSighting(String reportId, String byName, String text) =>
      _ok(() => _db.from('lost_found_sightings').insert({'report_id': reportId, 'by_name': byName, 'text': text}));

  @override
  Future<String?> uploadLostPhoto(String reportId, Uint8List bytes) async {
    final me = user?.id;
    if (me == null) return null;
    final png = bytes.length > 8 && bytes[0] == 0x89 && bytes[1] == 0x50; // otherwise a JPEG from the photo picker
    final key = '$me/$reportId.${png ? 'png' : 'jpg'}';
    final ok = await _ok(() => _db.storage
        .from('lost-photos')
        .uploadBinary(key, bytes, fileOptions: FileOptions(contentType: png ? 'image/png' : 'image/jpeg', upsert: true))
        .timeout(const Duration(seconds: 60)));
    return ok ? key : null;
  }

  @override
  Future<Uint8List> downloadLostPhoto(String key) => _db.storage.from('lost-photos').download(key).timeout(const Duration(seconds: 30));

  @override
  Future<bool> removeLostPhoto(String key) => _ok(() => _db.storage.from('lost-photos').remove([key]));

  @override
  Future<List<Map<String, dynamic>>> fetchBreeding() async {
    final rows = await _db.from('breed_listings').select().order('updated_at', ascending: false).limit(300).timeout(const Duration(seconds: 20));
    return [for (final r in rows) r.cast<String, dynamic>()];
  }

  @override
  Future<bool> putBreeding(Map<String, dynamic> row) => _ok(() => _db.from('breed_listings').upsert({...row, 'updated_at': DateTime.now().toUtc().toIso8601String()}, onConflict: 'user_id,pet_id'));

  @override
  Future<bool> removeBreeding(String petId) async {
    final me = user?.id;
    if (me == null) return false;
    return _ok(() => _db.from('breed_listings').delete().eq('user_id', me).eq('pet_id', petId));
  }

  /// The avatar list (table `avatars`, readable without an account), in display order.
  Future<List<Map<String, dynamic>>> fetchAvatars() async {
    final rows = await _db.from('avatars').select('id, label, species, facing, file, rig').eq('active', true).order('sort').timeout(const Duration(seconds: 20));
    return [for (final r in rows) r.cast<String, dynamic>()];
  }

  /// One avatar picture from the `avatars` storage bucket.
  Future<Uint8List> downloadAvatar(String file) => _db.storage.from('avatars').download(file).timeout(const Duration(seconds: 30));

  // the list of stores still to send survives the app being closed while offline
  String get _dirtyKey => 'pp:$_account:cloud-unsent';

  List<String> _loadDirty() => _prefs?.getStringList(_dirtyKey) ?? const [];

  void _saveDirty() => _prefs?.setStringList(_dirtyKey, _dirty.toList());
}
