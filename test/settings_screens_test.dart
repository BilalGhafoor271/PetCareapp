import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pawpilot/core/routes.dart';
import 'package:pawpilot/core/theme/colors.dart';
import 'package:pawpilot/core/theme/theme.dart';
import 'package:pawpilot/data/app_services.dart';
import 'package:pawpilot/data/content.dart';
import 'package:pawpilot/engine/symptom_engine.dart';
import 'package:pawpilot/features/account/account_routes.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Search, notifications and the settings screens (design 09, 10, 56–63) with the demo account.
/// Set `--dart-define=OUT=<dir>` to also write a PNG of each screen (and `THEME=dark` for dark mode).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const out = String.fromEnvironment('OUT');
  const theme = String.fromEnvironment('THEME', defaultValue: 'light');

  setUpAll(() async {
    for (final (family, file) in [('Bricolage', 'assets/fonts/BricolageGrotesque.ttf'), ('Figtree', 'assets/fonts/Figtree.ttf')]) {
      final l = FontLoader(family)..addFont(rootBundle.load(file));
      await l.load();
    }
    final content = await AppContent.load();
    await SymptomEngine.load(content.raw);
    if (out.isNotEmpty) Directory(out).createSync(recursive: true);
  });

  testWidgets('settings screens follow the design and the appearance control saves the theme', (t) async {
    t.view.physicalSize = const Size(1170, 2532);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    final app = AppServices();
    await t.runAsync(() async {
      await app.init();
      await app.startDemo();
    });
    app.account.theme = theme;
    final key = GlobalKey();
    final nav = GlobalKey<NavigatorState>();

    Future<void> wait([int k = 20]) async {
      for (var i = 0; i < k; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      // let photos decode
      if (out.isNotEmpty) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
        await t.pump();
      }
    }

    Future<void> png(String name) async {
      if (out.isEmpty) return;
      await t.runAsync(() async {
        final b = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final img = await b.toImage(pixelRatio: 3);
        final data = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$out/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
      });
    }

    await t.pumpWidget(RepaintBoundary(
      key: key,
      child: AppScope(
        services: app,
        child: Builder(builder: (context) {
          final th = context.app.account.theme;
          return MaterialApp(
            navigatorKey: nav,
            debugShowCheckedModeBanner: false,
            theme: buildTheme(PPColors.light),
            darkTheme: buildTheme(PPColors.dark),
            themeMode: th == 'dark' ? ThemeMode.dark : th == 'light' ? ThemeMode.light : ThemeMode.system,
            home: const Scaffold(),
            onGenerateRoute: (s) => accountRoutes[s.name] == null ? MaterialPageRoute(builder: (_) => const Scaffold(), settings: s) : MaterialPageRoute(builder: accountRoutes[s.name]!, settings: s),
          );
        }),
      ),
    ));

    Future<void> open(String name, String route, List<String> texts, [Object? arg]) async {
      nav.currentState!.pushNamed(route, arguments: arg);
      await wait();
      await png(name);
      // the whole page (list items below the fold are only built once they are on screen)
      final s = find.byType(Scrollable).evaluate().where((e) => (e.widget as Scrollable).axisDirection == AxisDirection.down).lastOrNull;
      final extra = s == null ? 0.0 : ((s as StatefulElement).state as ScrollableState).position.maxScrollExtent;
      if (extra > 0) {
        t.view.physicalSize = Size(1170, 2532 + extra * 3 + 30);
        await wait(8);
        if (extra > 40) await png('${name}_full');
      }
      for (final s in texts) {
        expect(find.textContaining(s, findRichText: true), findsWidgets, reason: '$name shows "$s"');
      }
      t.view.physicalSize = const Size(1170, 2532);
      await wait(4);
      if (name != '56_settings') {
        nav.currentState!.pop();
        await wait(6);
      }
    }

    await open('09_search', Routes.search, ['Pets, guides, symptoms…', 'Cancel', 'PETS', 'Milo', 'JUMP TO', 'Symptom check', "Where's the problem?", 'Emergency (SOS)', 'RECENT', 'Search works offline, on this phone.']);
    await open('10_inbox', Routes.inbox, ['Notifications', 'new', 'Notification settings']);
    await open('57_family', Routes.family, ['Family and helpers', 'Sara (you)', 'Owner', 'Ali Khan', 'logs this month', 'Add a person']);
    await open('58_notifs', Routes.notifications, ['Choose what Petlee reminds you about.', 'Medicines and vaccines', 'Meals, walks and water', 'Lost pets near you', 'Messages', 'Check-in time', '7:00 PM', 'Quiet hours']);
    await open('59_aiSettings', Routes.aiSettings, ['Runs on your phone', 'AI memory', 'What it remembers', 'facts', 'Clear AI history']);
    await open('60_region', Routes.region, ['Weight unit', 'Kilograms (kg)', 'Region sets your currency', 'United States', 'USD · \$ · miles', 'GB']);
    await open('61_privacy', Routes.privacy, ['Your data lives on this phone.', 'Pets and profiles', '2 pets', 'Health logs', 'Money', 'Photos and documents', 'Export my data', 'Delete account and all data']);
    await open('62_terms', Routes.legal, ['Terms of use', 'Last updated Nov 30, 2026', 'It does not diagnose.'], 'terms');
    await open('63_privacyNotice', Routes.legal, ['Privacy notice', 'on this phone only', 'Nothing is sold or shared.'], 'privacy');
    await open('56_settings', Routes.settings, ['Settings', 'Sara', 'sara@example.com', 'YOUR PETS', 'Edit photo', 'Edit details', 'Allergic to chicken', 'Add another pet', 'APPEARANCE', 'Match phone', 'APP', 'Ali and Mom help with check-ins', 'check-in at 7:00 PM', 'Runs on this phone · memory on', 'United States · kg', 'QR tags', 'Milo and Miso', 'Privacy notice', 'Log out', 'made for Milo, Miso and friends']);

    // Appearance: Light / Dark / Match phone change and save the theme.
    for (final (label, value) in [('Dark', 'dark'), ('Match phone', 'system'), ('Light', 'light')]) {
      await t.ensureVisible(find.text(label));
      await t.tap(find.text(label));
      await wait(4);
      expect(app.account.theme, value);
      expect(app.prefs.getString('pp:${app.currentAccount}:account'), contains('"theme":"$value"'));
    }
    expect(t.takeException(), isNull);
  });
}
