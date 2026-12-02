import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../engine/symptom_engine.dart';
import '../features/ai/ai_store.dart';
import '../features/community/community_store.dart';
import '../features/health/health_store.dart';
import '../features/money/money_store.dart';
import 'account_store.dart';
import 'content.dart';
import 'pets_store.dart';
import 'repo.dart';

/// Holds every data store and the signed-in account. Get it in widgets with `context.app`
/// (rebuilds when any store changes) or `context.appRead` (no rebuild, for callbacks).
class AppServices {
  final account = AccountStore();
  final pets = PetsStore();
  final health = HealthStore();
  final money = MoneyStore();
  final community = CommunityStore();
  final ai = AiStore();

  /// Order matters for seeding: account and pets first.
  List<Repo> get stores => [account, pets, health, money, community, ai];

  late final SharedPreferences prefs;
  String currentAccount = '';

  bool get signedIn => currentAccount.isNotEmpty;
  bool get onboarded => signedIn && pets.hasPets;
  Region get region => AppContent.instance.region(account.region);
  String get currency => region.currency;
  SymptomEngine get engine => SymptomEngine.instance;
  AppContent get content => AppContent.instance;

  Future<void> init() async {
    prefs = await SharedPreferences.getInstance();
    currentAccount = prefs.getString('pp:current') ?? '';
    await _attachAll();
  }

  Future<void> _attachAll() async {
    for (final s in stores) {
      await s.attach(prefs, currentAccount.isEmpty ? 'guest' : currentAccount);
    }
  }

  /// Sign in (email code verified, Apple or Google). Creates the account on first sign-in.
  Future<void> signIn(String email, {String? name}) async {
    currentAccount = email.trim().toLowerCase();
    await prefs.setString('pp:current', currentAccount);
    await _attachAll();
    if (account.email.isEmpty) {
      account.set((a) {
        a.email = currentAccount;
        a.name = name ?? _nameFromEmail(currentAccount);
        a.createdAt = DateTime.now();
      });
    }
  }

  /// Sign in to the demo account (Sara, with Milo and Miso and realistic history).
  Future<void> startDemo() async {
    await signIn('sara@example.com', name: 'Sara');
    if (!pets.hasPets) {
      for (final s in stores) {
        s.seedDemo(this);
      }
    }
  }

  Future<void> signOut() async {
    currentAccount = '';
    await prefs.remove('pp:current');
    await _attachAll();
  }

  /// Delete everything this account stored on the device, then sign out.
  Future<void> deleteAccount() async {
    for (final s in stores) {
      await s.wipe();
    }
    await signOut();
  }

  static String _nameFromEmail(String e) {
    final user = e.split('@').first.split(RegExp(r'[._\-+0-9]+')).where((w) => w.isNotEmpty);
    return user.map((w) => w[0].toUpperCase() + w.substring(1)).join(' ');
  }
}

/// Makes [AppServices] available to the widget tree and rebuilds dependents when any store changes.
class AppScope extends InheritedNotifier<Listenable> {
  AppScope({super.key, required this.services, required super.child}) : super(notifier: Listenable.merge(services.stores));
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
