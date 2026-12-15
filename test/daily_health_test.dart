import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pawpilot/core/theme/colors.dart';
import 'package:pawpilot/core/theme/theme.dart';
import 'package:pawpilot/data/app_services.dart';
import 'package:pawpilot/data/content.dart';
import 'package:pawpilot/engine/symptom_engine.dart';
import 'package:pawpilot/features/health/health_tab.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Daily health: one-tap logs tick the routine, Undo unticks it; the one-tap "how is your pet" saves.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final content = await AppContent.load();
    await SymptomEngine.load(content.raw);
  });

  Future<AppServices> fresh() async {
    SharedPreferences.setMockInitialValues({});
    final app = AppServices();
    await app.init();
    await app.startDemo();
    return app;
  }

  test('quick log ticks the matching routine task; undo unticks it; saved across restarts', () async {
    final app = await fresh();
    final h = app.health;
    final pet = app.pets.active!.id;
    final undoneWalks = h.careTasks(pet).where((t) => t.kind == 'walk' && !t.done).length;
    final e = h.logEvent(pet, 'walk', by: 'Sara');
    expect(h.lastEvent(pet, 'walk')!.id, e.id);
    expect(h.eventsOn(pet, DateTime.now()).first.id, e.id);
    if (undoneWalks > 0) {
      expect(e.taskId, isNotNull);
      expect(h.careTasks(pet).where((t) => t.kind == 'walk' && !t.done).length, undoneWalks - 1);
    }
    h.removeEvent(e.id);
    expect(h.careTasks(pet).where((t) => t.kind == 'walk' && !t.done).length, undoneWalks);
    final p = h.logEvent(pet, 'poop');
    // reload from storage
    final again = AppServices();
    await again.init();
    expect(again.health.lastEvent(pet, 'poop')?.id, p.id);
  });

  testWidgets('one tap "Good" saves today; "Not great" asks what you notice', (t) async {
    late AppServices app;
    await t.runAsync(() async => app = await fresh());
    final pet = app.pets.active!;
    final today = app.health.todayLog(pet.id);
    if (today != null) app.health.deleteLog(today.id);
    await t.binding.setSurfaceSize(const Size(430, 1400));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(AppScope(services: app, child: MaterialApp(theme: buildTheme(PPColors.light), home: const Scaffold(body: HealthTab()))));
    await t.pump(const Duration(milliseconds: 800));
    expect(find.textContaining('One tap is enough'), findsOneWidget);
    await t.tap(find.text('Not great'));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('What do you notice?'), findsOneWidget);
    await t.tap(find.text('Vomited'));
    await t.pump(const Duration(milliseconds: 300));
    expect(app.health.todayLog(pet.id)!.flags, contains('Vomited 1×'));
    await t.tap(find.text('Good'));
    await t.pump(const Duration(milliseconds: 500));
    expect(app.health.todayLog(pet.id)!.flags, isEmpty);
    expect(find.text('What do you notice?'), findsNothing);
    await t.pump(const Duration(seconds: 3));
    expect(t.takeException(), isNull);
  });

  testWidgets('quick log: tap logs, tap again removes today\'s latest log', (t) async {
    late AppServices app;
    await t.runAsync(() async => app = await fresh());
    final pet = app.pets.active!.id;
    List<String> treats() => [for (final e in app.health.eventsOn(pet, DateTime.now())) if (e.kind == 'treat') e.id];
    for (final id in treats()) {
      app.health.removeEvent(id);
    }
    await t.binding.setSurfaceSize(const Size(430, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(AppScope(services: app, child: MaterialApp(theme: buildTheme(PPColors.light), home: const Scaffold(body: HealthTab()))));
    await t.pump(const Duration(milliseconds: 800));
    await t.tap(find.text('Treat'));
    await t.pump(const Duration(milliseconds: 300));
    expect(treats().length, 1);
    expect(find.text('Just now'), findsOneWidget);
    await t.tap(find.text('Treat'));
    await t.pump(const Duration(milliseconds: 300));
    expect(treats(), isEmpty);
    expect(find.text('Treat removed'), findsOneWidget);
    // two today: removing one goes back to the earlier one
    final now = DateTime.now();
    final earlier = now.subtract(Duration(minutes: (now.hour * 60 + now.minute).clamp(0, 30)));
    app.health.logEvent(pet, 'treat', at: earlier);
    app.health.logEvent(pet, 'treat');
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(find.text('Treat'));
    await t.pump(const Duration(milliseconds: 300));
    expect(treats().length, 1);
    expect(app.health.lastEvent(pet, 'treat')!.at, earlier);
    await t.pump(const Duration(seconds: 4));
    expect(t.takeException(), isNull);
  });
}
