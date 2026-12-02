@Tags(['screenshots'])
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

/// Renders key screens with the demo account to PNG files (real fonts) for a visual check.
///   flutter test test/screenshots_test.dart --dart-define=OUT=/path/to/dir
/// Excluded from normal runs via the 'screenshots' tag (see dart_test.yaml).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const out = String.fromEnvironment('OUT', defaultValue: 'build/screenshots');

  setUpAll(() async {
    for (final (family, file) in [('Bricolage', 'assets/fonts/BricolageGrotesque.ttf'), ('Figtree', 'assets/fonts/Figtree.ttf')]) {
      final l = FontLoader(family)..addFont(rootBundle.load(file));
      await l.load();
    }
    final content = await AppContent.load();
    await SymptomEngine.load(content.raw);
    Directory(out).createSync(recursive: true);
  });

  testWidgets('screenshots', (t) async {
    t.view.physicalSize = const Size(1170, 2532);
    t.view.devicePixelRatio = 3;
    SharedPreferences.setMockInitialValues({});
    final app = AppServices();
    await app.init();
    final key = GlobalKey();

    Future<void> shot(String name) async {
      for (var i = 0; i < 25; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      await t.runAsync(() async {
        final b = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final img = await b.toImage(pixelRatio: 2);
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$out/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }

    await t.pumpWidget(RepaintBoundary(key: key, child: PawPilotApp(services: app)));
    await shot('00_welcome');
    await t.runAsync(() => app.startDemo());
    await t.pump();
    final nav = t.state<NavigatorState>(find.byType(Navigator).first);
    for (final (i, tab) in AppTab.values.indexed) {
      ShellScope.of(t.element(find.byType(IndexedStack).first))?.goTo(tab);
      await shot('${i + 1}_${tab.name}');
    }
    ShellScope.of(t.element(find.byType(IndexedStack).first))?.goTo(AppTab.home);
    final pet = app.pets.active!.id;
    for (final (name, route, arg) in [
      ('10_bodymap', Routes.bodyMap, null),
      ('11_triage', Routes.triage, app.ai.history(pet).first.id),
      ('12_condition', Routes.condition, 'fleas'),
      ('13_chat', Routes.chat, null),
      ('14_settings', Routes.settings, null),
      ('15_studio', Routes.studio, pet),
      ('17_tag', Routes.tag, pet),
      ('18_sitters', Routes.sitters, null),
      ('19_food', Routes.food, null),
    ]) {
      nav.pushNamed(route, arguments: arg);
      await shot(name);
      nav.popUntil((r) => r.isFirst);
      await t.pump(const Duration(milliseconds: 600));
    }
    app.account.theme = 'dark';
    app.account.save();
    await shot('20_home_dark');
    await t.pump(const Duration(seconds: 30));
  });
}
