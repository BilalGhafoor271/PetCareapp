import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/avatar/pet_avatar.dart';
import '../../core/format.dart';
import '../../core/routes.dart';
import '../../core/widgets/widgets.dart';
import '../../data/app_services.dart';
import '../../data/pets_store.dart';
import '../../shell/main_shell.dart';
import 'home_scene.dart';

/// Home: the pet's hero (animated avatar + wellness ring, tap to pet), today's care,
/// streak, AI diary, walk tip, AI noticed, coming up, money this month and quick help.
class HomeTab extends StatefulWidget {
  const HomeTab({super.key});
  @override
  State<HomeTab> createState() => _HomeTabState();
}

const _petLines = ['I feel amazing today.', 'Belly rubs, please!', 'Is that a treat in your pocket?', 'Walk time? I already found my leash.', 'You are my favorite human.', 'I did NOT eat the sock. Probably.'];
const _nightLines = ['Zzz… dreaming about squirrels.', 'Goodnight. Big day tomorrow.'];

class _HomeTabState extends State<HomeTab> {
  bool? _nightOverride;
  int _taps = 0, _line = 0;

  bool get _autoNight {
    final h = DateTime.now().hour;
    return h >= 20 || h < 6;
  }

  bool get _night => _nightOverride ?? _autoNight;

  void _pet() => setState(() {
        _taps++;
        _line++;
      });

  void _go(AppTab t) => ShellScope.of(context)?.goTo(t);

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final pet = app.pets.active;
    if (pet == null) return const SizedBox.shrink();
    final c = context.pp;
    final h = app.health;
    final wellness = h.wellness(pet.id);
    final today = h.todayLog(pet.id);
    final lowEnergy = today?.energy != null && today!.energy! <= 1;
    final mood = _night ? 'sleepy' : (_taps > 0 ? 'happy' : (lowEnergy ? 'sleepy' : (wellness >= 80 ? 'happy' : (wellness >= 60 ? 'calm' : 'sleepy'))));

    return PPTabPage(
      title: 'Home',
      header: _topBar(app, pet),
      children: [
        PPEnter(index: 0, child: _hero(app, pet, wellness, mood)),
        PPEnter(
          index: 1,
          child: Row(children: [
            Expanded(child: PPButton('Log today', icon: PPIcons.plus, height: 52, radius: 16, kind: PPButtonKind.strong, onTap: () => _go(AppTab.health))),
            const SizedBox(width: 10),
            Expanded(child: PPButton('Ask AI', icon: PPIcons.sparks, height: 52, radius: 16, kind: PPButtonKind.ai, onTap: () => _go(AppTab.ai))),
          ]),
        ),
        PPEnter(index: 2, child: _streak(h.streak(pet.id))),
        PPEnter(index: 3, child: _diary(app, pet)),
        PPEnter(index: 4, child: _walkTip(pet)),
        if (app.ai.noticed(pet.id) case final note?)
          PPEnter(
            index: 5,
            child: PPAiNote(
              title: 'AI NOTICED',
              onTap: () => _go(AppTab.ai),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(note, style: PPText.bodyStrong.copyWith(color: c.ink)),
                const SizedBox(height: 6),
                Row(children: [Text('See guidance', style: PPText.label.copyWith(color: c.skyText)), PPIcon(PPIcons.chev, size: 16, color: c.skyText)]),
              ]),
            ),
          ),
        PPEnter(index: 6, child: _comingUp(app, pet)),
        PPEnter(index: 7, child: _money(app, pet)),
        if (app.community.nearbyLost(limit: 1) case [final lost])
          PPEnter(
            index: 8,
            child: PPCard(
              onTap: () => Navigator.pushNamed(context, Routes.lostDetail, arguments: lost.id),
              child: Row(children: [
                PPIconBox(PPIcons.pin, background: c.redSoft, color: c.redText),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${lost.kind == 'found' ? 'Found' : 'Lost'} near you: ${lost.name}', style: PPText.bodyStrong.copyWith(color: c.ink)),
                    Text('${lost.area} · ${Fmt.ago(lost.when)}', style: PPText.caption.copyWith(color: c.muted)),
                  ]),
                ),
                PPIcon(PPIcons.chev, size: 18, color: c.muted),
              ]),
            ),
          ),
        PPEnter(index: 9, child: _quickHelp(pet)),
      ],
    );
  }

  // ------------------------------------------------------------------ top bar
  Widget _topBar(AppServices app, Pet pet) {
    final c = context.pp;
    final initial = app.account.firstName == 'there' ? '?' : app.account.firstName[0].toUpperCase();
    return Row(children: [
      PPTap(
        onTap: () => _switchPet(app),
        semanticLabel: 'Switch pet, current: ${pet.name}',
        child: Container(
          height: 44,
          padding: const EdgeInsets.only(left: 5, right: 12),
          decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(999)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            PetAvatar(spec: pet.avatar, size: 34, background: '#FFE6D3', animate: false, label: pet.name),
            const SizedBox(width: 8),
            Text(pet.name, style: PPText.headline.copyWith(color: c.ink)),
            const SizedBox(width: 4),
            PPIcon(PPIcons.down, size: 16, color: c.ink),
          ]),
        ),
      ),
      const Spacer(),
      PPIconButton(_night ? PPIcons.sun : PPIcons.moon, label: _night ? 'Show daytime' : 'Show night time', onTap: () => setState(() {
            _nightOverride = !_night;
            _taps = 0;
            _line = 0;
          })),
      const SizedBox(width: 8),
      PPIconButton(
        PPIcons.gear,
        label: 'Profile and settings',
        background: c.ink,
        onTap: () => Navigator.pushNamed(context, Routes.settings),
        child: Text(initial, style: PPText.display(18, color: c.onInk)),
      ),
      const SizedBox(width: 8),
      PPIconButton(PPIcons.bell, label: 'Notifications', badge: app.health.upcoming(pet.id, limit: 1).isNotEmpty || app.community.unreadMessages > 0, onTap: () => Navigator.pushNamed(context, Routes.inbox)),
    ]);
  }

  void _switchPet(AppServices app) {
    showPPSheet(context, title: 'Your pets', builder: (ctx) {
      final c = ctx.pp;
      return Column(children: [
        for (final (i, p) in app.pets.pets.indexed)
          PPListRow(
            divider: i > 0,
            leading: PetAvatar(spec: p.avatar, size: 44, background: '#FFE6D3', animate: false, label: p.name),
            title: p.name,
            subtitle: '${p.breed.isEmpty ? p.species : p.breed} · ${p.ageLabel}',
            trailing: p.id == app.pets.active?.id ? PPIcon(PPIcons.check, color: c.leaf) : null,
            onTap: () {
              app.pets.select(p.id);
              Navigator.pop(ctx);
            },
          ),
        const SizedBox(height: 12),
        PPButton('Add a pet', kind: PPButtonKind.secondary, icon: PPIcons.plus, onTap: () {
          Navigator.pop(ctx);
          Navigator.pushNamed(context, Routes.petBasics);
        }),
      ]);
    });
  }

  // ------------------------------------------------------------------ hero
  Widget _hero(AppServices app, Pet pet, int wellness, String mood) {
    final c = context.pp;
    final night = _night;
    final ink = night ? Colors.white : c.ink;
    final sub = night ? const Color(0xFFB9CCBF) : c.ink2;
    final heroBg = night ? const Color(0xFF1F3A2E) : (c.isDark ? const Color(0xFF1E3346) : const Color(0xFFEAF3F9));
    final chipBg = night ? Colors.white.withValues(alpha: .12) : c.surface;
    final lines = night ? _nightLines : _petLines;
    final first = wellness >= 60 ? lines[0] : 'I could use some extra care today.';
    final line = _line == 0 && !night ? 'Hi ${app.account.firstName}! $first' : lines[_line % lines.length];
    final tasks = app.health.careTasks(pet.id).take(4).toList();
    final done = tasks.where((t) => t.done).length;
    final status = night ? 'sleeping' : (wellness >= 80 ? 'feeling great' : (wellness >= 60 ? 'doing okay' : 'needs some care'));
    final hour = DateTime.now().hour;
    final greet = night ? 'Good evening' : (hour < 12 ? 'Good morning' : (hour < 17 ? 'Good afternoon' : 'Good evening'));

    return AnimatedContainer(
      duration: const Duration(milliseconds: 400),
      decoration: BoxDecoration(color: heroBg, borderRadius: BorderRadius.circular(30)),
      clipBehavior: Clip.antiAlias,
      child: Stack(children: [
        Positioned.fill(child: AnimatedSwitcher(duration: const Duration(milliseconds: 500), child: HomeScene(key: ValueKey(night), night: night, dark: c.isDark))),
        Padding(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('$greet, ${app.account.firstName}', style: PPText.label.copyWith(color: sub)),
                  Text('${pet.name} · $status', style: PPText.display(22, spacing: -.4, color: ink)),
                ]),
              ),
              PPBadge('Bond lv ${app.account.bondLevel}', background: chipBg, color: ink, icon: PPIcons.heartFilled),
            ]),
            const SizedBox(height: 6),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              _PetMe(pet: pet, mood: mood, wellness: wellness, night: night, taps: _taps, ringBg: heroBg, onPet: _pet),
              const SizedBox(width: 6),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 30),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    AnimatedSwitcher(
                      duration: PPMotion.reduced(context) ? Duration.zero : const Duration(milliseconds: 300),
                      transitionBuilder: (w, a) => ScaleTransition(scale: Tween(begin: .85, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutBack)), alignment: Alignment.bottomLeft, child: FadeTransition(opacity: a, child: w)),
                      child: Container(
                        key: ValueKey(line),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: chipBg,
                          borderRadius: const BorderRadius.only(topLeft: Radius.circular(18), topRight: Radius.circular(18), bottomRight: Radius.circular(18), bottomLeft: Radius.circular(4)),
                          boxShadow: [BoxShadow(color: const Color(0xFF1F3A2E).withValues(alpha: .08), blurRadius: 12, offset: const Offset(0, 4))],
                        ),
                        child: Text('“$line”', style: PPText.text(14, weight: 700, height: 19, color: ink)),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(children: [PPIcon(PPIcons.hand, size: 14, color: sub), const SizedBox(width: 4), Flexible(child: Text('Tap ${pet.name} to pet', style: PPText.text(12, weight: 700, color: sub)))]),
                  ]),
                ),
              ),
            ]),
            if (tasks.isNotEmpty) ...[
              const SizedBox(height: 14),
              Row(children: [
                for (final (i, t) in tasks.indexed) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(child: _careButton(pet, t.id, _short(t.label), t.icon, t.done, night)),
                ],
              ]),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: PPProgressBar(value: done / tasks.length, color: c.leaf, background: night ? Colors.white.withValues(alpha: .14) : Colors.white.withValues(alpha: .9), height: 6)),
                const SizedBox(width: 8),
                Text(done == tasks.length ? 'All done today!' : '$done of ${tasks.length} done today', style: PPText.text(13, weight: 700, color: sub)),
              ]),
            ],
          ]),
        ),
      ]),
    );
  }

  /// "Morning walk" → "Walk", "Fresh water" → "Water": fits the 4-across buttons (full name is in Health).
  static String _short(String label) {
    final w = label.trim().split(RegExp(r'\s+'));
    if (label.length <= 9 || w.length < 2) return label;
    final last = w.last;
    return last[0].toUpperCase() + last.substring(1);
  }

  Widget _careButton(Pet pet, String id, String label, String icon, bool on, bool night) {
    final c = context.pp;
    final fg = on || night ? Colors.white : c.ink;
    return PPTap(
      onTap: () => context.appRead.health.toggleCare(pet.id, id),
      semanticLabel: '$label${on ? ', done' : ''}',
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutBack,
        height: 64,
        decoration: BoxDecoration(color: on ? c.leaf : (night ? Colors.white.withValues(alpha: .1) : c.surface), borderRadius: BorderRadius.circular(18)),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          PPIcon(on ? PPIcons.check : icon, size: 20, color: fg),
          const SizedBox(height: 4),
          Text(label, style: PPText.text(12, weight: 800, color: fg), maxLines: 1, overflow: TextOverflow.ellipsis),
        ]),
      ),
    );
  }

  // ------------------------------------------------------------------ streak
  Widget _streak(int days) {
    final c = context.pp;
    final goal = days < 7 ? 7 : (days < 15 ? 15 : (days < 30 ? 30 : ((days ~/ 30) + 1) * 30));
    final badge = goal == 7 ? 'Silver Paw' : (goal == 15 ? 'Golden Bone' : 'Champion Collar');
    final now = DateTime.now();
    return PPCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(days == 0 ? 'Start a streak today' : '$days-day streak', style: PPText.headline.copyWith(color: c.ink)),
              Text('${goal - days} more ${goal - days == 1 ? 'day' : 'days'} to unlock the $badge', style: PPText.caption.copyWith(color: c.muted)),
            ]),
          ),
          Semantics(label: 'Next badge: $badge', child: PPIconBox(PPIcons.bone, background: const Color(0xFFFFF3D6), color: const Color(0xFFB9861A), size: 44, radius: 14, iconSize: 24)),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          for (var i = 6; i >= 0; i--)
            Expanded(
              child: Column(children: [
                PPIcon(PPIcons.paw, size: 28, color: i == 0 ? const Color(0xFFFFD1B0) : (i <= days ? c.leaf : c.line)),
                const SizedBox(height: 4),
                Text(i == 0 ? 'Today' : Fmt.weekday(now.subtract(Duration(days: i))).substring(0, 1), style: PPText.text(11, weight: 700, color: i == 0 ? c.tanText : c.muted)),
              ]),
            ),
        ]),
      ]),
    );
  }

  // ------------------------------------------------------------------ diary (on-device, from logs)
  Widget _diary(AppServices app, Pet pet) {
    final c = context.pp;
    final text = _diaryText(app, pet);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.isDark ? const Color(0xFF3A2E22) : const Color(0xFFFFF8EE),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: c.isDark ? const Color(0xFF6A4E33) : const Color(0xFFF2D3B5), width: 1.5),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          PetAvatar(spec: pet.avatar, size: 36, background: '#FFE6D3', mood: 'calm', animate: false, label: pet.name),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text("${pet.name.toUpperCase()}'S DIARY · YESTERDAY", style: PPText.overline.copyWith(color: c.tanText)),
              Row(children: [PPIcon(PPIcons.spark, size: 11, color: c.muted), const SizedBox(width: 4), Text('Written on your phone from your logs', style: PPText.text(12, weight: 600, color: c.muted))]),
            ]),
          ),
        ]),
        const SizedBox(height: 10),
        Text('“$text”', style: PPText.display(17, height: 24, weight: 600, color: c.ink)),
        const SizedBox(height: 10),
        Row(children: [
          PPPillButton('Share card', icon: PPIcons.share, height: 40, background: c.surface, color: c.ink, onTap: () => SharePlus.instance.share(ShareParams(text: "${pet.name}'s diary: “$text” (PawPilot)"))),
          const SizedBox(width: 8),
          PPPillButton('Past entries', height: 40, background: Colors.transparent, color: c.muted, onTap: () => Navigator.pushNamed(context, Routes.healthLog)),
        ]),
      ]),
    );
  }

  String _diaryText(AppServices app, Pet pet) {
    final logs = app.health.logs(pet.id);
    final y = DateTime.now().subtract(const Duration(days: 1));
    final log = logs.where((l) => Fmt.daysUntil(l.date) == -1 || (l.date.year == y.year && l.date.month == y.month && l.date.day == y.day)).firstOrNull ?? logs.firstOrNull;
    final owner = app.account.firstName == 'there' ? 'my human' : app.account.firstName;
    if (log == null) return 'Quiet day. $owner, log how I am doing and I will write about it here.';
    final parts = <String>[];
    final energy = log.energy, appetite = log.appetite, mood = (log.moodLabel ?? log.mood ?? '').toLowerCase();
    if (energy != null && energy >= 3) {
      parts.add('So much energy today. I ran laps around the garden.');
    } else if (energy != null && energy <= 1) {
      parts.add('I felt a bit sleepy and took long naps.');
    } else {
      parts.add('A nice calm day with a good walk.');
    }
    if (appetite != null && appetite <= 1) {
      parts.add('Not very hungry. Maybe tomorrow.');
    } else if (appetite != null) {
      parts.add('Ate all my dinner.');
    }
    if (mood.contains('happy') || mood.contains('play')) parts.add('$owner gave me extra cuddles, best day ever.');
    if (log.note != null && log.note!.trim().isNotEmpty) parts.add('Also: ${log.note!.trim()}');
    return parts.join(' ');
  }

  // ------------------------------------------------------------------ walk tip (offline: time of day, no weather service)
  Widget _walkTip(Pet pet) {
    final c = context.pp;
    final m = DateTime.now().month;
    final hot = m >= 5 && m <= 9;
    final (title, body) = switch (pet.species) {
      'cat' => ('Play time: 2 short sessions', '10 minutes with a wand toy before meals keeps ${pet.name} fit and calm.'),
      'rabbit' || 'guinea pig' || 'hamster' => ('Floor time: about 3 hours', 'Safe, pet-proofed space to hop and explore. Morning or evening is best.'),
      'bird' => ('Out-of-cage time today', 'An hour of supervised flying or climbing. Close windows first.'),
      'fish' || 'reptile' => ('Check the tank today', 'Look at temperature and water level. Clean the glass if it looks cloudy.'),
      _ => hot
          ? ('Best walk: early morning or after 6 PM', 'Hot months: touch the pavement for 7 seconds. Too hot for your hand means too hot for paws.')
          : ('Best walk window: midday', 'Cooler months: walk when it is warmest. Dry paws after wet walks.'),
    };
    return PPCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Row(children: [
        PPIconBox(hot ? PPIcons.sun : PPIcons.walk, background: const Color(0xFFFFF3D6), color: const Color(0xFFC98A12), size: 52, radius: 16, iconSize: 26),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: PPText.headline.copyWith(color: c.ink)),
            const SizedBox(height: 2),
            Text(body, style: PPText.caption.copyWith(color: c.muted)),
          ]),
        ),
      ]),
    );
  }

  // ------------------------------------------------------------------ coming up
  Widget _comingUp(AppServices app, Pet pet) {
    final c = context.pp;
    final items = app.health.upcoming(pet.id, limit: 3);
    final gotcha = pet.gotchaDay;
    int? gotchaIn;
    int years = 0;
    if (gotcha != null) {
      final now = DateTime.now();
      var next = DateTime(now.year, gotcha.month, gotcha.day);
      if (next.isBefore(DateTime(now.year, now.month, now.day))) next = DateTime(now.year + 1, gotcha.month, gotcha.day);
      gotchaIn = Fmt.daysUntil(next);
      years = next.year - gotcha.year;
      if (gotchaIn > 45 || years < 1) gotchaIn = null;
    }
    return PPCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(children: [
        PPSectionHeader('Coming up', action: 'All reminders', onAction: () => Navigator.pushNamed(context, Routes.reminders)),
        const SizedBox(height: 4),
        if (items.isEmpty && gotchaIn == null) const PPEmpty('Nothing due. Nice work!'),
        for (final (i, r) in items.indexed)
          PPListRow(
            divider: i > 0,
            leading: PPIconBox(r.icon, background: i.isEven ? c.tanSoft : c.skySoft, color: i.isEven ? c.tanText : c.skyText),
            title: r.title,
            subtitle: _dueText(r.due),
            onTap: () => Navigator.pushNamed(context, Routes.reminder, arguments: r.id),
            chevron: true,
          ),
        if (gotchaIn != null)
          PPListRow(
            divider: items.isNotEmpty,
            leading: PPIconBox(PPIcons.cake, background: const Color(0xFFFDE4EC), color: const Color(0xFFB03A6B)),
            title: "${pet.name}'s gotcha day",
            subtitle: '$years ${years == 1 ? 'year' : 'years'} with you · ${Fmt.date(DateTime(DateTime.now().year, gotcha!.month, gotcha.day))}',
            trailing: PPBadge(gotchaIn == 0 ? 'Today!' : '$gotchaIn days', background: const Color(0xFFFDE4EC), color: const Color(0xFFB03A6B)),
          ),
      ]),
    );
  }

  String _dueText(DateTime d) {
    final n = Fmt.daysUntil(d);
    if (n < 0) return 'Overdue · ${Fmt.date(d)}';
    if (n == 0) return 'Today${d.hour != 0 ? ' · ${Fmt.time(d)}' : ''}';
    if (n == 1) return 'Tomorrow';
    return '${Fmt.date(d)} · $n days';
  }

  // ------------------------------------------------------------------ money
  Widget _money(AppServices app, Pet pet) {
    final c = context.pp;
    final spent = app.money.spentThisMonth(petId: pet.id);
    final budget = app.money.monthlyBudget;
    return PPCard(
      onTap: () => _go(AppTab.money),
      semanticLabel: 'Money this month',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Expanded(child: Text('Spent on ${pet.name} in ${Fmt.monthName(DateTime.now().month)}', style: PPText.headline.copyWith(color: c.ink))),
          Text(Fmt.money(spent, app.currency), style: PPText.number(20, color: c.ink)),
          if (budget != null && budget > 0) Text(' of ${Fmt.money(budget, app.currency)}', style: PPText.text(14, color: c.muted)),
        ]),
        if (budget != null && budget > 0) ...[
          const SizedBox(height: 10),
          PPProgressBar(value: spent / budget, color: spent > budget ? c.red : c.ink),
        ],
      ]),
    );
  }

  // ------------------------------------------------------------------ quick help
  Widget _quickHelp(Pet pet) {
    final c = context.pp;
    final tools = [
      ('First aid', PPIcons.aid, c.redSoft, c.redText, () => Navigator.pushNamed(context, Routes.firstAid)),
      ('Food check', PPIcons.food, c.tanSoft, c.tanText, () => Navigator.pushNamed(context, Routes.food)),
      ('Lost-pet tag', PPIcons.tag, c.leafSoft, c.leaf, () => Navigator.pushNamed(context, Routes.tag, arguments: pet.id)),
      ('Sitters', PPIcons.house, c.skySoft, c.skyText, () => Navigator.pushNamed(context, Routes.sitters)),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.only(top: 4, bottom: 10), child: Text('Quick help', style: PPText.section.copyWith(color: c.ink))),
      Row(children: [
        for (final (i, t) in tools.indexed) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(
            child: PPCard(
              radius: 20,
              padding: EdgeInsets.zero,
              onTap: t.$5,
              semanticLabel: t.$1,
              child: SizedBox(
                height: 88,
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  PPIconBox(t.$2, background: t.$3, color: t.$4, size: 38, radius: 12),
                  const SizedBox(height: 6),
                  Text(t.$1, style: PPText.text(12, weight: 700, color: c.ink), textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis),
                ]),
              ),
            ),
          ),
        ],
      ]),
    ]);
  }
}

/// Avatar inside the wellness ring. Tap to pet: squish, floating hearts, happy mood.
class _PetMe extends StatefulWidget {
  const _PetMe({required this.pet, required this.mood, required this.wellness, required this.night, required this.taps, required this.ringBg, required this.onPet});
  final Pet pet;
  final String mood;
  final int wellness;
  final bool night;
  final int taps;
  final Color ringBg;
  final VoidCallback onPet;
  @override
  State<_PetMe> createState() => _PetMeState();
}

class _PetMeState extends State<_PetMe> with TickerProviderStateMixin {
  late final _hearts = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
  late final _squish = AnimationController(vsync: this, duration: const Duration(milliseconds: 350));
  late final _ring = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..forward();

  @override
  void dispose() {
    _hearts.dispose();
    _squish.dispose();
    _ring.dispose();
    super.dispose();
  }

  void _tap() {
    widget.onPet();
    if (PPMotion.reduced(context)) return;
    _hearts.forward(from: 0);
    _squish.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final reduced = PPMotion.reduced(context);
    if (reduced) _ring.value = 1;
    return PPTap(
      onTap: _tap,
      semanticLabel: 'Pet ${widget.pet.name}',
      child: SizedBox(
        width: 200,
        height: 204,
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned(
            left: 0,
            top: 0,
            width: 200,
            height: 200,
            child: AnimatedBuilder(
              animation: _ring,
              builder: (_, _) => CustomPaint(
                painter: _RingPainter(
                  value: widget.wellness / 100 * Curves.easeOutCubic.transform(_ring.value),
                  track: widget.night ? Colors.white.withValues(alpha: .14) : Colors.white.withValues(alpha: .8),
                  fill: widget.night ? const Color(0xFF6FBF8E) : c.leaf,
                ),
              ),
            ),
          ),
          Positioned(
            left: 20,
            top: 20,
            child: AnimatedBuilder(
              animation: _squish,
              builder: (_, child) {
                final t = _squish.value;
                final s = t == 0 ? 1.0 : 1 + .06 * math.sin(t * math.pi * 2) * (1 - t);
                return Transform.scale(scaleX: s, scaleY: 2 - s, alignment: Alignment.bottomCenter, child: child);
              },
              child: PetAvatar(spec: widget.pet.avatar, size: 160, background: widget.night ? '#2A4A3B' : '#FFFFFF', mood: widget.mood, label: '${widget.pet.name}, tap to pet'),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _hearts,
                builder: (_, _) {
                  final t = _hearts.value;
                  if (t == 0 || t == 1) return const SizedBox.shrink();
                  return Stack(clipBehavior: Clip.none, children: [
                    for (var i = 0; i < 7; i++)
                      () {
                        final p = ((t - i * .05) / .8).clamp(0.0, 1.0);
                        final dx = (i.isOdd ? 1 : -1) * (10 + i * 4.0) * p;
                        return Positioned(
                          left: 70 + (i * 37) % 90 + dx,
                          top: 110 - 120 * Curves.easeOut.transform(p),
                          child: Opacity(opacity: (1 - p).clamp(0, 1), child: Transform.scale(scale: .6 + .6 * p, child: PPIcon(PPIcons.heartFilled, size: 20, color: const Color(0xFFFF6B6B)))),
                        );
                      }(),
                  ]);
                },
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Center(
              child: Container(
                height: 30,
                padding: const EdgeInsets.symmetric(horizontal: 11),
                decoration: BoxDecoration(color: c.leaf, borderRadius: BorderRadius.circular(999), border: Border.all(color: widget.ringBg, width: 3)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text('${widget.wellness}', style: PPText.display(16, color: Colors.white)),
                  const SizedBox(width: 5),
                  Text('Wellness', style: PPText.text(14, weight: 800, color: Colors.white)),
                ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.value, required this.track, required this.fill});
  final double value;
  final Color track, fill;
  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2 * (102 / 110);
    final center = size.center(Offset.zero);
    final stroke = size.width * 9 / 220;
    canvas.drawCircle(center, r, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = track);
    canvas.drawArc(Rect.fromCircle(center: center, radius: r), -math.pi / 2, 2 * math.pi * value.clamp(0, 1), false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = fill);
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.value != value || o.track != track || o.fill != fill;
}
