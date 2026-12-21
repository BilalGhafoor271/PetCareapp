import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pawpilot/core/routes.dart';
import 'package:pawpilot/core/theme/colors.dart';
import 'package:pawpilot/core/theme/theme.dart';
import 'package:pawpilot/data/app_services.dart';
import 'package:pawpilot/data/content.dart';
import 'package:pawpilot/features/ai/ai_cloud.dart';
import 'package:pawpilot/features/ai/ai_store.dart';
import 'package:pawpilot/features/ai/check_result.dart';
import 'package:pawpilot/features/ai/pet_record.dart';
import 'package:pawpilot/features/ai/screens/chat_screen.dart';
import 'package:pawpilot/features/ai/screens/body_map_screen.dart';
import 'package:pawpilot/features/ai/screens/triage_screen.dart';
import 'package:pawpilot/features/health/health_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Ask Petlee online (the AI through the Edge Function): the pet record, reading the AI's reply,
/// and the chat screen streaming it (the server is faked; no network).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppServices services;

  setUpAll(() async {
    await AppContent.load();
    SharedPreferences.setMockInitialValues({});
    services = AppServices();
    await services.init();
    await services.startDemo(); // Milo (dog) with sample health data
  });
  tearDown(() => AiCloud.fake = null);

  Widget host(Widget child) => AppScope(
      services: services,
      child: MaterialApp(
        theme: buildTheme(PPColors.light),
        onGenerateRoute: (s) => MaterialPageRoute(settings: s, builder: (_) => s.name == Routes.triage ? const TriageScreen() : Text('route ${s.name}')),
        home: child,
      ));

  test('the pet record has the whole history, the same every time, and stays small', () {
    final pet = services.pets.active!;
    final now = DateTime(2026, 12, 17, 10);
    final r = petRecord(services, pet, now: now);
    expect(r, petRecord(services, pet, now: now), reason: 'same data, same text (so it caches)');
    expect(r, contains('Name: ${pet.name}'));
    expect(r, contains('Species: ${pet.speciesLabel}'));
    expect(r, contains('Allergies:'));
    for (final s in ['Vaccines', 'Weight', 'Daily check-ins', 'Earlier checks in Petlee']) {
      expect(r, contains(s), reason: 'the demo pet has $s');
    }
    expect(r.length, lessThan(15001));
  });

  test('the pet record shows the same problem from a year ago and what helped then', () {
    final pet = services.pets.active!;
    final now = DateTime(2026, 12, 17, 10);
    final h = services.health;
    h.saveLog(DailyLog(id: 'old-ear', petId: pet.id, date: DateTime(2025, 12, 2), feel: 'sick', note: 'Scratching his left ear, shaking his head'));
    h.saveMedicine(Medicine(id: 'old-ear-med', petId: pet.id, name: 'Otomax ear drops', start: DateTime(2025, 12, 3), end: DateTime(2025, 12, 10), notes: 'For the ear itch, cleared up in 5 days'));
    services.ai.addMessage(pet.id, ChatMsg(id: 'old-chat', fromAi: false, text: 'Milo keeps scratching his ear', date: DateTime(2025, 12, 2, 9)));
    services.ai.addMessage(pet.id, ChatMsg.topic());
    final r = petRecord(services, pet, now: now);
    expect(r, contains('2025-12-02: Seems unwell. Note: Scratching his left ear, shaking his head'), reason: 'older check-ins with a problem are kept');
    expect(r, contains('Otomax ear drops: 2025-12-03 to 2025-12-10 (For the ear itch, cleared up in 5 days)'), reason: 'past medicines keep their notes');
    expect(r, contains('2025-12-02: Milo keeps scratching his ear'), reason: 'earlier chats are listed');
    expect(r.length, lessThan(15001));
  });

  test("the AI's reply: known buttons only, short chips, urgency checked", () {
    final r = AiCloud.reply('  Keep him calm. Take him to the vet now.\n1. Note what he ate\n2. Call your vet\nYou did well.  ', {
      'urgency': 'emergency',
      'chips': ['He ate a whole bar', '', 'x' * 100, 'fourth', 'fifth'],
      'actions': ['sos', 'guide:poison', 'guide:unknown', 'hack'],
      'remember': ['Allergic to beef'],
    }, left: 7);
    expect(r.text, 'Keep him calm.\n1. Note what he ate\nYou did well.', reason: 'vet referrals are left out');
    expect(r.urgency, 'emergency');
    expect(r.chips.length, 3);
    expect(r.chips.every((c) => c.length <= 60), isTrue);
    expect(r.actions.map((a) => a.route), [Routes.sos, Routes.guide]);
    expect(r.actions.last.arg, 'poison');
    expect(r.remember, ['Allergic to beef']);
    expect(r.left, 7);
    expect(AiCloud.reply('Hi', {'urgency': 'panic'}).urgency, isNull);
    expect(AiCloud.reply('Hi', null).actions, isEmpty, reason: 'a broken meta line keeps the answer');
  });

  test('the chat sent to the AI: oldest first, the last few, ending with the question', () {
    final t0 = DateTime(2026);
    final history = [
      for (var i = 0; i < 20; i++) ChatMsg(id: '$i', fromAi: i.isOdd, text: 'm$i', date: t0, bullets: i == 19 ? const ['a', 'b'] : const []),
    ];
    final turns = AiCloud.turnsFor(history, 'Now what?', now: t0);
    expect(turns.length, 13);
    expect(turns.first['content'], 'm8');
    expect(turns[11]['content'], 'm19\n1. a\n2. b', reason: 'earlier steps go back as written');
    expect(turns.last, {'role': 'user', 'content': 'Now what?'});
  });

  test('SOS and vet lines are taken out, steps renumbered', () {
    const t = 'Pain on the back points to the belly.\n\n1. Use the SOS button in the app now.\n2. Keep him still and quiet.\n3. Offer only small sips of water. See your vet today.\n\nIs his belly swollen?';
    expect(AiCloud.tidy(t), 'Pain on the back points to the belly.\n\n1. Keep him still and quiet.\n2. Offer only small sips of water.\n\nIs his belly swollen?');
    expect(AiCloud.tidy('Fine as it is.'), 'Fine as it is.');
    expect(AiCloud.tidy('Plain cooked sweet potato — gentle on his stomach.\n- Carrot slices'), 'Plain cooked sweet potato, gentle on his stomach.\n- Carrot slices', reason: 'long dashes read as commas');
    expect(AiCloud.tidy('Keep him warm.\n**Medicine:** None. Do not give charcoal unless a poison-control line has directed you.'), 'Keep him warm.\n**Medicine:** None.');
    expect(AiCloud.tidy('1. Keep him still.\n2. Arrange urgent help now.'), '1. Keep him still.');
    expect(AiCloud.tidy('1. Keep him calm.\n2. Keep water away while arranging immediate help.\n3. Go now for immediate hands-on care.'), '1. Keep him calm.');
    expect(AiCloud.tidy('**Likely:** A swollen belly can mean bloat, which is life-threatening and needs immediate emergency care.'), '**Likely:** A swollen belly can mean bloat, which is life-threatening.');
    expect(AiCloud.tidy('**Likely:** Classic bloat; he needs emergency treatment now.\n**Do now:**\n1. Keep him still.'), '**Likely:** Classic bloat.\n**Do now:**\n1. Keep him still.');
    expect(AiCloud.tidy('Walk 60 minutes a day.\n\n**Medicine:** None needed for exercise; watch his energy.'), 'Walk 60 minutes a day.');
    const pain = '**Medicine:** No over-the-counter pain relief is safe for dogs; do not give any.';
    expect(AiCloud.tidy(pain), pain, reason: 'a real safety note stays');
  });

  test('only the current conversation goes to the AI: after a "new conversation" divider, and not older than a 3-hour pause', () {
    final now = DateTime(2026, 12, 17, 19);
    ChatMsg m(String text, int minutesAgo, {bool ai = false}) => ChatMsg(id: 'm$minutesAgo', fromAi: ai, text: text, date: now.subtract(Duration(minutes: minutesAgo)));
    final old = [m('Scratching a lot', 600), m('Fleas.', 599, ai: true)];
    final belly = [m('His belly is hard', 20), m('Bloat.', 19, ai: true)];
    expect(AiCloud.turnsFor([...old, ...belly], 'not eating', now: now).map((t) => t['content']), ['His belly is hard', 'Bloat.', 'not eating']);
    final topic = ChatMsg.topic();
    expect(topic.isTopic, isTrue);
    expect(AiCloud.turnsFor([...belly, topic], 'not eating', now: now).map((t) => t['content']), ['not eating']);
  });

  testWidgets('a health answer becomes the home-care card: likely, steps, medicine, feed, watch for', (tester) async {
    const answer = '**Likely:** A mild stomach upset.\n**Do now:**\n1. Water often.\n2. No food for 6 hours.\n**Medicine:** Pet probiotic; pack dose for 14 kg.\n**Feed:** Rice with white fish.\n**Watch for:** Blood in stool: stop food.\nAny vomiting?';
    await tester.pumpWidget(host(const Scaffold(body: SingleChildScrollView(child: AnswerText(answer)))));
    for (final t in ['A mild stomach upset.', 'DO NOW', 'Water often.', 'MEDICINE', 'Pet probiotic; pack dose for 14 kg.', 'FEED', 'Rice with white fish.', 'WATCH FOR', 'Blood in stool: stop food.', 'Any vomiting?']) {
      expect(find.text(t, findRichText: true), findsOneWidget, reason: t);
    }
    expect(find.textContaining('**'), findsNothing);
  });

  testWidgets("the AI's answer is shown as written: order kept, own list, bold", (tester) async {
    await tester.pumpWidget(host(const Scaffold(body: AnswerText('Most likely an **upset stomach**.\n\n1. Hold food for a few hours\n2. Small sips of water\n\nHas he drunk any water today?'))));
    final texts = find.byType(RichText).evaluate().map((e) => (e.widget as RichText).text.toPlainText()).toList();
    expect(texts, ['Most likely an upset stomach.', '1.', 'Hold food for a few hours', '2.', 'Small sips of water', 'Has he drunk any water today?'],
        reason: 'the question stays at the end, nothing is added or moved');
  });

  testWidgets('chat: the AI answers with the record, streaming, then buttons and steps', (tester) async {
    String? sentRecord;
    List<Map<String, String>>? sentTurns;
    final gate = Completer<void>();
    AiCloud.fake = (record, turns, onText) async {
      sentRecord = record;
      sentTurns = turns;
      onText('Chocolate can poison Milo.');
      await gate.future;
      onText('Chocolate can poison Milo. Act now:\n1. Note how much he ate');
      return AiCloud.reply('Chocolate can poison Milo. Act now:\n1. Note how much he ate\n2. Tap SOS for emergency help', {
        'urgency': 'emergency',
        'chips': ['He ate a whole bar'],
        'actions': ['sos', 'guide:poison'],
        'remember': ['Loves chocolate cake'],
      }, left: 4);
    };
    services.ai.clearChat('p_milo');
    await tester.pumpWidget(host(const ChatScreen(first: 'Milo ate chocolate')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Chocolate can poison Milo.'), findsOneWidget, reason: 'the answer shows while it is written');
    expect(sentRecord, contains('Name: Milo'));
    expect(sentTurns!.last, {'role': 'user', 'content': 'Milo ate chocolate'});
    expect(sentTurns!.length, 1, reason: 'the question is not sent twice');

    gate.complete();
    await tester.pump(const Duration(milliseconds: 50));
    final reply = services.ai.messages('p_milo').last;
    expect(reply.fromAi, isTrue);
    expect(reply.text, startsWith('Chocolate can poison Milo. Act now:\n1. Note how much he ate'), reason: 'kept as the AI wrote it');
    expect(reply.bullets, isEmpty);
    expect(reply.urgency, isNull, reason: 'no badge or headings added');
    expect(find.text('Call for help (SOS)'), findsNothing, reason: 'no SOS button on answers');
    expect(find.text('Poisoning first aid'), findsOneWidget);
    expect(find.text('He ate a whole bar'), findsOneWidget);
    expect(find.text('4 AI messages left today'), findsOneWidget);
    expect(services.ai.memory('p_milo'), contains('Loves chocolate cake'));
  });

  testWidgets('chat: over the daily limit, it says so and offers SOS and first aid', (tester) async {
    AiCloud.fake = (record, turns, onText) async => throw const AiCloudError(AiCloudProblem.limit);
    services.ai.clearChat('p_milo');
    await tester.pumpWidget(host(const ChatScreen(first: 'my dog is vomiting')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final msgs = services.ai.messages('p_milo');
    expect(msgs.last.fromAi, isFalse, reason: 'no made-up answer is saved');
    expect(find.textContaining("You've used today's Ask Petlee messages"), findsOneWidget);
    expect(find.text('SOS: get help'), findsOneWidget);
    expect(find.text('First aid guides'), findsOneWidget);
    expect(find.text('Daily AI limit reached. Ask Petlee works again tomorrow.'), findsOneWidget);
  });

  test('an old saved check (from the symptom check) still opens', () {
    final old = TriageResult.fromJson({'urgency': 'soon', 'headline': 'Old', 'summary': '', 'possibleCauses': ['Fleas'], 'homeSteps': ['x', 'y', 'z', 'w'], 'input': {'species': 'dog', 'petName': 'Milo'}});
    expect(old.causes.single.name, 'Fleas');
    expect(old.now, ['x', 'y', 'z']);
    expect(old.homeCare, ['w']);
    final back = TriageResult.fromJson(old.toJson());
    expect(back.causes.single.name, 'Fleas');
  });

  test('body map: picked spots and their signs become one question', () {
    expect(BodyMapScreen.message(['eyes', 'belly'], {'Eye discharge', 'Squinting'}, '2–3 days', ' since the walk '),
        'Body map: Eyes (Eye discharge, Squinting); Belly (something looks wrong). Going on for: 2–3 days. since the walk');
  });

  testWidgets('body map inside the chat: pick a spot and its signs, Petlee answers in the chat', (tester) async {
    List<Map<String, String>>? sent;
    AiCloud.fake = (record, turns, onText) async {
      sent = turns;
      return AiCloud.reply('Wipe the eye gently with saline.', {'urgency': 'soon'}, left: 20);
    };
    services.ai.clearChat('p_milo');
    await tester.pumpWidget(AppScope(
      services: services,
      child: MaterialApp(
        theme: buildTheme(PPColors.light),
        onGenerateRoute: (s) => MaterialPageRoute(settings: s, builder: (_) => s.name == Routes.bodyMap ? const BodyMapScreen() : const SizedBox()),
        home: const ChatScreen(),
      ),
    ));
    await tester.tap(find.byKey(const Key('ai-chat-bodymap')));
    await tester.pumpAndSettle();
    // no side-on picture in tests: the spots are buttons (dog drawing) or chips
    final eyes = find.bySemanticsLabel('Eyes');
    await tester.tap(eyes.first);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Eye discharge'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('Eyes · what do you see?'), findsOneWidget, reason: 'picking a spot shows its signs');
    await tester.tap(find.text('Eye discharge'));
    await tester.pump();
    await tester.tap(find.text('Ask Petlee'));
    await tester.pumpAndSettle();
    expect(sent!.last['content'], 'Body map: Eyes (Eye discharge). Going on for: today.');
    expect(find.text('Wipe the eye gently with saline.'), findsOneWidget);
  });
}
