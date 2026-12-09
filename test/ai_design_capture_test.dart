@Tags(['screenshots'])
@Skip('Writes PNGs of the AI screens: flutter test test/ai_design_capture_test.dart --run-skipped --dart-define=OUT=<dir> [--dart-define=THEME=dark]')
library;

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
import 'package:pawpilot/features/ai/ai_routes.dart';
import 'package:pawpilot/features/ai/ai_tab.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The Petlee AI screens only (design 45–55), with the demo account, to compare with the design renders.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const out = String.fromEnvironment('OUT', defaultValue: 'build/ai_screens');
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

  testWidgets('AI design screens', (t) async {
    t.view.physicalSize = phone;
    t.view.devicePixelRatio = 3;
    SharedPreferences.setMockInitialValues({});
    final app = AppServices();
    await app.init();
    await t.runAsync(() => app.startDemo());
    final key = GlobalKey();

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

    Future<void> shot(String file) async {
      await wait();
      await png(file);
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

    final colors = theme == 'dark' ? PPColors.dark : PPColors.light;
    await t.pumpWidget(RepaintBoundary(
      key: key,
      child: AppScope(
        services: app,
        child: MaterialApp(theme: buildTheme(colors), routes: aiRoutes, home: const Scaffold(body: AiTab())),
      ),
    ));
    final nav = t.state<NavigatorState>(find.byType(Navigator).first);
    final pet = app.pets.active!.id;

    Future<void> push(String file, String route, [Object? arg]) async {
      nav.pushNamed(route, arguments: arg);
      await shot(file);
      nav.popUntil((r) => r.isFirst);
      await wait(6);
    }

    await shot('45_ai');
    await push('46_aiChat', Routes.chat, 'my dog is vomiting');
    await push('47_symptom', Routes.symptomCheck, const ['Vomiting']);
    await push('48_triage', Routes.triage, app.ai.history(pet).first.id);
    await push('49_condition', Routes.condition, 'fleas');
    await push('50_bodymap', Routes.bodyMap);
    await push('51_food', Routes.food);
    await push('52_firstaid', Routes.firstAid);
    await push('53_guide', Routes.guide, 'poison');
    await push('54_sos', Routes.sos);
    await push('55_aiHistory', Routes.aiHistory);
    await t.pump(const Duration(seconds: 30));
  });
}
