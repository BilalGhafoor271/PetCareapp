@Tags(['screenshots'])
@Skip('Writes PNGs of the start screens (01–07): flutter test test/start_screens_capture_test.dart --run-skipped --dart-define=OUT=<dir> [--dart-define=THEME=dark]')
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
import 'package:pawpilot/data/pets_store.dart';
import 'package:pawpilot/features/account/account_routes.dart';
import 'package:pawpilot/features/account/screens/studio_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The account start screens (log in … profile reveal) on their own, without the rest of the app.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const out = String.fromEnvironment('OUT', defaultValue: 'build/start_screens');
  const theme = String.fromEnvironment('THEME', defaultValue: 'light');

  setUpAll(() async {
    for (final (family, file) in [('Bricolage', 'assets/fonts/BricolageGrotesque.ttf'), ('Figtree', 'assets/fonts/Figtree.ttf')]) {
      final l = FontLoader(family)..addFont(rootBundle.load(file));
      await l.load();
    }
    final content = await AppContent.load();
    await SymptomEngine.load(content.raw);
    Directory(out).createSync(recursive: true);
  });

  testWidgets('start screens', (t) async {
    t.view.physicalSize = const Size(1170, 2532);
    t.view.devicePixelRatio = 3;
    SharedPreferences.setMockInitialValues({});
    final app = AppServices();
    await app.init();
    await t.runAsync(() => app.startDemo());
    final pet = app.pets.active!.id;
    final pip = Pet(id: 'p_pip', name: 'Pip', species: 'rabbit', breed: '', weightKg: 1.8);
    app.pets.add(pip);
    final key = GlobalKey();
    final navKey = GlobalKey<NavigatorState>();
    Future<void> wait([int k = 25]) async {
      for (var i = 0; i < k; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    await t.pumpWidget(RepaintBoundary(
      key: key,
      child: AppScope(
        services: app,
        child: MaterialApp(
          navigatorKey: navKey,
          debugShowCheckedModeBanner: false,
          theme: buildTheme(theme == 'dark' ? PPColors.dark : PPColors.light),
          home: const SizedBox(),
          onGenerateRoute: (s) => MaterialPageRoute(builder: accountRoutes[s.name]!, settings: s),
        ),
      ),
    ));
    var n = 0;
    for (final (String name, String route, Object? arg) in [
      ('login', Routes.login, null),
      ('signup', Routes.signUp, null),
      ('forgot', Routes.forgotPassword, null),
      ('petNew', Routes.petBasics, null),
      ('petEdit', Routes.petBasics, pet),
      ('studio', Routes.studio, pet),
      ('reveal', Routes.reveal, pet),
      ('studioNoPhoto', Routes.studio, StudioFlow(pip.id)),
      ('frameTab', Routes.studio, pip.id),
      ('revealNoPhoto', Routes.reveal, pip.id),
    ]) {
      navKey.currentState!.pushNamed(route, arguments: arg);
      await wait(10);
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 800))); // let the photos decode
      await wait(15);
      if (name == 'frameTab') {
        await t.tap(find.text('Frame'));
        await wait(10);
      }
      n++;
      await t.runAsync(() async {
        final b = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final img = await b.toImage(pixelRatio: 3);
        final data = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$out/${n.toString().padLeft(2, '0')}_$name.png').writeAsBytesSync(data!.buffer.asUint8List());
      });
      navKey.currentState!.popUntil((r) => r.isFirst);
      await wait(6);
    }
  });
}
