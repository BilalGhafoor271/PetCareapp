// Films the app for the walkthrough video (demo data, nothing online). Not a check: it walks through the
// scenes and prints "[film] SCENE <name>" when each one starts, so the screen recording can be cut.

import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:pawpilot/app.dart';
import 'package:pawpilot/core/avatar/avatar_catalog.dart';
import 'package:pawpilot/core/routes.dart';
import 'package:pawpilot/core/widgets/widgets.dart';
import 'package:pawpilot/data/app_services.dart';
import 'package:pawpilot/data/cloud.dart';
import 'package:pawpilot/data/content.dart';
import 'package:pawpilot/data/sharing.dart';
import 'package:pawpilot/services/reminder_alerts.dart';
import 'package:pawpilot/shell/main_shell.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ignore: avoid_print
void say(String s) => print('[film] $s');

/// Family and carers as they look once someone helps (no server).
class StoryShares implements SharingApi {
  @override
  String? get myId => 'me';
  @override
  Future<Map<String, dynamic>> myShares() async => {
    'given': [
      {'id': 's1', 'owner_id': 'me', 'owner_name': 'Sara', 'email': 'ali@example.com', 'carer_id': 'c1', 'carer_name': 'Ali Khan', 'pet_ids': null, 'status': 'accepted'},
      {'id': 's2', 'owner_id': 'me', 'owner_name': 'Sara', 'email': 'hira@example.com', 'carer_id': 'c2', 'carer_name': 'Hira (pet sitter)', 'pet_ids': ['p_milo'], 'status': 'accepted'},
    ],
    'received': [],
  };
  @override
  Future<Share> invite(String email, List<String>? petIds) => throw UnimplementedError();
  @override
  Future<void> answer(String id, bool accept) async {}
  @override
  Future<void> remove(String id) async {}
  @override
  Future<Share> changePets(String id, List<String>? petIds) => throw UnimplementedError();
  @override
  Future<List<Map<String, dynamic>>> sharedPets() async => const [];
  @override
  Future<void> publish(List<Map<String, dynamic>> rows) async {}
  @override
  Future<void> unpublish(List<String> keep) async {}
  @override
  Future<List<Map<String, dynamic>>> openActions({required bool owner}) async => const [];
  @override
  Future<void> addActions(List<Map<String, dynamic>> rows) async {}
  @override
  Future<void> markApplied(List<String> ids) async {}
  @override
  Future<void> uploadPhoto(String petId, Uint8List bytes) async {}
  @override
  Future<Uint8List> downloadPhoto(String ownerId, String petId) async => Uint8List(0);
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('walkthrough', (t) async {
    // no location prompt in the film: answer the app's location channel with "unknown"
    binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('petlee/walk'), (call) async => null);
    await AppContent.load();
    SharedPreferences.setMockInitialValues({'pp:exactAlarmsAsked': true});
    final app = AppServices(cloud: await Cloud.start()); // online only for the public avatar downloads
    await app.init();
    await app.startDemo();
    await app.sharing.attach(app.prefs, app.currentAccount, StoryShares(), app.pets, app.health);
    await app.sharing.refresh();
    await t.pumpWidget(PetleeApp(services: app));

    Future<void> hold(double s) => Future<void>.delayed(Duration(milliseconds: (s * 1000).round()));
    NavigatorState nav() => petleeNavigator.currentState!;
    void tab(AppTab x) => t.widget<ShellScope>(find.byType(ShellScope)).goTo(x);
    // no simulated touches (the test binding would draw them): scroll and press in code
    ScrollPosition? page() {
      ScrollPosition? best;
      for (final e in find.byType(Scrollable).hitTestable().evaluate()) {
        final st = (e as StatefulElement).state as ScrollableState;
        final p = st.position;
        if (axisDirectionToAxis(st.axisDirection) != Axis.vertical || !p.hasContentDimensions) continue;
        if (best == null || p.maxScrollExtent > best.maxScrollExtent) best = p;
      }
      return best;
    }

    Future<void> scrollTo(double Function(ScrollPosition) to, double seconds) async {
      final p = page();
      if (p == null) return;
      await p.animateTo(to(p).clamp(p.minScrollExtent, p.maxScrollExtent), duration: Duration(milliseconds: (seconds * 1000).round()), curve: Curves.easeInOut);
    }

    Future<void> scroll(double dy, double seconds) => scrollTo((p) => p.pixels + dy, seconds);

    Future<void> tapText(String s) async {
      final f = find.ancestor(of: find.text(s).hitTestable(), matching: find.byType(PPTap));
      if (f.evaluate().isEmpty) return;
      t.widget<PPTap>(f.first).onTap?.call();
    }

    app.pets.select('p_milo');
    // today starts fresh, so the film shows care being logged
    for (final e in app.health.eventsOn('p_milo', DateTime.now())) {
      app.health.removeEvent(e.id);
    }
    Future<void> back() async {
      if (nav().canPop()) nav().pop();
      await hold(.5);
    }

    // every avatar on the phone first (so the pets show them), then the walking companion on
    final lib = StickerLibrary.instance;
    unawaited(lib.refresh());
    for (var i = 0; i < 90 && !lib.ready; i++) {
      await hold(1);
    }
    say('avatars ready=${lib.ready} ${lib.downloaded}');
    app.account.set((a) => a.companion = true);
    await hold(2); // settle
    say('START');

    say('SCENE home');
    await hold(3);
    await scroll(450, 2.6);
    await hold(2.2);
    await scroll(450, 2.2);
    await hold(2.0);
    await scrollTo((p) => 0, 1.6);
    await hold(1.0);

    say('SCENE avatar');
    nav().pushNamed(Routes.studio, arguments: 'p_milo');
    await hold(2.8);
    await scroll(380, 1.8);
    await hold(1.8);
    if (nav().canPop()) nav().pop();
    await hold(.5);
    say('SCENE companion');
    nav().pushNamed(Routes.companion);
    await hold(3.6);
    if (nav().canPop()) nav().pop();
    await hold(.4);
    say('SCENE walk');
    await hold(4.5); // the companion walking around Home

    say('SCENE care');
    tab(AppTab.health);
    await hold(2.4);
    await tapText('Fed');
    await hold(1.4);
    await tapText('Walk');
    await hold(1.4);
    await tapText('Water');
    await hold(2.0);
    await scroll(520, 2.6);
    await hold(2.6);
    await scrollTo((p) => 0, 1.4);
    await hold(.8);

    say('SCENE medicine');
    final meds = app.health.medicinesFor('p_milo');
    if (meds.isNotEmpty) {
      nav().pushNamed(Routes.medicine, arguments: meds.first.id);
      await hold(3.0);
      await scroll(420, 2.4);
      await hold(2.2);
      await back();
    }
    say('SCENE reminders');
    nav().pushNamed(Routes.reminders);
    await hold(2.6);
    await scroll(320, 2.0);
    await hold(2.4);
    await back();

    say('SCENE weight');
    nav().pushNamed(Routes.weight);
    await hold(4.5);
    await back();

    say('SCENE chat');
    tab(AppTab.ai);
    await hold(3.0);
    nav().pushNamed(Routes.chat);
    await hold(2.4);
    await scrollTo((p) => p.maxScrollExtent, 3.4);
    await hold(2.6);
    await back();

    say('SCENE firstaid');
    nav().pushNamed(Routes.firstAid);
    await hold(2.6);
    await scroll(500, 2.4);
    await hold(2.0);
    await back();

    say('SCENE money');
    tab(AppTab.money);
    await hold(3.0);
    await scroll(480, 2.4);
    await hold(2.2);
    await scrollTo((p) => 0, 1.4);
    await hold(.6);

    say('SCENE bill');
    nav().pushNamed(Routes.bill);
    await hold(1.4);
    await tapText('See an example first');
    await hold(2.6);
    await scroll(600, 2.6);
    await hold(2.0);
    await scroll(700, 2.6);
    await hold(2.0);
    await back();

    say('SCENE tag');
    tab(AppTab.home);
    await hold(.4);
    nav().pushNamed(Routes.tag, arguments: 'p_milo');
    await hold(3.0);
    await scroll(400, 2.0);
    await hold(2.2);
    await back();

    say('SCENE community');
    tab(AppTab.community);
    await hold(1.6);
    await tapText('Lost and found');
    await hold(2.6);
    await scroll(500, 2.6);
    await hold(2.6);
    await scrollTo((p) => 0, 1.4);
    await hold(.6);

    say('SCENE family');
    tab(AppTab.home);
    nav().pushNamed(Routes.family);
    await hold(5.0);
    nav().popUntil((r) => r.isFirst);
    await hold(.6);

    say('SCENE outro');
    await hold(4);
    say('END');
  }, timeout: const Timeout(Duration(minutes: 8)));
}
