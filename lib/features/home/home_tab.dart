import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/icons/solid_icons.dart';
import '../../core/avatar/avatar_catalog.dart';
import '../../core/avatar/pet_avatar.dart';
import '../../core/avatar/pet_cutout.dart';
import '../../core/avatar/roaming_pet.dart';
import '../../core/avatar/sample_photos.dart';
import '../../core/avatar/sticker_shape.dart';
import '../../core/format.dart';
import '../../core/icons/line_icons.dart';
import '../../core/routes.dart';
import '../../core/widgets/widgets.dart';
import '../../data/app_services.dart';
import '../account/screens/family_screen.dart' show ShareInvitesCard;
import '../../data/pets_store.dart';
import '../../shell/main_shell.dart';
import 'home_scene.dart';

/// Home (design 08): pet switcher chip + search + bell, greeting and headline, the yolk hero
/// (the pet talks in a bubble by its head, wellness chip, the pet's photo: tap to pet), today's care, Log today / Ask Petlee,
/// coming up, and the weight + month spend tiles.
class HomeTab extends StatefulWidget {
  const HomeTab({super.key});
  @override
  State<HomeTab> createState() => _HomeTabState();
}

const _petLines = ['Belly rubs, please.', 'Is that a treat in your pocket?', 'Walk time? I already found my leash.', 'You are my favorite human.', 'I did NOT eat the sock. Probably.'];
const _nightLines = ['Zzz… dreaming about squirrels.', 'Goodnight. Big day tomorrow.'];
const _numWords = ['No', 'One', 'Two', 'Three', 'Four', 'Five', 'Six'];
const _monthsLong = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

class _HomeTabState extends State<HomeTab> with SingleTickerProviderStateMixin {
  int _taps = 0;
  late final _hearts = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));

  @override
  void initState() {
    super.initState();
    StickerLibrary.instance.addListener(_avatarsChanged);
  }

  // an avatar finished downloading: show it and read its shape
  void _avatarsChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    StickerLibrary.instance.removeListener(_avatarsChanged);
    _hearts.dispose();
    super.dispose();
  }

  bool get _night {
    final h = DateTime.now().hour;
    return h >= 20 || h < 6;
  }

  void _pet() {
    setState(() => _taps++);
    if (!PPMotion.reduced(context)) _hearts.forward(from: 0);
  }

  void _go(AppTab t) => ShellScope.of(context)?.goTo(t);

  /// Home without a pet (only admins can skip adding one): the way to the admin portal and to
  /// adding a pet.
  Widget _noPet(AppServices app, PPColors c) {
    final hub = app.chats;
    final hour = DateTime.now().hour;
    final greet = hour < 12 ? 'Good morning' : (hour < 17 ? 'Good afternoon' : 'Good evening');
    final name = app.account.firstName;
    return PPTabPage(
      title: 'Home',
      gap: 12,
      // no pet switcher here (it is the way to Settings with a pet), so Settings sits up top
      header: SizedBox(
        height: 56,
        child: Row(children: [
          const Spacer(),
          PPIconButton(PPLineIcons.bell, label: 'Notifications', square: true, badge: app.community.unreadMessages > 0, onTap: () => Navigator.pushNamed(context, Routes.inbox)),
          const SizedBox(width: 10),
          PPIconButton(PPLineIcons.gear, label: 'Settings', square: true, onTap: () => Navigator.pushNamed(context, Routes.settings)),
        ]),
      ),
      children: [
        const SizedBox(height: 4),
        Text(name.trim().isEmpty ? greet : '$greet, $name', style: PPText.sm.copyWith(color: c.ink2)),
        Text('No pet yet', style: PPText.d2.copyWith(color: c.ink)),
        if (hub.isAdmin)
          PPCard(
            onTap: () => Navigator.pushNamed(context, Routes.admin),
            semanticLabel: 'Open the admin portal',
            child: Row(children: [
              PPIconBox(PPIcons.shield, background: c.mossT, color: c.moss, size: 46),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Admin portal', style: PPText.h4.copyWith(color: c.ink)),
                  Text(hub.openReports == 0 ? 'Reports, people, communities' : '${hub.openReports} report${hub.openReports == 1 ? '' : 's'} to review',
                      style: PPText.sm.copyWith(color: hub.openReports == 0 ? c.muted : c.clay)),
                ]),
              ),
              PPIcon(PPIcons.chev, size: 18, color: c.muted),
            ]),
          ),
        PPCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Add your pet any time', style: PPText.h4.copyWith(color: c.ink)),
            const SizedBox(height: 4),
            Text('Health tracking, reminders and Ask Petlee start once you add a pet.', style: PPText.sm.copyWith(color: c.ink2)),
            const SizedBox(height: 12),
            PPButton('Add a pet', icon: PPIcons.plus, onTap: () => Navigator.pushNamed(context, Routes.petBasics)),
          ]),
        ),
        PPGroup(children: [
          PPListRow(
            leading: PPIconBox(PPIcons.sliders, background: c.soft, color: c.ink),
            title: 'Settings',
            subtitle: 'Profile, notifications, log out',
            onTap: () => Navigator.pushNamed(context, Routes.settings),
          ),
        ]),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final pet = app.pets.active;
    final c = context.pp;
    if (pet == null) return _noPet(app, c); // an admin who skipped adding a pet
    final wellness = app.health.wellness(pet.id);
    final hour = DateTime.now().hour;
    final greet = hour < 12 ? 'Good morning' : (hour < 17 ? 'Good afternoon' : 'Good evening');
    final status = _night ? 'winding down\ntonight.' : (wellness >= 80 ? 'feeling\ngreat today.' : (wellness >= 60 ? 'doing\nokay today.' : 'in need of\nsome care.'));

    return PPTabPage(
      title: 'Home',
      gap: 0,
      header: _topBar(app, pet),
      children: [
        const SizedBox(height: 12),
        Text('$greet, ${app.account.firstName}', style: PPText.sm.copyWith(color: c.ink2)),
        const SizedBox(height: 4),
        Text('${pet.name} is $status', style: PPText.d2.copyWith(color: c.ink)),
        const SizedBox(height: 16),
        if (app.sharing.invites.isNotEmpty) const PPEnter(child: ShareInvitesCard()),
        PPEnter(index: 0, child: _hero(app, pet, wellness)),
        const SizedBox(height: 10),
        PPEnter(index: 1, child: _care(app, pet)),
        const SizedBox(height: 10),
        PPEnter(
          index: 2,
          child: Row(children: [
            Expanded(child: PPButton('Log today', icon: PPIcons.plus, onTap: () => _go(AppTab.health))),
            const SizedBox(width: 10),
            Expanded(child: PPButton('Ask Petlee', icon: PPIcons.ask, kind: PPButtonKind.outline, onTap: () => _go(AppTab.ai))),
          ]),
        ),
        const SizedBox(height: 26),
        PPSectionHeader('Coming up', action: 'All reminders', onAction: () => Navigator.pushNamed(context, Routes.reminders), padding: const EdgeInsets.symmetric(horizontal: 2)),
        const SizedBox(height: 12),
        PPEnter(index: 3, child: _comingUp(app, pet)),
        const SizedBox(height: 10),
        PPEnter(index: 4, child: _bento(app, pet)),
      ],
    );
  }

  // ------------------------------------------------------------------ top bar
  Widget _topBar(AppServices app, Pet pet) {
    final c = context.pp;
    return SizedBox(
      height: 56,
      child: Row(children: [
        PPTap(
          onTap: () => _switchPet(app),
          semanticLabel: 'Switch pet, current: ${pet.name}',
          child: Container(
            height: 44,
            padding: const EdgeInsets.only(left: 4, right: 12),
            decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(999), border: Border.all(color: c.line)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              PetAvatar(spec: pet.avatar, photo: pet.photoPath, size: 36, background: petTint(pet.species, name: pet.name, chosen: pet.photoBg), animate: false, label: pet.name),
              const SizedBox(width: 8),
              Text(pet.name, style: PPText.text(15, weight: 700, color: c.ink)),
              const SizedBox(width: 8),
              PPIcon(PPIcons.down, size: 16, color: c.ink),
            ]),
          ),
        ),
        const Spacer(),
        PPIconButton(PPLineIcons.search, label: 'Search', square: true, onTap: () => Navigator.pushNamed(context, Routes.search)),
        const SizedBox(width: 10),
        PPIconButton(PPLineIcons.bell, label: 'Notifications', square: true, badge: app.health.upcoming(pet.id, limit: 1).isNotEmpty || app.community.unreadMessages > 0, onTap: () => Navigator.pushNamed(context, Routes.inbox)),
      ]),
    );
  }

  void _switchPet(AppServices app) {
    showPPSheet(context, title: 'Your pets', builder: (ctx) {
      final c = ctx.pp;
      return Column(children: [
        PPGroup(children: [
          for (final p in app.pets.pets)
            PPListRow(
              leading: PetAvatar(spec: p.avatar, photo: p.photoPath, size: 42, background: petTint(p.species, name: p.name, chosen: p.photoBg), animate: false, label: p.name),
              title: p.name,
              subtitle: '${p.isShared ? '${p.sharedBy}’s pet · ' : ''}${p.breed.isEmpty ? p.speciesLabel : p.breed}${p.ageLabel.isEmpty ? '' : ' · ${p.ageLabel}'}',
              trailing: p.id == app.pets.active?.id ? PPIcon(PPIcons.check, color: c.ink) : null,
              onTap: () {
                app.pets.select(p.id);
                Navigator.pop(ctx);
              },
            ),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: PPButton('Add a pet', kind: PPButtonKind.secondary, icon: PPIcons.plus, height: 44, onTap: () {
              Navigator.pop(ctx);
              Navigator.pushNamed(context, Routes.petBasics);
            }),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: PPButton('Settings', kind: PPButtonKind.outline, icon: PPIcons.sliders, height: 44, onTap: () {
              Navigator.pop(ctx);
              Navigator.pushNamed(context, Routes.settings);
            }),
          ),
        ]),
      ]);
    });
  }

  // ------------------------------------------------------------------ hero
  String _line(AppServices app, Pet pet) {
    if (_night) return _nightLines[_taps % _nightLines.length];
    if (_taps > 0) return _petLines[(_taps - 1) % _petLines.length];
    // the pet nudges about the next thing on today's care list (the headline already says how it is)
    final tasks = app.health.careTasks(pet.id);
    final next = tasks.where((t) => !t.done).firstOrNull;
    if (tasks.isNotEmpty && next == null) return 'All done today. Best human ever!';
    if (next == null) return _petLines[0];
    final y = DateTime.now().subtract(const Duration(days: 1));
    final walks = app.health.eventsOn(pet.id, y).where((e) => e.kind == 'walk').length;
    return switch (next.kind) {
      'walk' => walks >= 2 ? '${_numWords[math.min(walks, 6)]} walks yesterday. Another?' : 'Walk time?',
      'food' => '${next.label} time? I\'m hungry.',
      'water' => 'Fresh water, please?',
      'play' => 'Play with me?',
      'med' => 'Don\'t forget my ${next.label.toLowerCase()}.',
      'groom' => 'Brush me?',
      'teeth' => 'Teeth time. Ugh.',
      'litter' => 'Clean my litter, please?',
      _ => '${next.label}?',
    };
  }

  Widget _hero(AppServices app, Pet pet, int wellness) {
    // Yolk card, the same yellow as the Ask Petlee card (2026-12-14), in light and dark mode
    const cardBg = PPColors.yolk;
    const ink = PPColors.onYolk;
    const sub = Color(0xFF4F3F14);
    final streak = app.health.streak(pet.id);
    final line = _line(app, pet);
    final photo = pet.photoPath;
    // a see-through sticker (AI cartoon, cut-out or sample pet) rises over the top of the card
    final popOut = photo != null && (isAppPicture(photo) || isCutout(photo));
    final cardW = MediaQuery.sizeOf(context).width - 40; // PPTabPage has 20 pt side padding
    final popSize = math.min(176.0, cardW * .48);
    // keep the bubble and the chip off the pet, whatever sticker it is: read where the sticker's
    // picture really is (once per sticker) and stop short of it; until then, stay out of its whole box
    final sticker = stickerIdOf(photo);
    if (sticker != null && !StickerShape.known(sticker) && StickerLibrary.instance.fileFor(sticker) != null) {
      StickerShape.load(sticker).then((shape) {
        if (shape != null && mounted) setState(() {});
      });
    }
    final shape = sticker == null ? null : StickerShape.of(sticker);
    final ts = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.15);
    const cardH = 196.0, gap = 10.0, side = 16.0;
    final boxLeft = cardW + 4 - popSize, boxTop = cardH + 4 - popSize; // the sticker's box (right: -4, bottom: -4)
    // the right edge something may reach, for card rows top..bottom
    double edge(double top, double bottom) {
      if (!popOut) return 150 - gap; // the drawn avatar fills from 150 pt to the right edge
      if (shape == null) return boxLeft - gap;
      final l = shape.leftBetween((top - boxTop) / popSize, (bottom - boxTop) / popSize) ?? shape.leftBetween(0, 1) ?? 0;
      return boxLeft + popSize * l - gap;
    }

    const bubbleTop = 22.0;
    final bubbleRight = edge(bubbleTop - 6, bubbleTop + 20 + 3 * ts.scale(19.5) + 6);
    final chipH = 12 + math.max(32.0, ts.scale(19));
    final chipRight = edge(cardH - side - chipH - 6, cardH - side + 6);
    // the chip says as much as fits: with the streak, without it, or just the number
    final chipStyle = PPText.text(14, weight: 600, color: ink);
    double textW(String t) => (TextPainter(text: TextSpan(text: t, style: chipStyle), textScaler: ts, textDirection: TextDirection.ltr)..layout()).width;
    final chipRoom = chipRight - side - (6 + 32 + 8 + 4 + 14 + 12);
    final longLabel = 'Wellness · $streak-day streak';
    final chipLabel = streak > 0 && textW(longLabel) <= chipRoom ? longLabel : (textW('Wellness') <= chipRoom ? 'Wellness' : null);

    final hero = PPTap(
      onTap: _pet,
      semanticLabel: 'Pet ${pet.name}',
      child: LivelyPet(key: ValueKey('${pet.id}|$photo'), hops: _taps, child: HeroPetPhoto(pet: pet, height: popOut ? popSize : 220, mood: _night ? 'sleepy' : 'bright')),
    );
    // the roaming pet can stand on top of the banner, but not inside it (that is the big pet's
    // place) or squeezed in just below it
    return PetPerch(solid: true, child: NoPetPerches(child: MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: ts),
      child: ClipPath(
      clipper: const OpenTopCardClipper(),
      child: Container(
      height: cardH,
      decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(20)),
      child: Stack(clipBehavior: Clip.none, children: [
        // soft light in the top corner, like the Ask Petlee card
        Positioned(
          left: -60,
          top: -80,
          child: IgnorePointer(
            child: Container(
              width: 220,
              height: 220,
              decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [Colors.white.withValues(alpha: .38), Colors.white.withValues(alpha: 0)])),
            ),
          ),
        ),
        // the pet talks: the bubble sits by its head, its pointed corner towards the pet. It is drawn
        // under the pet, so when the pet leans in for a moment it goes in front, never hidden
        Positioned(
          right: cardW - bubbleRight,
          top: bubbleTop,
          child: ConstrainedBox(
            key: const Key('home-bubble'),
            constraints: BoxConstraints(maxWidth: math.max(80, bubbleRight - side)),
            child: AnimatedSwitcher(
              duration: PPMotion.reduced(context) ? Duration.zero : const Duration(milliseconds: 260),
              child: Container(
                key: ValueKey(line),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFDFBF7),
                  borderRadius: const BorderRadius.only(topLeft: Radius.circular(18), topRight: Radius.circular(18), bottomLeft: Radius.circular(18), bottomRight: Radius.circular(4)),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .06), blurRadius: 8, offset: const Offset(0, 2))],
                ),
                child: Text(line, maxLines: 3, overflow: TextOverflow.ellipsis, style: PPText.text(15, weight: 500, height: 19.5, color: ink)),
              ),
            ),
          ),
        ),
        if (popOut)
          // the pet's head rises above the card and its side tucks past the right edge; smaller on narrow phones
          Positioned(right: -4, bottom: -4, width: popSize, height: popSize, child: hero)
        else
          Positioned(left: 150, right: 0, top: 0, bottom: -26, child: hero),
        // wellness as a small chip: tap to see the logs it comes from
        Positioned(
          left: side,
          bottom: side,
          child: PPTap(
            onTap: () => Navigator.pushNamed(context, Routes.healthLog),
            semanticLabel: 'Wellness $wellness out of 100${streak > 0 ? ', $streak-day streak' : ''}',
            child: Container(
              key: const Key('home-chip'),
              padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
              decoration: BoxDecoration(color: const Color(0xFFFDFBF7).withValues(alpha: .78), borderRadius: BorderRadius.circular(999)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(color: ink, shape: BoxShape.circle),
                  child: Text('$wellness', style: PPText.number(13.5, weight: 700, color: cardBg)),
                ),
                if (chipLabel != null) ...[
                  const SizedBox(width: 8),
                  Text(chipLabel, maxLines: 1, style: chipStyle),
                ],
                const SizedBox(width: 4),
                PPIcon(PPLineIcons.chev, size: 14, color: sub),
              ]),
            ),
          ),
        ),
        Positioned.fill(child: IgnorePointer(child: _heartsLayer())),
      ]),
      ),
    ))));
  }

  Widget _heartsLayer() => AnimatedBuilder(
        animation: _hearts,
        builder: (_, _) {
          final t = _hearts.value;
          if (t == 0 || t == 1) return const SizedBox.shrink();
          return Stack(clipBehavior: Clip.none, children: [
            for (var i = 0; i < 6; i++)
              () {
                final p = ((t - i * .05) / .8).clamp(0.0, 1.0);
                return Positioned(
                  left: 210 + (i * 37) % 100 + (i.isOdd ? 1 : -1) * (8 + i * 4.0) * p,
                  top: 150 - 120 * Curves.easeOut.transform(p),
                  child: Opacity(opacity: (1 - p).clamp(0, 1), child: Transform.scale(scale: .6 + .6 * p, child: PPIcon(PPIcons.heart, size: 20, color: const Color(0xFFC8553D)))),
                );
              }(),
          ]);
        },
      );

  // ------------------------------------------------------------------ today's care
  static String _short(String label) {
    final w = label.trim().split(RegExp(r'\s+'));
    if (label.length <= 9 || w.length < 2) return label;
    final last = w.last;
    return last[0].toUpperCase() + last.substring(1);
  }

  static String _careIcon(String kind) => switch (kind) {
        'walk' => PPSolidIcons.paw,
        'food' => PPSolidIcons.bowl,
        'water' => PPSolidIcons.drop,
        'groom' => PPSolidIcons.scissors,
        'play' => PPSolidIcons.bone,
        'litter' => PPSolidIcons.litter,
        'teeth' => PPSolidIcons.tooth,
        'med' => PPSolidIcons.pill,
        _ => PPSolidIcons.checkCircle,
      };

  Widget _care(AppServices app, Pet pet) {
    final c = context.pp;
    final tasks = app.health.careTasks(pet.id).take(4).toList();
    final done = tasks.where((t) => t.done).length;
    return PPCard(
      padding: const EdgeInsets.all(14),
      child: Column(children: [
        Row(children: [
          Expanded(child: Text("Today's care", style: PPText.h4.copyWith(color: c.ink))),
          Text.rich(TextSpan(children: [
            TextSpan(text: '$done of ${tasks.length}', style: PPText.text(12, weight: 700, color: c.ink)),
            TextSpan(text: ' done', style: PPText.xs.copyWith(color: c.muted)),
          ])),
        ]),
        const SizedBox(height: 12),
        if (tasks.isEmpty)
          PPTap(
            onTap: () => Navigator.pushNamed(context, Routes.careTasks),
            child: Text('Add daily care tasks', style: PPText.sm.copyWith(color: c.ink2, decoration: TextDecoration.underline)),
          )
        else
          Row(children: [
            for (final (i, t) in tasks.indexed) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(child: _careTile(pet, t.id, _short(t.label), _careIcon(t.kind), t.done)),
            ],
          ]),
      ]),
    );
  }

  Widget _careTile(Pet pet, String id, String label, String icon, bool on) {
    final c = context.pp;
    final fg = on ? c.btnFg : c.ink;
    return PPTap(
      onTap: () => context.appRead.health.toggleCare(pet.id, id),
      semanticLabel: '$label${on ? ', done' : ''}',
      selected: on,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.fromLTRB(2, 12, 2, 10),
        decoration: BoxDecoration(color: on ? c.btn : c.soft, borderRadius: BorderRadius.circular(16)),
        child: Column(children: [
          PPIcon(on ? PPSolidIcons.check : icon, size: 24, color: fg),
          const SizedBox(height: 7),
          Text(label, style: PPText.text(12.5, weight: 600, color: fg), maxLines: 1, overflow: TextOverflow.ellipsis),
        ]),
      ),
    );
  }

  // ------------------------------------------------------------------ coming up
  (String, Color) _remIcon(String kind) {
    final c = context.pp;
    return switch (kind) {
      'nail' => (PPIcons.scissors, c.amber),
      'flea' => (PPIcons.shield, c.sage),
      'vaccine' => (PPIcons.syringe, c.sky),
      'heartworm' => (PPIcons.heart, c.clay),
      'worm' || 'med' => (PPIcons.pill, c.clay),
      'dental' => (PPIcons.brush, c.sky),
      'checkup' => (PPIcons.cal, c.moss),
      _ => (PPIcons.bell, c.amber),
    };
  }

  String _dueText(DateTime d) {
    final n = Fmt.daysUntil(d);
    final day = '${Fmt.weekday(d)}, ${Fmt.date(d)}';
    if (n < 0) return '${n == -1 ? 'Was due yesterday' : 'Was due ${-n} days ago'} · ${Fmt.date(d)}';
    if (n == 0) return 'Today${d.hour != 0 ? ' · ${Fmt.time(d)}' : ''}';
    if (n == 1) return 'Tomorrow · $day';
    return '$day · in $n days';
  }

  Widget _comingUp(AppServices app, Pet pet) {
    final c = context.pp;
    final items = app.health.upcoming(pet.id, limit: 3);
    if (items.isEmpty) return PPCard(child: PPEmpty('Nothing due for ${pet.name}. Nice work!'));
    return PPGroup(children: [
      for (final r in items)
        () {
          final overdue = Fmt.daysUntil(r.due) < 0;
          final (icon, color) = _remIcon(r.kind);
          return PPListRow(
            leading: PPIconBox(icon, background: c.soft, color: color),
            title: r.title,
            subtitle: _dueText(r.due),
            trailing: overdue ? PPBadge.warn(context, 'Overdue') : null,
            chevron: !overdue,
            onTap: () => Navigator.pushNamed(context, Routes.reminder, arguments: r.id),
          );
        }(),
    ]);
  }

  // ------------------------------------------------------------------ weight + spend
  Widget _bento(AppServices app, Pet pet) {
    final c = context.pp;
    final unit = app.account.weightUnit;
    final weights = app.health.weights(pet.id);
    final kg = weights.lastOrNull?.kg ?? pet.weightKg;
    final w = kg == null ? null : Fmt.weight(kg, unit).split(' ');
    final spark = [for (final e in weights.skip(math.max(0, weights.length - 8))) e.kg];

    final now = DateTime.now();
    final cur = app.currency;
    final spent = app.money.spentThisMonth();
    final budget = app.money.monthlyBudget;
    final whole = Fmt.money(spent.truncate(), cur, whole: true);
    final cents = ((spent - spent.truncate()) * 100).round().toString().padLeft(2, '0');
    final dark = c.isDark;
    final inkBg = dark ? c.soft : c.btn;
    final inkFg = dark ? c.ink : c.btnFg;

    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
          child: PPCard(
            onTap: () => Navigator.pushNamed(context, Routes.weight),
            semanticLabel: 'Weight',
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Weight', style: PPText.xs.copyWith(color: c.muted)),
              const SizedBox(height: 4),
              Text.rich(TextSpan(children: [
                TextSpan(text: w?.first ?? '—', style: PPText.number(26, color: c.ink)),
                if (w != null && w.length > 1) TextSpan(text: ' ${w[1]}', style: PPText.text(14, color: c.muted)),
              ])),
              const SizedBox(height: 8),
              if (spark.length >= 2) Sparkline(values: spark, color: c.moss) else Text('Add a weigh-in', style: PPText.xs.copyWith(color: c.muted)),
            ]),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: PPCard(
            color: inkBg,
            border: dark ? c.line2 : null,
            onTap: () => _go(AppTab.money),
            semanticLabel: '${_monthsLong[now.month - 1]} spend',
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${_monthsLong[now.month - 1]} spend', style: PPText.xs.copyWith(color: inkFg.withValues(alpha: .72))),
              const SizedBox(height: 4),
              Text.rich(TextSpan(children: [
                TextSpan(text: whole, style: PPText.number(26, color: inkFg)),
                TextSpan(text: '.$cents', style: PPText.text(14, color: inkFg.withValues(alpha: .6))),
              ])),
              const SizedBox(height: 12),
              if (budget != null && budget > 0) ...[
                PPProgressBar(value: (spent / budget).clamp(0, 1), color: PPColors.yolk, background: dark ? c.line : Colors.white.withValues(alpha: .15), height: 6),
                const SizedBox(height: 6),
                Text(
                  spent <= budget ? '${Fmt.money(budget - spent, cur)} left of ${Fmt.money(budget, cur, whole: true)}' : '${Fmt.money(spent - budget, cur)} over ${Fmt.money(budget, cur, whole: true)}',
                  style: PPText.xs.copyWith(color: inkFg.withValues(alpha: .72)),
                ),
              ] else
                Text('No monthly budget yet', style: PPText.xs.copyWith(color: inkFg.withValues(alpha: .72))),
            ]),
          ),
        ),
      ]),
    );
  }
}
