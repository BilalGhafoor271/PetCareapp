import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pawpilot/core/routes.dart';
import 'package:pawpilot/core/theme/colors.dart';
import 'package:pawpilot/core/theme/theme.dart';
import 'package:pawpilot/data/app_services.dart';
import 'package:pawpilot/data/content.dart';
import 'package:pawpilot/engine/symptom_engine.dart';
import 'package:pawpilot/features/ai/ai_brain.dart';
import 'package:pawpilot/features/ai/screens/symptom_check_screen.dart';
import 'package:pawpilot/features/ai/ai_routes.dart';
import 'package:pawpilot/features/ai/screens/chat_screen.dart';
import 'package:pawpilot/features/ai/screens/triage_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _json(String path) => jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

/// The AI feature is fully offline: these tests run the bundled engine with no network at all.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SymptomEngine engine;
  late AppServices services;

  setUpAll(() async {
    await AppContent.load(); // assets/data/content.json from the test asset bundle
    engine = SymptomEngine.fromJson(_json('assets/data/model.json'), _json('assets/data/conditions.json'), AppContent.instance.raw);
    SharedPreferences.setMockInitialValues({});
    services = AppServices();
    await services.init();
    services.pets.seedDemo(services); // Milo (dog) is the active pet
  });

  const milo = AiPetInfo(name: 'Milo', species: 'dog', ageYears: 2, weightKg: 14.2, allergies: 'Chicken');

  Widget host(Widget child) => AppScope(services: services, child: MaterialApp(theme: buildTheme(PPColors.light), home: child));

  test('symptom check: serious signs fit what was picked', () {
    final signs = engine.emergencySignsFor('dog');
    expect(relatedSigns('Licking paws Scratching ears Red skin Head shaking', signs), isEmpty);
    expect(relatedSigns('Vomiting', signs), contains('Ate something toxic'));
    expect(relatedSigns('Vomiting', signs), isNot(contains('Heavy bleeding')));
    expect(relatedSigns('coughing a lot', signs), contains('Struggling to breathe'));
    expect(relatedSigns('Limping', signs).first, startsWith("Can't walk"));
    expect(relatedSigns('Vomiting diarrhea coughing limping bleeding', signs).length, lessThanOrEqualTo(4));
  });

  test('chat: naming a tool opens that tool, not the symptom check', () {
    final b = AiBrain(engine);
    String? route(String q) => b.reply(q, milo).actions.firstOrNull?.route;
    expect(route('explain my bill'), Routes.bill);
    expect(route('can you read this invoice'), Routes.bill);

    expect(route('body map'), Routes.bodyMap);
    expect(route('where does it hurt'), Routes.bodyMap);
    expect(route('check his ears'), Routes.bodyMap);
    expect(route('food check'), Routes.food);
    expect(route('check food'), Routes.food);
    expect(route('first aid'), Routes.firstAid);
    expect(route('open first aid guides'), Routes.firstAid);
    expect(route('sos'), Routes.sos);
    expect(route('symptom check'), Routes.symptomCheck);
    expect(route('my checks'), Routes.aiHistory);
    // real questions still get real answers
    expect(b.reply('first aid for choking', milo).actions.first.route, Routes.guide);
    expect(b.reply('Can Milo eat grapes?', milo).text, contains('poison'));
    expect(b.reply('his ears are red and smelly', milo).triage, isNotNull);
  });

  test('chat brain: "my dog is vomiting" names at least one condition', () {
    final r = AiBrain(engine).reply('my dog is vomiting', milo);
    final names = engine.all.where((c) => c.appliesTo('dog')).map((c) => c.shortName.toLowerCase());
    expect(names.any((n) => r.text.toLowerCase().contains(n)), isTrue, reason: r.text);
    expect(r.triage, isNotNull);
  });

  test('chat brain: food and first-aid questions are answered offline', () {
    final b = AiBrain(engine);
    expect(b.reply('Can Milo eat grapes?', milo).text, contains('poison'));
    expect(b.reply('first aid for choking', milo).bullets, isNotEmpty);
    expect(b.reply('How much exercise at 2 yrs?', milo).urgency, isNull); // a care question, not a symptom check
  });

  test('triage: "fleas itching" is not an emergency and lists OTC medicine names', () {
    final r = AiBrain(engine).triage(milo, 'fleas itching');
    expect(r.urgency, isNot('emergency'));
    expect(r.conditions, isNotEmpty);
    final otc = AiBrain(engine).otcFor(r.conditions.first.condition, 'dog');
    expect(otc, isNotEmpty);
    expect(otc.any((n) => RegExp(r'\d+\s*(mg|ml)\b', caseSensitive: false).hasMatch(n)), isFalse, reason: 'no doses');
  });

  testWidgets('chat screen replies to "my dog is vomiting" with a condition', (tester) async {
    await tester.pumpWidget(host(const ChatScreen(first: 'my dog is vomiting', replyDelay: Duration(milliseconds: 20))));
    await tester.pump(); // sends the first message after the first frame
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 400));

    final msgs = services.ai.messages('p_milo');
    expect(msgs.length, greaterThanOrEqualTo(2));
    final reply = msgs.last;
    expect(reply.fromAi, isTrue);
    final names = engine.all.where((c) => c.appliesTo('dog')).map((c) => c.shortName.toLowerCase()).toList();
    final hit = names.firstWhere((n) => reply.text.toLowerCase().contains(n), orElse: () => '');
    expect(hit, isNotEmpty, reason: reply.text);
    expect(find.textContaining(hit, findRichText: true), findsWidgets);
  });

  testWidgets('triage screen for "fleas itching" shows medicine names, not an emergency', (tester) async {
    final r = AiBrain(engine).triage(milo, 'fleas itching');
    await tester.pumpWidget(host(TriageScreen(result: r)));
    await tester.pump(const Duration(seconds: 1));
    await tester.scrollUntilVisible(find.text('Medicines you can buy'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('Medicines you can buy'), findsOneWidget);
    expect(find.text('Get help now (SOS)'), findsNothing);
    final otc = r.conditions.first.condition.otc('dog');
    expect(find.text(otc.first), findsOneWidget);
    expect(services.ai.history('p_milo').any((c) => c.kind == 'symptom'), isTrue); // saved to history
  });

  testWidgets('body map shows its own result (no detour through the symptom page)', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 932));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(AppScope(
      services: services,
      child: MaterialApp(
        theme: buildTheme(PPColors.light),
        initialRoute: Routes.bodyMap,
        routes: aiRoutes,
      ),
    ));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.bySemanticsLabel('Ears').first);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Scratching ears'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('See result'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(TriageScreen), findsOneWidget);
    expect(find.byType(SymptomCheckScreen), findsNothing);
  });
}
