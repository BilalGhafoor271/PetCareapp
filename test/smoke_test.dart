import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pawpilot/app.dart';
import 'package:pawpilot/core/routes.dart';
import 'package:pawpilot/data/app_services.dart';
import 'package:pawpilot/data/content.dart';
import 'package:pawpilot/shell/main_shell.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Opens every tab and every screen with the demo account (phone size, light and dark)
/// and fails on any exception or layout overflow.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppServices app;

  setUpAll(() async {
    await AppContent.load();
  });

  Future<void> boot(WidgetTester t, {bool dark = false}) async {
    t.view.physicalSize = const Size(1170, 2532); // 390 x 844 pt
    t.view.devicePixelRatio = 3;
    SharedPreferences.setMockInitialValues({});
    app = AppServices();
    await app.init();
    await app.startDemo();
    app.account.theme = dark ? 'dark' : 'light';
    await t.pumpWidget(PetleeApp(services: app));
    await t.pump(const Duration(seconds: 2));
  }

  Map<String, Object?> routeArgs() {
    final pet = app.pets.active?.id ?? 'no-pet';
    T? first<T>(T Function() f) {
      try {
        return f();
      } catch (_) {
        return null;
      }
    }

    final dynamic c = app.community, h = app.health, m = app.money;
    return {
      Routes.petBasics: pet,
      Routes.studio: pet,
      Routes.reveal: pet,
      Routes.legal: 'privacy',
      Routes.medicine: first(() => h.medicinesFor(pet).first.id),
      Routes.vaccine: first(() => h.vaccinesFor(pet).first.id),
      Routes.document: first(() => h.documentsFor(pet).first.id),
      Routes.reminder: first(() => h.upcoming(pet).first.id),
      Routes.expense: first(() => m.expenses.first.id),
      Routes.conversation: 'chat-id',
      Routes.communityHome: 'community-id',
      Routes.communityMembers: 'community-id',
      Routes.communityAdd: 'community-id',
      Routes.communitySettings: 'community-id',
      Routes.lostDetail: first(() => c.openLost().first.id),
      Routes.reportLost: 'lost',
      Routes.adoptDetail: first(() => c.adopt.first.id),
      Routes.breedDetail: first(() => c.breeding.first.id),
      Routes.thread: first(() => c.sortedThreads.first.id),


      Routes.tag: pet,
      Routes.tagFinder: pet,
      Routes.triage: first(() => app.ai.history(pet).first.id),
      Routes.guide: first(() => app.content.guides.first['id']),
      Routes.chat: 'my dog is vomiting',
    };
  }

  Future<List<String>> visitAll(WidgetTester t) async {
    final problems = <String>[];
    // Removed features must not show up anywhere: vets, sitters, Plus and payments.
    final vetWord = RegExp(r'\bvets?\b|veterinar|clinic|sitters?\b|Petlee Plus|payments?\b|photo check|care plan|AI ·|· AI\b|AI check|AI guidance|Family sharing|Invite someone|Demo:|Usage stats|Tips and offers', caseSensitive: false);
    void noVet(String where) {
      for (final e in find.byType(RichText).evaluate()) {
        final txt = (e.widget as RichText).text.toPlainText();
        // The bill explainer may say "clinic" (bills come from clinics); everything else still may not.
        final allowed = where.startsWith(Routes.bill) && !vetWord.hasMatch(txt.replaceAll(RegExp('clinic', caseSensitive: false), ''));
        if (vetWord.hasMatch(txt) && !allowed) problems.add('$where shows removed-feature text: "$txt"');
      }
      for (final e in find.byType(EditableText).evaluate()) {
        final hint = (e.widget as EditableText).controller.text;
        if (vetWord.hasMatch(hint)) problems.add('$where field has vet text: "$hint"');
      }
    }

    void check(String where) {
      noVet(where);
      final e = t.takeException();
      final sub = RegExp(r'overflowed by ([0-9.]+) pixels').firstMatch(e?.toString() ?? '');
      if (sub != null && double.parse(sub.group(1)!) < 1) return; // sub-pixel rounding, invisible
      if (e != null) {
        final txt = e is FlutterError ? e.toStringDeep() : e.toString();
        final where2 = RegExp(r'file:///[^\s]+lib/[^\s]+').firstMatch(txt)?.group(0) ?? '';
        problems.add('$where: ${txt.split('\n').where((l) => l.trim().isNotEmpty).take(4).join(' | ')} $where2');
      }
    }

    final nav = t.state<NavigatorState>(find.byType(Navigator).first);
    for (final tab in AppTab.values) {
      ShellScope.of(t.element(find.byType(IndexedStack).first))?.goTo(tab);
      await t.pump(const Duration(seconds: 1));
      check('tab ${tab.name}');
      // scroll to the bottom of the tab
      final scrollables = find.byType(Scrollable);
      if (scrollables.evaluate().isNotEmpty) {
        await t.drag(scrollables.first, const Offset(0, -4000), warnIfMissed: false);
        await t.pump(const Duration(milliseconds: 600));
        check('tab ${tab.name} scrolled');
      }
    }

    final args = routeArgs();
    for (final name in PetleeApp.routes.keys) {
      if (name == Routes.login) continue;
      nav.pushNamed(name, arguments: args[name]);
      for (var i = 0; i < 9; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      check(name);
      final s = find.byType(Scrollable);
      if (s.evaluate().isNotEmpty) {
        await t.drag(s.last, const Offset(0, -3000), warnIfMissed: false);
        await t.pump(const Duration(milliseconds: 400));
        check('$name scrolled');
      }
      nav.popUntil((r) => r.isFirst);
      await t.pump(const Duration(milliseconds: 600));
      check('$name pop');
    }
    return problems;
  }

  testWidgets('every tab and screen renders (light)', (t) async {
    await boot(t);
    final p = await visitAll(t);
    await t.pump(const Duration(seconds: 30)); // let demo timers finish
    expect(p, isEmpty, reason: p.join('\n'));
  });

  testWidgets('every tab and screen renders (dark)', (t) async {
    await boot(t, dark: true);
    final p = await visitAll(t);
    await t.pump(const Duration(seconds: 30));
    expect(p, isEmpty, reason: p.join('\n'));
  });

  testWidgets('an admin without a pet: every tab and screen renders', (t) async {
    t.view.physicalSize = const Size(1170, 2532);
    t.view.devicePixelRatio = 3;
    SharedPreferences.setMockInitialValues({});
    app = AppServices();
    await app.init();
    await app.startDemo();
    for (final p in [...app.pets.pets]) {
      app.pets.remove(p.id);
    }
    app.chats.isAdmin = true;
    await t.pumpWidget(PetleeApp(services: app));
    await t.pump(const Duration(seconds: 2));
    expect(find.text('Skip for now'), findsOneWidget, reason: 'admins may skip adding a pet');
    await t.tap(find.text('Skip for now'));
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(MainShell), findsOneWidget);
    // Settings (and Log out) can be reached without a pet
    expect(find.bySemanticsLabel('Settings'), findsWidgets);
    await t.tap(find.text('Settings').last);
    await t.pump(const Duration(seconds: 1));
    await t.scrollUntilVisible(find.text('Log out'), 300, scrollable: find.byType(Scrollable).last);
    expect(find.text('Log out'), findsOneWidget, reason: 'an admin without a pet can log out');
    Navigator.of(t.element(find.text('Log out'))).pop();
    await t.pump(const Duration(seconds: 1));
    final p = await visitAll(t);
    await t.pump(const Duration(seconds: 30));
    expect(p, isEmpty, reason: p.join('\n'));
  });

  testWidgets('people who are not admins must add a pet first', (t) async {
    t.view.physicalSize = const Size(1170, 2532);
    t.view.devicePixelRatio = 3;
    SharedPreferences.setMockInitialValues({});
    app = AppServices();
    await app.init();
    await app.startDemo();
    for (final p in [...app.pets.pets]) {
      app.pets.remove(p.id);
    }
    await t.pumpWidget(PetleeApp(services: app));
    await t.pump(const Duration(seconds: 2));
    expect(find.text('Skip for now'), findsNothing);
    expect(find.byType(MainShell), findsNothing);
    await t.pump(const Duration(seconds: 30));
  });

  testWidgets('login screen renders signed out', (t) async {
    t.view.physicalSize = const Size(1170, 2532);
    t.view.devicePixelRatio = 3;
    SharedPreferences.setMockInitialValues({});
    app = AppServices();
    await app.init();
    await t.pumpWidget(PetleeApp(services: app));
    await t.pump(const Duration(seconds: 2));
    expect(t.takeException(), isNull);
  });
}
