import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pawpilot/core/theme/colors.dart';
import 'package:pawpilot/core/theme/theme.dart';
import 'package:pawpilot/data/app_services.dart';
import 'package:pawpilot/features/chat/chat_hub.dart';
import 'package:pawpilot/features/chat/chat_widgets.dart';
import 'package:pawpilot/features/chat/screens/chat_screen.dart';

void main() {
  testWidgets('swipe a message left to reply; a short swipe does nothing', (t) async {
    var replies = 0;
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(PPColors.light),
      home: Scaffold(
        body: Center(child: SwipeToReply(onReply: () => replies++, child: Container(width: 200, height: 50, color: const Color(0xFFFBEBB8), child: const Text('Hello')))),
      ),
    ));
    await t.drag(find.text('Hello'), const Offset(-30, 0));
    await t.pumpAndSettle();
    expect(replies, 0);
    await t.drag(find.text('Hello'), const Offset(-120, 0));
    await t.pumpAndSettle();
    expect(replies, 1);
    await t.drag(find.text('Hello'), const Offset(120, 0)); // swiping right is not a reply
    await t.pumpAndSettle();
    expect(replies, 1);
  });

  test('username ideas come from the name, pet and email, and are all valid', () {
    final ideas = ChatHub.usernameIdeas(name: 'Sara Khan', email: 'sara.k92@example.com', pet: 'Milo', seed: 5);
    expect(ideas.take(3), ['sara.khan', 'sara.and.milo', 'sarakhan']);
    expect(ideas, contains('sara.k92'));
    expect(ideas.toSet().length, ideas.length);
    for (final u in ideas) {
      expect(ChatHub.usernameProblem(u), isNull, reason: u);
    }
    final long = ChatHub.usernameIdeas(name: 'Maximilian Wolfeschlegelsteinhausen');
    expect(long.every((u) => u.length <= 20 && ChatHub.usernameProblem(u) == null), isTrue);
    expect(ChatHub.usernameIdeas(name: '', email: ''), isNotEmpty);
  });

  test('log in with an email or a username', () {
    expect(AppServices.isUsernameLogin('sara.khan'), isTrue);
    expect(AppServices.isUsernameLogin('@sara.khan'), isTrue);
    expect(AppServices.isUsernameLogin(' sara@example.com '), isFalse);
  });

  test('muted chats: timed mutes end, "always" stays, and the label says until when', () {
    final hub = ChatHub();
    final soon = DateTime.now().add(const Duration(hours: 8));
    hub.mutes = {'a': soon, 'b': null, 'old': DateTime.now().subtract(const Duration(minutes: 1))};
    expect(hub.isMuted('a'), isTrue);
    expect(hub.isMuted('b'), isTrue);
    expect(hub.isMuted('old'), isFalse, reason: 'a mute that ended');
    expect(hub.isMuted('other'), isFalse);
    expect(hub.mutedUntil('a'), soon);
    expect(hub.mutedUntil('b'), isNull);
    expect(mutedLabel(hub, ['b']), 'Muted');
    expect(mutedLabel(hub, ['a']), startsWith('Muted until '));
    expect(mutedLabel(hub, ['a', 'b']), 'Muted', reason: 'a whole community, one of them muted always');
    expect(mutedLabel(hub, ['a', 'other']), isNull, reason: 'not every chat is muted');
  });

  testWidgets('a muted chat row shows the bell with a line and says muted', (t) async {
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(PPColors.light),
      home: const Scaffold(body: ChatRow(avatar: SizedBox(width: 40, height: 40), title: 'General', subtitle: 'Hi', unread: 3, muted: true)),
    ));
    expect(find.text('3'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('muted')), findsOneWidget);
  });
}
