import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthChangeEvent, SignOutReason;

import '../core/avatar/avatar_catalog.dart';
import '../features/ai/ai_store.dart';
import '../features/community/community_store.dart';
import '../features/community/lost_pictures.dart';
import '../features/chat/chat_hub.dart';
import '../features/health/health_store.dart';
import '../features/money/money_store.dart';
import 'account_store.dart';
import 'cloud.dart';
import 'content.dart';
import 'pets_store.dart';
import '../services/walk_watch.dart';
import 'repo.dart';
import 'sharing.dart';

/// Holds every data store and the signed-in account. Get it in widgets with `context.app`
/// (rebuilds when any store changes) or `context.appRead` (no rebuild, for callbacks).
class AppServices {
  AppServices({this.cloud});

  /// The online accounts and sync (null in tests and when it could not start: phone only).
  final Cloud? cloud;

  final account = AccountStore();
  final pets = PetsStore();
  final health = HealthStore();
  final money = MoneyStore();
  final community = CommunityStore();
  final ai = AiStore();

  /// Communities, groups and direct messages (online accounts only).
  final chats = ChatHub();

  /// Family and carers: pets shared with other members, and theirs shared with this account.
  final sharing = SharingStore();

  /// Order matters for seeding: account and pets first.
  List<Repo> get stores => [account, pets, health, money, community, ai];

  late final SharedPreferences prefs;
  String currentAccount = '';

  bool get signedIn => currentAccount.isNotEmpty;
  bool get onboarded => signedIn && pets.hasPets;
  Region get region => AppContent.instance.region(account.region);
  String get currency => region.currency;
  AppContent get content => AppContent.instance;

  static const demoEmail = 'sara@example.com';
  bool get isDemo => currentAccount == demoEmail;

  /// True when accounts live online (sign-up, login and password reset go through the cloud).
  bool get online => cloud != null;

  Future<void> init() async {
    prefs = await SharedPreferences.getInstance();
    currentAccount = prefs.getString('pp:current') ?? '';
    await StickerLibrary.instance.init(prefs);
    final c = cloud;
    // An account made on this phone before accounts went online has no online login yet:
    // log in again once, which creates it and copies the data up.
    // The demo account (sample data) is only for tests: the real app signs out of it.
    if (c != null && signedIn && (isDemo || c.email != currentAccount)) {
      if (!isDemo) loginEnded.value = currentAccount;
      currentAccount = '';
      await prefs.remove('pp:current');
    }
    await _attachAll();
    _watchLogin();
    unawaited(cloud?.syncNow());
    _getAvatars();
    _whereAmI();
  }

  /// The online login can come back after the app started (no internet at launch, a token refreshed
  /// late): then connect the chats.
  void _watchLogin() {
    final c = cloud;
    if (c == null) return;
    c.client.auth.onAuthStateChange.listen((s) {
      // the online login ended by itself (its token was refused, e.g. an old one restored from a
      // backup): everything online would fail as "no internet". Go to Log in, email filled in.
      if (s.event == AuthChangeEvent.signedOut && s.signOutReason != SignOutReason.userInitiated && signedIn && !isDemo) {
        unawaited(_loginHasEnded());
        return;
      }
      if (signedIn && !isDemo && c.user != null && !chats.online) {
        chats.bind(c.client);
        unawaited(saveChatProfile());
      }
    }, onError: (_) {});
  }

  /// The email of an account whose online login ended by itself; the login screen says so.
  final loginEnded = ValueNotifier<String?>(null);

  Future<void> _loginHasEnded() async {
    final email = currentAccount;
    currentAccount = '';
    await prefs.remove('pp:current');
    loginEnded.value = email;
    await _attachAll();
  }

  /// Chats say "not connected" while the user is signed in on the phone: try to get the online
  /// login back. Returns whether chats are online now.
  Future<bool> reconnectChats() async {
    final c = cloud;
    if (c == null || !signedIn || isDemo) return false;
    try {
      if (c.client.auth.currentSession != null) await c.client.auth.refreshSession().timeout(const Duration(seconds: 15));
    } catch (e) {
      debugPrint('Chats: could not refresh the login: $e');
    }
    if (c.user == null) return false;
    chats.bind(c.client);
    await saveChatProfile();
    await chats.refresh();
    return chats.online;
  }

  /// Downloads the avatar list and pictures (new ones too, each start). Whenever the list changes,
  /// pets that still need an avatar get one.
  void _getAvatars() {
    final c = cloud;
    if (c == null) return;
    final lib = StickerLibrary.instance;
    // AVATAR_SLOW=true (a demo build only): each picture takes a moment longer, to watch them arrive
    const slow = bool.fromEnvironment('AVATAR_SLOW');
    lib.connect(
      list: c.fetchAvatars,
      download: slow ? (f) => Future.delayed(const Duration(milliseconds: 1500), () => c.downloadAvatar(f)) : c.downloadAvatar,
    );
    lib.addListener(pets.fitStickers);
    unawaited(lib.refresh());
  }

  /// Asks for the phone's location (the system asks permission the first time) and uses it as
  /// the centre for Lost & found distances. Quiet when location is off or not allowed.
  void _whereAmI() {
    if (cloud == null || !signedIn || isDemo) return;
    unawaited(() async {
      final here = await WalkWatch.here(always: false);
      if (here != null && signedIn) community.setMapCentre(here.lat, here.lng);
      await community.refreshLost();
      await community.refreshBreeding();
    }());
  }

  Future<void> _attachAll() async {
    if (signedIn) loginEnded.value = null;
    cloud?.unbind();
    for (final s in stores) {
      await s.attach(prefs, currentAccount.isEmpty ? 'guest' : currentAccount);
    }
    await _relinkPetPhotos();
    final online = signedIn && !isDemo ? cloud : null;
    await sharing.attach(prefs, currentAccount.isEmpty ? 'guest' : currentAccount, online == null ? null : SupabaseSharing(online.client), pets, health);
    community.remote = online;
    LostPhotoCache.instance.download = online?.downloadLostPhoto;
    chats.bind(online?.client);
    saveChatProfile();
    online?.bind(this, prefs, stores, currentAccount);
    cloud?.onResume = online == null
        ? null
        : () {
            unawaited(community.refreshLost());
            unawaited(community.refreshBreeding());
            unawaited(chats.refresh());
            unawaited(sharing.refresh());
          };
  }

  /// The name and avatar other people see in chats: the account's name and the active pet's avatar.
  Future<void> saveChatProfile() async {
    if (!chats.online) return;
    await chats.saveProfile(account.name.trim().isEmpty ? account.firstName : account.name, stickerIdOf(upgradeStickerPath(pets.active?.photoPath)));
  }

  /// iOS moves the app's folder on every update or reinstall, so a saved full path to a pet photo
  /// stops working. Point each photo back into this run's pet_photos folder (same file name).
  Future<void> _relinkPetPhotos() async {
    String? docs;
    var changed = false;
    for (final p in pets.pets) {
      final path = p.photoPath;
      if (path == null || isAppPicture(path) || !path.contains('/pet_photos/') || File(path).existsSync()) continue;
      try {
        docs ??= (await getApplicationDocumentsDirectory()).path;
      } catch (_) {
        return; // no documents folder (tests)
      }
      final moved = '$docs/pet_photos/${path.split('/').last}';
      if (moved != path && File(moved).existsSync()) {
        p.photoPath = moved;
        changed = true;
      }
    }
    if (changed) pets.update(pets.pets.first);
  }

  /// True while signing in, until the account's data is on the phone: the app keeps showing the
  /// login screen meanwhile (not "add your first pet" for an account that already has pets).
  final opening = ValueNotifier(false);

  /// Admins may use the app without a pet (to run the admin portal); remembered per account.
  final petSkipped = ValueNotifier(false);
  String get _noPetKey => 'pp:$currentAccount:noPet';
  bool get mayUseWithoutPet => pets.hasPets || (chats.isAdmin && (prefs.getBool(_noPetKey) ?? false));
  Future<void> skipPet() async {
    await prefs.setBool(_noPetKey, true);
    petSkipped.value = !petSkipped.value; // rebuilds the gate
  }

  /// Sign in (email code verified, Apple or Google). Creates the account on first sign-in.
  Future<void> signIn(String email, {String? name}) async {
    opening.value = true;
    try {
      currentAccount = email.trim().toLowerCase();
      await prefs.setString('pp:current', currentAccount);
      await _attachAll();
      // take the online copy first, so a new phone shows the account's data instead of
      // filling in defaults that would then count as newer and overwrite it
      if (!isDemo) await cloud?.syncNow();
    } finally {
      opening.value = false;
    }
    _whereAmI(); // first sign-in on this phone: asks for location permission
    if (account.email.isEmpty) {
      account.set((a) {
        a.email = currentAccount;
        a.name = name ?? _nameFromEmail(currentAccount);
        a.createdAt = DateTime.now();
      });
    }
  }

  // ---------------------------------------------------------------- accounts on this phone
  // Passwords never leave the phone and are never stored: only a salted, stretched SHA-256 hash
  // under `pp:auth:<email>`. There is no server, so there is no password reset by email.

  static String _norm(String email) => email.trim().toLowerCase();
  String _authKey(String email) => 'pp:auth:${_norm(email)}';

  /// True if this email has an account on this phone (with or without a password yet).
  bool accountExists(String email) => prefs.containsKey(_authKey(email)) || prefs.containsKey('pp:${_norm(email)}:account');

  static String _hash(String salt, String password) {
    var bytes = utf8.encode('$salt:$password');
    for (var i = 0; i < 20000; i++) {
      bytes = Uint8List.fromList(sha256.convert(bytes).bytes);
    }
    return base64Encode(bytes);
  }

  Future<void> _setPassword(String email, String password) async {
    final rnd = Random.secure();
    final salt = base64Encode(List<int>.generate(16, (_) => rnd.nextInt(256)));
    await prefs.setString(_authKey(email), jsonEncode({'salt': salt, 'hash': _hash(salt, password)}));
  }

  /// Create a new account. Returns an error message, or null on success (then signed in).
  Future<String?> createAccount({required String email, required String password, String? name}) async {
    final c = cloud;
    if (c != null) {
      final err = await c.signUp(_norm(email), password, name: name);
      if (err != null) return err;
      await signIn(email, name: name);
      return null;
    }
    if (accountExists(email)) return 'An account with this email already exists. Log in instead.';
    await _setPassword(email, password);
    await signIn(email, name: name);
    return null;
  }

  // ---------------------------------------------------------------- recovery code (forgot password)
  // There is no email reset (no server), so each account gets a recovery code to write down.
  // Only a salted hash of it is stored, under `pp:recover:<email>`.

  String _recoverKey(String email) => 'pp:recover:${_norm(email)}';
  static String _normCode(String code) => code.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
  bool hasRecoveryCode([String? email]) => prefs.containsKey(_recoverKey(email ?? currentAccount));

  /// Makes a new recovery code for the signed-in account (the old one stops working) and returns it,
  /// e.g. "K7QD-M2PX-9HTA". Shown once; the owner writes it down.
  Future<String> newRecoveryCode() async {
    const chars = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789'; // no 0/O, 1/I/L
    final rnd = Random.secure();
    final raw = List.generate(12, (_) => chars[rnd.nextInt(chars.length)]).join();
    final salt = base64Encode(List<int>.generate(16, (_) => rnd.nextInt(256)));
    await prefs.setString(_recoverKey(currentAccount), jsonEncode({'salt': salt, 'hash': _hash(salt, raw)}));
    return '${raw.substring(0, 4)}-${raw.substring(4, 8)}-${raw.substring(8)}';
  }

  /// Forgot password: set a new password with the recovery code. Returns an error, or null (then signed in).
  Future<String?> resetPassword({required String email, required String code, required String newPassword}) async {
    if (!accountExists(email)) return 'No account with this email on this phone.';
    final raw = prefs.getString(_recoverKey(email));
    if (raw == null) return 'This account has no recovery code, so the password can\'t be reset.';
    final j = jsonDecode(raw) as Map<String, dynamic>;
    if (_hash(j['salt'] as String, _normCode(code)) != j['hash']) return 'That recovery code is not right. Check it and try again.';
    if (newPassword.length < 8) return 'Use at least 8 characters.';
    await _setPassword(email, newPassword);
    await signIn(email);
    return null;
  }

  /// Change the password while signed in. Returns an error, or null.
  Future<String?> changePassword({required String current, required String newPassword}) async {
    if (cloud != null && !isDemo) {
      if (newPassword.length < 8) return 'Use at least 8 characters.';
      return cloud!.changePassword(current, newPassword);
    }
    final raw = prefs.getString(_authKey(currentAccount));
    if (raw != null) {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      if (_hash(j['salt'] as String, current) != j['hash']) return 'Your current password is not right.';
    }
    if (newPassword.length < 8) return 'Use at least 8 characters.';
    await _setPassword(currentAccount, newPassword);
    return null;
  }

  /// For an account with no recovery code and a forgotten password: remove it from this phone to start again.
  Future<void> removeLockedAccount(String email) async {
    final e = _norm(email);
    for (final k in prefs.getKeys().where((k) => k.startsWith('pp:$e:')).toList()) {
      await prefs.remove(k);
    }
    await prefs.remove(_authKey(e));
    await prefs.remove(_recoverKey(e));
  }

  /// Log in with email and password. Returns an error message, or null on success.
  /// Accounts made before passwords existed have no hash yet: the first password used is saved.
  /// Logs in with the email or the @username (online accounts) and the password.
  Future<String?> logIn(String login, String password) async {
    var email = login.trim();
    final c = cloud;
    if (isUsernameLogin(email)) {
      if (c == null) return 'Log in with your email on this phone.';
      final (found, err) = await c.emailForUsername(email, password);
      if (found == null) return err;
      email = found;
    }
    if (c != null) {
      var err = await c.signIn(_norm(email), password);
      // first login of an account made on this phone before accounts went online:
      // if the password matches the one saved here, create the online account with it
      if (err == Cloud.noAccount && _localPasswordOk(email, password)) err = await c.signUp(_norm(email), password);
      if (err != null) return err;
      await signIn(email);
      return null;
    }
    final raw = prefs.getString(_authKey(email));
    if (raw == null) {
      if (!prefs.containsKey('pp:${_norm(email)}:account')) return 'No account with this email. Create one first.';
      await _setPassword(email, password);
    } else {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      if (_hash(j['salt'] as String, password) != j['hash']) return 'Wrong password. Please try again.';
    }
    await signIn(email);
    return null;
  }

  /// "sara.khan" or "@sara.khan" (not an email address).
  static bool isUsernameLogin(String login) {
    final t = login.trim();
    return t.startsWith('@') || !t.contains('@');
  }

  bool _localPasswordOk(String email, String password) {
    final raw = prefs.getString(_authKey(email));
    if (raw == null) return false;
    final j = jsonDecode(raw) as Map<String, dynamic>;
    return _hash(j['salt'] as String, password) == j['hash'];
  }

  /// Forgot password with online accounts, step 1: emails a 6-digit code.
  Future<String?> sendResetCode(String email) async => cloud == null ? 'Not available.' : cloud!.sendResetCode(_norm(email));

  /// Step 2: the code from the email and a new password. Signs in.
  Future<String?> resetWithCode({required String email, required String code, required String newPassword}) async {
    final c = cloud;
    if (c == null) return 'Not available.';
    if (newPassword.length < 8) return 'Use at least 8 characters.';
    final err = await c.resetWithCode(_norm(email), code, newPassword);
    if (err != null) return err;
    await signIn(email);
    return null;
  }

  /// Sign in to the demo account (Sara, with Milo and Miso and realistic history).
  Future<void> startDemo() async {
    await signIn(demoEmail, name: 'Sara');
    if (!pets.hasPets) {
      for (final s in stores) {
        s.seedDemo(this);
      }
    }
  }

  Future<void> signOut() async {
    if (!isDemo) await cloud?.signOut();
    currentAccount = '';
    await prefs.remove('pp:current');
    await _attachAll();
  }

  /// Delete everything this account stored on the device (and online), then sign out.
  /// Returns an error if the online account could not be deleted (then nothing is removed).
  Future<String?> deleteAccount() async {
    if (cloud != null && !isDemo) {
      final err = await cloud!.deleteAccount();
      if (err != null) return err;
    }
    for (final s in stores) {
      await s.wipe();
    }
    await prefs.remove(_authKey(currentAccount));
    await prefs.remove(_recoverKey(currentAccount));
    await signOut();
    return null;
  }

  static String _nameFromEmail(String e) {
    final user = e.split('@').first.split(RegExp(r'[._\-+0-9]+')).where((w) => w.isNotEmpty);
    return user.map((w) => w[0].toUpperCase() + w.substring(1)).join(' ');
  }
}

/// Makes [AppServices] available to the widget tree and rebuilds dependents when any store changes.
class AppScope extends InheritedNotifier<Listenable> {
  AppScope({super.key, required this.services, required super.child}) : super(notifier: Listenable.merge([...services.stores, services.sharing, services.opening, services.chats, services.petSkipped, services.loginEnded]));
  final AppServices services;

  static AppServices of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.services;
  static AppServices read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.services;
}

extension AppScopeX on BuildContext {
  /// Use in build(): rebuilds when data changes.
  AppServices get app => AppScope.of(this);

  /// Use in callbacks (onTap etc.): no rebuild dependency.
  AppServices get appRead => AppScope.read(this);
}
