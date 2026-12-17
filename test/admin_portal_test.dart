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
import 'package:pawpilot/features/account/account_routes.dart';
import 'package:pawpilot/features/admin/admin_api.dart';
import 'package:pawpilot/features/admin/admin_routes.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The admin portal on made-up server answers: every screen shows what the server sent, admins
/// get the Settings row and nobody else does. `--dart-define=OUT=<dir>` also writes PNGs.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const out = String.fromEnvironment('OUT');

  setUpAll(() async {
    for (final (family, file) in [('Bricolage', 'assets/fonts/BricolageGrotesque.ttf'), ('Figtree', 'assets/fonts/Figtree.ttf')]) {
      final l = FontLoader(family)..addFont(rootBundle.load(file));
      await l.load();
    }
    await AppContent.load();
    if (out.isNotEmpty) Directory(out).createSync(recursive: true);
  });
  tearDown(() => AdminApi.fake = null);

  final now = DateTime.now().toUtc();
  String ago(Duration d) => now.subtract(d).toIso8601String();
  final calls = <String, Map<String, dynamic>?>{};
  Future<dynamic> server(String fn, Map<String, dynamic>? p) async {
    calls[fn] = p;
    return switch (fn) {
      'admin_stats' => {'people': 128, 'people_week': 14, 'communities': 9, 'groups': 23, 'messages_today': 342, 'messages_week': 1980, 'open_reports': 5, 'suspended': 2, 'lost': 6, 'breed': 11, 'admins': 3},
      'admin_find_people' => [
          {'id': 'u1', 'name': 'Imran K', 'username': 'imran.k', 'email': 'imran.khan@gmail.com', 'joined': ago(const Duration(days: 11)), 'reports': 3, 'suspended': false, 'role': null},
          {'id': 'u2', 'name': 'Kim', 'username': 'kimmy', 'email': 'kim@yahoo.com', 'joined': ago(const Duration(days: 40)), 'reports': 1, 'suspended': true, 'role': null},
          {'id': 'u3', 'name': 'Tim Hughes', 'username': 'tim.h', 'email': 'tim@x.com', 'joined': ago(const Duration(days: 90)), 'reports': 0, 'suspended': false, 'role': 'admin'},
        ],
      'admin_person' => {
          'id': 'u1', 'name': 'Imran K', 'username': 'imran.k', 'email': 'imran.khan@gmail.com', 'joined': ago(const Duration(days: 11)), 'last_seen': ago(const Duration(hours: 2)),
          'role': null, 'suspended': true, 'suspended_until': now.add(const Duration(days: 7)).toIso8601String(), 'suspended_reason': 'Insulting people in groups', 'suspended_by': 'Bilal',
          'reported': 3, 'reports_sent': 0, 'blocked_by': 2,
          'communities': [{'id': 'c1', 'name': 'DHA Dog Lahore', 'role': 'member'}],
          'reports': [{'id': 'r1', 'reason': 'Bullying or harassment', 'note': 'He keeps insulting my dog', 'status': 'open', 'at': ago(const Duration(minutes: 12)), 'by': 'Sara Khan'}],
        },
      // a long history: a full first page (one very long message), then 5 older ones
      'admin_person_messages' => p?['p_before'] == null
          ? [
              {'id': 'm0', 'chat_name': 'DHA Dog Lahore › General', 'body': 'shut up nobody asked', 'photo': null, 'deleted': false, 'created_at': ago(const Duration(minutes: 20))},
              {'id': 'mlong', 'chat_name': 'DHA Dog Lahore › General', 'body': List.filled(40, 'very long rant').join(' '), 'photo': null, 'deleted': false, 'created_at': ago(const Duration(minutes: 30))},
              for (var i = 2; i < 20; i++) {'id': 'm$i', 'chat_name': 'Cat lovers PK › Vets', 'body': 'message $i', 'photo': null, 'deleted': i == 5, 'created_at': ago(Duration(hours: i))},
            ]
          : [for (var i = 20; i < 25; i++) {'id': 'm$i', 'chat_name': 'Direct chat', 'body': 'old message $i', 'photo': null, 'deleted': false, 'created_at': ago(Duration(days: i))}],
      'admin_communities' => [
          {'id': 'c1', 'name': 'DHA Dog Lahore', 'owner_name': 'Saim', 'members': 42, 'groups': 3, 'is_public': true, 'created_at': ago(const Duration(days: 30)), 'open_reports': 2},
          {'id': 'c2', 'name': 'Bunny friends', 'owner_name': 'Ali Raza', 'members': 9, 'groups': 1, 'is_public': false, 'created_at': ago(const Duration(days: 3)), 'open_reports': 0},
        ],
      'admin_community_groups' => [
          {'id': 'g0', 'kind': 'announce', 'name': 'Announcements', 'members': 42, 'messages': 12},
          {'id': 'g1', 'kind': 'group', 'name': 'General', 'members': 42, 'messages': 1204},
          {'id': 'g2', 'kind': 'group', 'name': 'Walk buddies', 'members': 18, 'messages': 96},
        ],
      'admin_posts' => p?['p_kind'] == 'lost'
          ? [{'id': 'p1', 'kind': 'lost', 'title': 'Bruno, dog · beagle', 'place': 'DHA Phase 5', 'user_id': 'u5', 'user_name': 'Sara Khan', 'username': 'sara.khan', 'photo': 'x/y.jpg', 'created_at': ago(const Duration(hours: 2)), 'reports': 0}]
          : [{'id': 'p2', 'kind': 'breed', 'title': 'Rex, German shepherd', 'place': 'Male · Calm, good with kids', 'user_id': 'u6', 'user_name': 'Pets4U', 'username': 'pets4u', 'photo': null, 'created_at': ago(const Duration(days: 3)), 'reports': 2}],
      'admin_post' => {
          'id': 'p1', 'kind': 'lost', 'name': 'Bruno', 'species': 'dog', 'breed': 'beagle', 'area': 'DHA Phase 5', 'description': 'Brown collar, very shy.',
          'phone': '0300 1234567', 'status': 'open', 'photo': null, 'avatar_id': null, 'lat': 31.47, 'lng': 74.41, 'created_at': ago(const Duration(hours: 2)),
          'updated_at': ago(const Duration(hours: 2)), 'user_id': 'u5', 'user_name': 'Sara Khan', 'username': 'sara.khan',
          'sightings': [{'by': 'Ali', 'user_id': 'u9', 'text': 'Saw him near the park gate', 'at': ago(const Duration(hours: 1))}],
          'reports': [{'reason': 'Spam', 'note': '', 'by': 'Imran K', 'status': 'open', 'at': ago(const Duration(minutes: 30))}],
        },
      'admin_list' => [
          {'user_id': 'me', 'name': 'Bilal', 'username': 'bilal', 'email': 'owner@example.com', 'role': 'owner', 'added_by': null, 'added_at': ago(const Duration(days: 2))},
          {'user_id': 'u7', 'name': 'Saim', 'username': 'saim', 'email': 'saim@example.com', 'role': 'admin', 'added_by': 'Bilal', 'added_at': ago(const Duration(days: 1))},
        ],
      'admin_log_list' => [
          {'id': 2, 'admin_name': 'Bilal', 'action': 'suspended', 'target_kind': 'user', 'target_id': 'u1', 'target_name': 'Imran K', 'detail': 'for 7 days: Insulting people in groups', 'at': ago(const Duration(minutes: 5))},
          {'id': 1, 'admin_name': 'Saim', 'action': 'added_admin', 'target_kind': 'user', 'target_id': 'u3', 'target_name': 'Tim Hughes', 'detail': '', 'at': ago(const Duration(days: 1))},
        ],
      'admin_add' || 'admin_suspend' || 'admin_unsuspend' || 'admin_remove' || 'admin_remove_post' || 'admin_delete_group' || 'admin_delete_community' => null,
      _ => throw StateError('unexpected $fn'),
    };
  }

  test('emails are partly hidden, numbers get commas', () {
    expect(maskEmail('imran.khan@gmail.com'), 'imran••••@gmail.com'.replaceFirst('••••', '•••'));
    expect(maskEmail('kim@yahoo.com'), 'k•••@yahoo.com');
    expect(maskEmail(null), '');
  });

  testWidgets('every admin portal screen shows what the server sent', (t) async {
    t.view.physicalSize = const Size(1170, 2532);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    final app = AppServices();
    await t.runAsync(() async {
      await app.init();
      await app.startDemo();
    });
    AdminApi.fake = server;
    final key = GlobalKey();
    final nav = GlobalKey<NavigatorState>();
    final routes = {...accountRoutes, ...adminRoutes};

    Future<void> wait([int k = 14]) async {
      for (var i = 0; i < k; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> png(String name) async {
      if (out.isEmpty) return;
      await t.runAsync(() async {
        final b = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final img = await b.toImage(pixelRatio: 1);
        final data = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$out/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
      });
    }

    await t.pumpWidget(RepaintBoundary(
      key: key,
      child: AppScope(
        services: app,
        child: MaterialApp(
          navigatorKey: nav,
          debugShowCheckedModeBanner: false,
          theme: buildTheme(PPColors.light),
          home: const Scaffold(),
          onGenerateRoute: (s) => MaterialPageRoute(builder: routes[s.name] ?? (_) => const Scaffold(), settings: s),
        ),
      ),
    ));

    // Settings: no admin row for normal people
    nav.currentState!.pushNamed(Routes.settings);
    await wait();
    expect(find.text('Admin portal'), findsNothing, reason: 'not an admin');
    app.chats
      ..isAdmin = true
      ..adminRole = 'owner'
      ..openReports = 5
      ..notifyListeners();
    await wait();
    expect(find.text('Admin portal'), findsOneWidget, reason: 'admins get the row');
    await png('a0_settings');
    nav.currentState!.pop();
    await wait(4);

    Future<void> open(String name, String route, List<String> texts, [Object? arg]) async {
      nav.currentState!.pushNamed(route, arguments: arg);
      await wait();
      await png(name);
      for (final s in texts) {
        expect(find.textContaining(s, findRichText: true), findsWidgets, reason: '$name shows "$s"');
      }
    }

    await open('a1_home', Routes.admin, ['Admin portal', 'Owner', 'Open reports', '1,980 this week', '6 lost · 11 breeding', 'Activity']);
    nav.currentState!.pop();
    await wait(4);
    await open('a2_people', Routes.adminPeople, ['Imran K', '@imran.k · imran•••@gmail.com', '3 reports', 'Suspended', 'Admin']);
    await t.tap(find.text('Reported'));
    await wait();
    expect(calls['admin_find_people']?['p_filter'], 'reported');
    nav.currentState!.pop();
    await wait(4);
    await open('a3_person', Routes.adminPerson, ['Imran K', 'Suspended until', 'Insulting people in groups · by Bilal', 'Bullying or harassment', 'Lift suspension'], 'u1');
    expect(calls.containsKey('admin_person_messages'), isFalse, reason: 'messages only load when asked (it is logged)');
    await t.ensureVisible(find.text('Show messages'));
    await t.tap(find.text('Show messages'));
    await wait();
    expect(find.textContaining('shut up nobody asked', findRichText: true), findsOneWidget);
    expect(calls['admin_person_messages']?['p_limit'], 20, reason: 'a page at a time');
    expect(find.text('Show all'), findsOneWidget, reason: 'the long message is cut short');
    expect(find.textContaining(RegExp(r'Recent messages · 20\+', caseSensitive: false)), findsOneWidget);
    await png('a3_person_messages');
    await t.scrollUntilVisible(find.text('Show older messages'), 300, scrollable: find.byType(Scrollable).first);
    await t.tap(find.text('Show older messages'));
    await wait();
    expect(calls['admin_person_messages']?['p_before'], isNotNull, reason: 'asks for the ones before the last shown');
    expect(find.text('old message 24'), findsOneWidget);
    expect(find.text('Show older messages'), findsNothing, reason: 'that was the last page');
    nav.currentState!.pop();
    await wait(4);
    await open('a4_communities', Routes.adminCommunities, ['DHA Dog Lahore', 'Public · 42 members · Saim', 'Private']);
    await t.tap(find.text('DHA Dog Lahore'));
    await wait();
    expect(find.text('Walk buddies'), findsOneWidget);
    expect(find.textContaining('1,204 messages'), findsOneWidget);
    expect(find.text('Delete the community'), findsOneWidget);
    await png('a5_community');
    nav.currentState!.pop();
    await wait(4);
    nav.currentState!.pop();
    await wait(4);
    await open('a6_posts', Routes.adminPosts, ['Bruno, dog · beagle', 'DHA Phase 5', 'Remove']);
    // tapping a post opens it in full
    await t.tap(find.text('Bruno, dog · beagle'));
    await wait();
    await png('a6b_post');
    for (final s in ['Brown collar, very shy.', '@sara.khan', '0300 1234567', 'Saw him near the park gate']) {
      expect(find.textContaining(s, findRichText: true), findsWidgets, reason: 'post detail shows "$s"');
    }
    expect(find.textContaining(RegExp('sightings · 1', caseSensitive: false)), findsOneWidget);
    expect(calls['admin_post'], {'p_kind': 'lost', 'p_id': 'p1'});
    await t.scrollUntilVisible(find.text('Remove this post'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Spam'), findsOneWidget, reason: 'the report about it');
    nav.currentState!.pop();
    await wait(4);
    await t.tap(find.text('Breeding'));
    await wait();
    expect(find.text('Rex, German shepherd'), findsOneWidget);
    expect(find.text('2 reports'), findsOneWidget);
    nav.currentState!.pop();
    await wait(4);
    await open('a7_admins', Routes.adminTeam, ['Bilal', 'Owner', 'added by Bilal', 'Make admin']);
    expect(find.text('Remove'), findsOneWidget, reason: 'the owner can remove Saim, not themself');
    await t.enterText(find.byType(TextField).last, 'hina@example.com');
    await t.ensureVisible(find.text('Make admin'));
    await t.tap(find.text('Make admin'));
    await wait();
    expect(calls['admin_add']?['p_who'], 'hina@example.com');
    nav.currentState!.pop();
    await wait(4);
    await open('a8_activity', Routes.adminActivity, ['Bilal suspended Imran K for 7 days', 'Saim made an admin: Tim Hughes']);
  });

  testWidgets('an admin who is not the owner cannot remove admins', (t) async {
    t.view.physicalSize = const Size(1170, 2532);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    final app = AppServices();
    await t.runAsync(app.init);
    app.chats
      ..isAdmin = true
      ..adminRole = 'admin';
    AdminApi.fake = server;
    await t.pumpWidget(AppScope(
      services: app,
      child: MaterialApp(theme: buildTheme(PPColors.light), home: const Scaffold(), onGenerateRoute: (s) => MaterialPageRoute(builder: adminRoutes[s.name]!, settings: s), initialRoute: Routes.adminTeam),
    ));
    for (var i = 0; i < 14; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Saim'), findsOneWidget);
    expect(find.text('Remove'), findsNothing);
    expect(find.text('Only the owner can remove admins'), findsOneWidget);
  });
}
