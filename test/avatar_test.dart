import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pawpilot/core/avatar/avatar_spec.dart';
import 'package:pawpilot/core/avatar/look_target.dart';
import 'package:pawpilot/core/avatar/pet_avatar.dart';
import 'package:pawpilot/data/pets_store.dart';

const _calm = AvatarSpec(species: 'dog', fur: '#D9A066', pattern: 'patch', mood: 'calm', acc: 'bow', accColor: '#2F7A4F');

Widget _host(Widget child) => MaterialApp(home: LookTracker(child: Scaffold(body: Center(child: child))));

/// The eyes layer: a Transform.translate around a Stack of the open/closed eye pictures (two Opacity layers).
Offset _eyeOffset(WidgetTester t) {
  final f = find.byWidgetPredicate((w) {
    if (w is! Transform || w.child is! Stack) return false;
    final kids = (w.child as Stack).children;
    return kids.length == 2 && kids.every((k) => k is Positioned && k.child is Opacity);
  });
  if (f.evaluate().isEmpty) return Offset.zero;
  final m = (f.evaluate().first.widget as Transform).transform.getTranslation();
  return Offset(m.x, m.y);
}

void main() {
  testWidgets('calm eyes follow a touch to the right, then look back when idle', (t) async {
    t.view.physicalSize = const Size(1170, 2532);
    t.view.devicePixelRatio = 3;
    await t.pumpWidget(_host(const PetAvatar(spec: _calm, size: 160)));
    await t.pump(const Duration(milliseconds: 300));
    expect(_eyeOffset(t), Offset.zero);

    final g = await t.startGesture(const Offset(380, 420)); // far right of the avatar
    for (var i = 0; i < 30; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    final o = _eyeOffset(t);
    expect(o.dx, greaterThan(1.5), reason: 'eyes should look right');
    await g.up();

    // after the idle time the eyes ease back to the front
    final later = DateTime.now().add(LookTarget.idle + const Duration(milliseconds: 500)); // idle, but before the idle glances start
    LookTarget.clock = () => later;
    addTearDown(() => LookTarget.clock = DateTime.now);
    for (var i = 0; i < 60; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(_eyeOffset(t).dx.abs(), lessThan(.6));
  });

  testWidgets('scrolling up makes the eyes look down, scrolling down makes them look up', (t) async {
    t.view.physicalSize = const Size(1170, 2532);
    t.view.devicePixelRatio = 3;
    await t.pumpWidget(MaterialApp(
      home: LookTracker(
        child: Scaffold(
          body: ListView(children: [
            const SizedBox(height: 300),
            const Center(child: PetAvatar(spec: _calm, size: 160)),
            const SizedBox(height: 3000),
          ]),
        ),
      ),
    ));
    await t.pump(const Duration(milliseconds: 300));

    // finger moves up = page scrolls up → eyes look down
    var g = await t.startGesture(const Offset(195, 700));
    for (var i = 0; i < 20; i++) {
      await g.moveBy(const Offset(0, -12));
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(_eyeOffset(t).dy, greaterThan(1.5), reason: 'eyes should look down');
    await g.up();
    for (var i = 0; i < 60; i++) {
      await t.pump(const Duration(milliseconds: 16)); // let the fling settle
    }

    // finger moves down = page scrolls down → eyes look up
    g = await t.startGesture(const Offset(195, 300));
    for (var i = 0; i < 20; i++) {
      await g.moveBy(const Offset(0, 12));
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(_eyeOffset(t).dy, lessThan(-1.5), reason: 'eyes should look up');
    await g.up();
    await t.pump(const Duration(seconds: 3));
  });

  testWidgets('after a long idle the pet glances around by itself', (t) async {
    await t.pumpWidget(_host(const PetAvatar(spec: _calm, size: 160)));
    final later = DateTime.now().add(const Duration(seconds: 30));
    LookTarget.clock = () => later;
    addTearDown(() => LookTarget.clock = DateTime.now);
    var maxDx = 0.0;
    for (var i = 0; i < 8 * 60; i++) {
      await t.pump(const Duration(milliseconds: 16));
      maxDx = [maxDx, _eyeOffset(t).dx.abs()].reduce((a, b) => a > b ? a : b);
    }
    expect(maxDx, greaterThan(3), reason: 'eyes should glance left or right within 8 s');
  });

  testWidgets('a pet photo replaces the cartoon', (t) async {
    final f = File('${Directory.systemTemp.createTempSync('pp').path}/milo.jpg')..writeAsBytesSync([0xFF, 0xD8, 0xFF, 0xD9]);
    await t.pumpWidget(_host(PetAvatar(spec: _calm, size: 120, photo: f.path, label: 'Milo')));
    expect(find.byType(Image), findsOneWidget);
    await t.pumpWidget(_host(const PetAvatar(spec: _calm, size: 120, photo: '/no/such/file.jpg', label: 'Milo')));
    expect(find.byType(Image), findsNothing); // missing file → cartoon
  });

  test('photo path is saved with the pet', () {
    final p = Pet(id: 'p1', name: 'Milo', species: 'dog', photoPath: '/x/pet_photos/p1.jpg');
    expect(Pet.fromJson(p.toJson()).photoPath, '/x/pet_photos/p1.jpg');
  });
}
