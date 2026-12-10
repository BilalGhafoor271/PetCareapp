@Tags(['screenshots'])
@Skip('Writes PNGs: flutter test test/design_screens_test.dart --run-skipped --dart-define=OUT=<dir> [--dart-define=THEME=dark]')
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pawpilot/app.dart';
import 'package:pawpilot/core/routes.dart';
import 'package:pawpilot/data/app_services.dart';
import 'package:pawpilot/data/content.dart';
import 'package:pawpilot/engine/symptom_engine.dart';
import 'package:pawpilot/shell/main_shell.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Every screen of the app with the demo account, for the design team.
/// Each screen: NN_name.png (iPhone screen, 1170×2532) and, when it scrolls, NN_name_full.png (whole page).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const out = String.fromEnvironment('OUT', defaultValue: 'build/design_screens');
  const theme = String.fromEnvironment('THEME', defaultValue: 'light');
  const phone = Size(1170, 2532);

  setUpAll(() async {
    for (final (family, file) in [('Bricolage', 'assets/fonts/BricolageGrotesque.ttf'), ('Figtree', 'assets/fonts/Figtree.ttf')]) {
      final l = FontLoader(family)..addFont(rootBundle.load(file));
      await l.load();
    }
    final content = await AppContent.load();
    await SymptomEngine.load(content.raw);
    Directory(out).createSync(recursive: true);
  });

  testWidgets('design screens', (t) async {
    t.view.physicalSize = phone;
    t.view.devicePixelRatio = 3;
    SharedPreferences.setMockInitialValues({});
    final app = AppServices();
    await app.init();
    app.account.theme = theme;
    // the demo account starts on 'system', so set the phone itself to the wanted mode too
    t.platformDispatcher.platformBrightnessTestValue = theme == 'dark' ? Brightness.dark : Brightness.light;
    addTearDown(t.platformDispatcher.clearPlatformBrightnessTestValue);
    final key = GlobalKey();
    var n = 0;
    final index = StringBuffer();

    Future<void> wait([int k = 25]) async {
      for (var i = 0; i < k; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> png(String file) => t.runAsync(() async {
          final b = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final img = await b.toImage(pixelRatio: 3);
          final data = await img.toByteData(format: ui.ImageByteFormat.png);
          File('$out/$file.png').writeAsBytesSync(data!.buffer.asUint8List());
        });

    // The page's own scroll: the biggest downward scrollable on screen.
    ScrollableState? page() {
      ScrollableState? best;
      var area = 0.0;
      for (final e in find.byType(Scrollable).evaluate()) {
        final box = e.renderObject as RenderBox?;
        if (box == null || !box.hasSize || (e.widget as Scrollable).axisDirection != AxisDirection.down) continue;
        final a = box.size.width * box.size.height;
        if (a > area) {
          area = a;
          best = (e as StatefulElement).state as ScrollableState;
        }
      }
      return best;
    }

    Future<void> shot(String name, String what) async {
      await wait();
      n++;
      final file = '${n.toString().padLeft(2, '0')}_$name';
      await png(file);
      index.writeln('$file.png  —  $what');
      // whole page: make the phone as tall as the content, shoot, put it back
      final s = page();
      final extra = s == null ? 0.0 : s.position.maxScrollExtent;
      if (extra > 40 && extra.isFinite) {
        t.view.physicalSize = Size(phone.width, phone.height + (extra * 3).clamp(0, 30000));
        await wait(12);
        await png('${file}_full');
        t.view.physicalSize = phone;
        await wait(8);
      }
    }

    Future<void> tapText(String text) async {
      final f = find.text(text);
      if (f.evaluate().isEmpty) return;
      await t.tap(f.first, warnIfMissed: false);
      await wait(10);
    }

    await t.pumpWidget(RepaintBoundary(key: key, child: PetleeApp(services: app)));
    var nav = t.state<NavigatorState>(find.byType(Navigator).first);

    Future<void> push(String name, String what, String route, [Object? arg]) async {
      nav.pushNamed(route, arguments: arg);
      await shot(name, what);
      nav.popUntil((r) => r.isFirst);
      await wait(6);
    }

    // ---- signed out
    await shot('login', 'Sign in');
    await push('signup', 'Create account', Routes.signUp);
    await push('forgot_password', 'Forgot password', Routes.forgotPassword);

    // ---- demo account
    await t.runAsync(() => app.startDemo());
    await t.pump();
    await wait();
    nav = t.state<NavigatorState>(find.byType(Navigator).first);
    void go(AppTab tab) => ShellScope.of(t.element(find.byType(IndexedStack).first))?.goTo(tab);
    final pet = app.pets.active!.id;
    final dynamic c = app.community, h = app.health, m = app.money;

    // onboarding / pet
    await push('pet_basics_new', 'Add a pet: basics', Routes.petBasics);
    await push('pet_basics_edit', 'Edit pet basics', Routes.petBasics, pet);
    await push('avatar_studio', 'Avatar studio', Routes.studio, pet);
    await push('avatar_reveal', 'Avatar reveal', Routes.reveal, pet);

    // home
    go(AppTab.home);
    await shot('home', 'Home tab');
    await push('search', 'Search', Routes.search);
    await push('inbox', 'Inbox / notifications', Routes.inbox);

    // health
    go(AppTab.health);
    await shot('health', 'Health tab');
    await push('health_log', 'Daily check-in history', Routes.healthLog);
    await push('care_tasks', 'Edit daily care checklist', Routes.careTasks);
    await push('weight', 'Weight', Routes.weight);
    await push('medicine', 'Medicine details', Routes.medicine, h.medicinesFor(pet).first.id);
    await push('medicine_add', 'Add medicine', Routes.medicine);
    await push('vaccine', 'Vaccine details', Routes.vaccine, h.vaccinesFor(pet).first.id);
    await push('vaccine_add', 'Add vaccine', Routes.vaccine);
    if ((h.documentsFor(pet) as List).isNotEmpty) await push('document', 'Health document', Routes.document, h.documentsFor(pet).first.id);
    await push('document_add', 'Add document', Routes.document);
    await push('reminders', 'Reminders', Routes.reminders);
    await push('reminder', 'Reminder details', Routes.reminder, h.remindersFor(pet).first.id);

    // money
    go(AppTab.money);
    await shot('money', 'Money tab');
    await push('expense', 'Expense details', Routes.expense, m.expenses.first.id);
    await push('expense_add', 'Add expense', Routes.expense);
    await push('emergency_fund', 'Emergency fund', Routes.fund);
    await push('budget', 'Budget', Routes.budget);
    nav.pushNamed(Routes.bill);
    await shot('bill_explainer', 'Explain a bill: start');
    await tapText('See an example first');
    await shot('bill_explained', 'Explain a bill: result (example bill)');
    nav.popUntil((r) => r.isFirst);
    await wait(6);

    // community
    go(AppTab.community);
    await shot('community', 'Community tab: feed');
    await tapText('Lost and found');
    await shot('community_lost', 'Community tab: lost and found');
    await tapText('Adopt');
    await shot('community_adopt', 'Community tab: adopt');
    await tapText('Breeding');
    await shot('community_breeding', 'Community tab: breeding');
    await push('room', 'Chat room', Routes.room, c.rooms.first.id);
    await push('new_post', 'New post', Routes.newPost, c.rooms.first.id);
    await push('lost_detail', 'Lost pet details', Routes.lostDetail, c.openLost().first.id);
    await push('report_lost', 'Report a lost pet', Routes.reportLost, 'lost');
    await push('report_found', 'Report a found pet', Routes.reportLost, 'found');
    await push('adopt_detail', 'Adoption listing', Routes.adoptDetail, c.adopt.first.id);
    await push('breed_detail', 'Breeding listing', Routes.breedDetail, c.breeding.first.id);
    await push('messages', 'Messages', Routes.messages);
    await push('message_thread', 'Message thread', Routes.thread, c.sortedThreads.first.id);
    await push('qr_tag', 'Lost-pet QR tag', Routes.tag, pet);
    await push('qr_tag_finder', 'What a finder sees', Routes.tagFinder, pet);

    // AI
    go(AppTab.ai);
    await shot('ai', 'AI tab');
    await push('ai_chat', 'AI chat', Routes.chat, 'my dog is vomiting');
    await push('symptom_check', 'Symptom check', Routes.symptomCheck, const ['Vomiting']);
    await push('triage_result', 'Symptom check result', Routes.triage, app.ai.history(pet).first.id);
    await push('condition', 'Condition details', Routes.condition, 'fleas');
    await push('body_map', 'Body map', Routes.bodyMap);
    await push('food_check', 'Food check', Routes.food);
    await push('first_aid', 'First aid', Routes.firstAid);
    await push('first_aid_guide', 'First aid guide', Routes.guide, 'poison');
    await push('sos', 'SOS', Routes.sos);
    await push('ai_history', 'AI check history', Routes.aiHistory);

    // settings
    go(AppTab.home);
    await push('settings', 'Settings', Routes.settings);
    await push('settings_family', 'Family sharing', Routes.family);
    await push('settings_notifications', 'Notifications', Routes.notifications);
    await push('settings_ai', 'AI settings', Routes.aiSettings);
    await push('settings_region', 'Region', Routes.region);
    await push('settings_privacy', 'Privacy & data', Routes.privacy);
    await push('legal_terms', 'Terms', Routes.legal, 'terms');
    await push('legal_privacy', 'Privacy policy', Routes.legal, 'privacy');

    File('$out/INDEX.txt').writeAsStringSync('Petlee app screens ($theme mode), demo data. iPhone size 1170×2532.\n'
        '_full = the whole scrolling page in one image.\n\n$index');
    await t.pump(const Duration(seconds: 30));
  });
}
