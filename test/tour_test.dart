@Tags(['screenshots'])
library;

import 'dart:convert';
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

/// Screens for the app walkthrough video, in story order, with the demo account.
///   flutter test test/tour_test.dart --run-skipped --dart-define=OUT=/path/to/dir
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const out = String.fromEnvironment('OUT', defaultValue: 'build/tour');

  setUpAll(() async {
    for (final (family, file) in [('Bricolage', 'assets/fonts/BricolageGrotesque.ttf'), ('Figtree', 'assets/fonts/Figtree.ttf')]) {
      final l = FontLoader(family)..addFont(rootBundle.load(file));
      await l.load();
    }
    final content = await AppContent.load();
    await SymptomEngine.load(content.raw);
    Directory(out).createSync(recursive: true);
  });

  testWidgets('tour', (t) async {
    t.view.physicalSize = const Size(1170, 2532);
    t.view.devicePixelRatio = 3;
    SharedPreferences.setMockInitialValues({});
    final app = AppServices();
    await app.init();
    final key = GlobalKey();

    Future<void> wait([int n = 25]) async {
      for (var i = 0; i < n; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    // Where to point the camera in the demo video: the area around these texts ("~" = contains).
    const focus = <String, List<String>>{
      '02_home': ['~Good ', '~done today'],
      '04_health': ['How is Milo today?', 'Unwell'],
      '04_health_b': ['Daily routine', 'Fresh water'],
      '04_health_c': ['Medicines', 'Heartworm chew'],
      '07_money': ['~You spent', '~Last month'],
      '07_money_b': ['Emergency savings', '~Goal'],
      '08_bill': ['What did I pay for?', 'Upload bill'],
      '08_bill_b': ['~Riverside', 'The lines add up to the total.'],
      '08_bill_c': ['Blood count and blood chemistry', '~Two blood tests together'],
      '08_bill_d': ['Anti-sickness medicine', '~Stops vomiting'],
      '15_chat': ['~Sounds most like', 'Full check'],
      '17_triage': ['HOW URGENT', '~Treat at home and watch'],
      '10_lost': ['~Ginger tabby', 'Message Ayesha'],
      '12_breeding': ['Find a partner for Milo', '~can\'t be listed'],
      '14_ai': ['Start symptom check', 'Food check'],
      '19_food': ['Chocolate', '~Grapes'],
    };
    final rects = <String, List<double>>{};

    Future<void> shot(String name) async {
      await wait();
      final want = focus[name];
      if (want != null) {
        Rect? r;
        for (final w in want) {
          final f = w.startsWith('~') ? find.textContaining(w.substring(1)) : find.text(w);
          if (f.evaluate().isEmpty) continue;
          final b = t.getRect(f.first);
          r = r == null ? b : r.expandToInclude(b);
        }
        if (r != null) rects[name] = [r.left * 3, r.top * 3, r.right * 3, r.bottom * 3];
      }
      await t.runAsync(() async {
        final b = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final img = await b.toImage(pixelRatio: 3);
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$out/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }

    Future<void> scroll(double dy) async {
      final s = find.byType(Scrollable);
      if (s.evaluate().isEmpty) return;
      // the biggest scrollable on screen is the page
      Element? best;
      var area = 0.0;
      for (final e in s.evaluate()) {
        final box = e.renderObject as RenderBox?;
        if (box == null || !box.hasSize) continue;
        final a = box.size.width * box.size.height;
        if (a > area && (e.widget as Scrollable).axisDirection == AxisDirection.down) {
          area = a;
          best = e;
        }
      }
      if (best == null) return;
      final pos = (best as StatefulElement).state as ScrollableState;
      pos.position.jumpTo((pos.position.pixels + dy).clamp(0, pos.position.maxScrollExtent));
      await t.pump();
    }

    Future<void> tapText(String text) async {
      final f = find.text(text);
      if (f.evaluate().isEmpty) return;
      await t.tap(f.first, warnIfMissed: false);
      await wait(10);
    }

    await t.pumpWidget(RepaintBoundary(key: key, child: PetleeApp(services: app)));
    await shot('01_login');
    await t.runAsync(() => app.startDemo());
    await t.pump();
    final nav = t.state<NavigatorState>(find.byType(Navigator).first);
    void go(AppTab tab) => ShellScope.of(t.element(find.byType(IndexedStack).first))?.goTo(tab);
    final pet = app.pets.active!.id;
    final dynamic c = app.community, h = app.health;

    Future<void> page(String name, String route, [Object? arg, List<double> scrolls = const []]) async {
      nav.pushNamed(route, arguments: arg);
      await shot(name);
      for (final (i, dy) in scrolls.indexed) {
        await scroll(dy);
        await shot('${name}_${String.fromCharCode(98 + i)}');
      }
      nav.popUntil((r) => r.isFirst);
      await wait(6);
    }

    // home
    go(AppTab.home);
    await shot('02_home');
    await scroll(700);
    await shot('02_home_b');
    await scroll(-5000);
    await page('03_studio', Routes.studio, pet);

    // health
    go(AppTab.health);
    await shot('04_health');
    await scroll(750);
    await shot('04_health_b');
    await scroll(800);
    await shot('04_health_c');
    await scroll(-5000);
    await page('05_medicine', Routes.medicine, h.medicinesFor(pet).first.id);
    await page('06_weight', Routes.weight);

    // money
    go(AppTab.money);
    await shot('07_money');
    await scroll(700);
    await shot('07_money_b');
    await scroll(-5000);
    nav.pushNamed(Routes.bill);
    await shot('08_bill');
    await tapText('See an example');
    await shot('08_bill_b');
    await scroll(650);
    await shot('08_bill_c');
    await scroll(900);
    await shot('08_bill_d');
    nav.popUntil((r) => r.isFirst);
    await wait(6);

    // community
    go(AppTab.community);
    await shot('09_community');
    await page('10_lost', Routes.lostDetail, c.openLost().first.id);
    go(AppTab.community);
    await tapText('Adopt');
    await shot('11_adopt');
    await tapText('Breeding');
    await shot('12_breeding');
    await page('12_breed_detail', Routes.breedDetail, c.breeding.first.id);
    await tapText('Lost and found');
    await page('13_tag', Routes.tag, pet);

    // AI
    go(AppTab.ai);
    await shot('14_ai');
    await page('15_chat', Routes.chat, 'my dog is vomiting');
    await page('16_symptoms', Routes.symptomCheck, const ['Vomiting']);
    await page('17_triage', Routes.triage, app.ai.history(pet).first.id, [700]);
    await page('18_bodymap', Routes.bodyMap);
    await page('19_food', Routes.food);
    await page('20_firstaid', Routes.firstAid);
    await page('21_sos', Routes.sos);

    // settings
    go(AppTab.home);
    await page('22_settings', Routes.settings);
    await page('23_family', Routes.family);
    File('$out/focus.json').writeAsStringSync(jsonEncode(rects));
    await t.pump(const Duration(seconds: 30));
  });
}
