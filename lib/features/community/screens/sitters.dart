import 'dart:async';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/avatar/pet_avatar.dart';
import '../../../core/format.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/pets_store.dart';
import '../community_store.dart';
import '../widgets/common.dart';

String _range(DateTime a, DateTime b) => isSameDay(a, b) ? Fmt.dayLabel(a) : '${Fmt.date(a)} to ${Fmt.date(b)}';
bool isSameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

(String, Color, Color) _jobStatus(BuildContext context, String s) {
  final c = context.pp;
  return switch (s) {
    'requested' => ('Waiting for sitter', c.amberSoft, c.amberText),
    'accepted' => ('Booked', c.tanSoft, c.tanText),
    'active' => ('Happening now', c.leafSoft, c.leaf),
    'done' => ('Finished', c.ground, c.ink2),
    _ => ('Cancelled', c.redSoft, c.redText),
  };
}

String _jobIcon(String k) => switch (k) {
      'food' => PPIcons.food,
      'walk' => PPIcons.walk,
      'water' => PPIcons.water,
      'play' => PPIcons.heart,
      'photo' => PPIcons.camera,
      'home' => PPIcons.house,
      'pin' => PPIcons.pin,
      _ => PPIcons.check,
    };

// ------------------------------------------------------------------ list

/// Sitters near you, your bookings, and "become a sitter".
class SittersScreen extends StatefulWidget {
  const SittersScreen({super.key});
  @override
  State<SittersScreen> createState() => _SittersScreenState();
}

class _SittersScreenState extends State<SittersScreen> {
  String _filter = 'all';

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final store = app.community;
    final jobs = store.activeJobs;
    final list = store.sittersFor(service: _filter);
    final appl = store.application;
    return PPSubPage(
      title: 'Pet sitters',
      subtitle: 'Walkers and sitters near you',
      children: [
        if (jobs.isNotEmpty) ...[
          const PPSectionHeader('Your bookings'),
          PPCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(children: [
              for (var i = 0; i < jobs.length; i++)
                Builder(builder: (context) {
                  final j = jobs[i];
                  final st = _jobStatus(context, j.status);
                  return PPListRow(
                    divider: i > 0,
                    onTap: () => Navigator.pushNamed(context, Routes.sitterJob, arguments: j.id),
                    leading: PPIconBox(j.isWalk ? PPIcons.walk : PPIcons.house, background: st.$2, color: st.$3),
                    title: '${j.service} · ${j.petNames}',
                    subtitle: '${store.sitter(j.sitterId)?.name ?? ''} · ${_range(j.from, j.to)}',
                    trailing: PPBadge(st.$1, background: st.$2, color: st.$3, height: 24),
                  );
                }),
            ]),
          ),
        ],
        SizedBox(
          height: 42,
          child: ListView(scrollDirection: Axis.horizontal, clipBehavior: Clip.none, children: [
            for (final s in ['all', ...CommunityStore.services]) ...[
              PPChip(s == 'all' ? 'All' : s, selected: _filter == s, expand: false, onTap: () => setState(() => _filter = s)),
              const SizedBox(width: 8),
            ],
          ]),
        ),
        if (list.isEmpty) const PPEmpty('No sitters offer this nearby yet.'),
        for (var i = 0; i < list.length; i++) PPEnter(index: i.clamp(0, 5), child: _SitterCard(s: list[i])),
        PPCard(
          onTap: () => Navigator.pushNamed(context, Routes.sitterApply),
          semanticLabel: 'Become a sitter',
          child: Row(children: [
            PPIconBox(PPIcons.hand, background: c.leafSoft, color: c.leaf),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(appl == null ? 'Become a sitter' : 'Your sitter profile', style: PPText.bodyStrong.copyWith(color: c.ink)),
                Text(appl == null ? 'Earn by caring for pets near you' : (appl.status == 'approved' ? 'Live and visible to neighbours' : 'We\'re checking your ID'), style: PPText.caption.copyWith(color: c.muted)),
              ]),
            ),
            PPIcon(PPIcons.chev, size: 18, color: c.muted),
          ]),
        ),
        Text('Every sitter\'s ID is checked. Demo bookings, no real payments.', textAlign: TextAlign.center, style: PPText.caption.copyWith(color: c.muted)),
      ],
    );
  }
}

class _SitterCard extends StatelessWidget {
  const _SitterCard({required this.s});
  final Sitter s;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final price = CommunityStore.localPrice(s.priceUsd, app.region);
    return PPCard(
      onTap: () => Navigator.pushNamed(context, Routes.sitter, arguments: s.id),
      semanticLabel: s.name,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          PersonAvatar(s.initials, color: hexColor(s.color), size: 52),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.name, style: PPText.bodyStrong.copyWith(color: c.ink)),
              Text(s.services.join(' · '), style: PPText.caption.copyWith(color: c.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          ),
          PPBadge('ID checked', background: c.leafSoft, color: c.leaf, icon: PPIcons.check, height: 24),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          PPIcon(PPIcons.star, size: 15, color: const Color(0xFFE0A21B)),
          const SizedBox(width: 4),
          Text('${s.rating.toStringAsFixed(1)} · ${s.jobs} jobs', style: PPText.text(14, weight: 700, color: c.ink2)),
          const SizedBox(width: 12),
          PPIcon(PPIcons.pin, size: 15, color: c.ink2),
          const SizedBox(width: 4),
          Expanded(child: Text(distLabel(context, s.distKm), style: PPText.text(14, weight: 700, color: c.ink2))),
          Text('${Fmt.money(price, app.currency, whole: true)} / ${s.per}', style: PPText.number(16, color: c.ink)),
        ]),
      ]),
    );
  }
}

// ------------------------------------------------------------------ profile

/// A sitter's profile. Args: String sitterId.
class SitterScreen extends StatelessWidget {
  const SitterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final store = app.community;
    final s = store.sitter(routeArg(context));
    if (s == null) return const PPSubPage(title: 'Sitter', children: [PPEmpty('This sitter is not available.')]);
    final price = CommunityStore.localPrice(s.priceUsd, app.region);
    return PPSubPage(
      title: s.name,
      bottom: Row(children: [
        PPIconButton(PPIcons.msg, label: 'Message ${s.firstName}', size: 56, square: true, background: c.surface, onTap: () {
          final t = store.threadFor(type: 'sitter', peerId: s.id, peerName: s.name, about: app.pets.active?.name ?? '');
          Navigator.pushNamed(context, Routes.thread, arguments: t.id);
        }),
        const SizedBox(width: 10),
        Expanded(child: PPButton('Book ${s.firstName}', onTap: () => Navigator.pushNamed(context, Routes.sitterBook, arguments: s.id))),
      ]),
      children: [
        PPEnter(
          child: PPCard(
            radius: 26,
            padding: const EdgeInsets.all(20),
            child: Column(children: [
              PersonAvatar(s.initials, color: hexColor(s.color), size: 84),
              const SizedBox(height: 10),
              Text(s.name, style: PPText.screenTitle.copyWith(color: c.ink)),
              const SizedBox(height: 4),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Stars(s.rating),
                const SizedBox(width: 6),
                Flexible(child: Text('${s.rating.toStringAsFixed(1)} · ${s.jobs} jobs · ${s.area}', style: PPText.caption.copyWith(color: c.ink2), maxLines: 1, overflow: TextOverflow.ellipsis)),
              ]),
              const SizedBox(height: 12),
              Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: [
                PPBadge('ID checked', background: c.leafSoft, color: c.leaf, icon: PPIcons.shield, height: 26),
                PPBadge('Live updates', background: c.tanSoft, color: c.tanText, icon: PPIcons.camera, height: 26),
                PPBadge('${s.years} ${s.years == 1 ? 'yr' : 'yrs'} on PawPilot', background: c.ground, color: c.ink2, height: 26),
              ]),
              const SizedBox(height: 14),
              Text(s.about, textAlign: TextAlign.center, style: PPText.body.copyWith(color: c.ink)),
            ]),
          ),
        ),
        PPCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(children: [
            PPListRow(divider: false, leading: PPIconBox(PPIcons.card, background: c.ground, color: c.ink2), title: '${Fmt.money(price, app.currency, whole: true)} per ${s.per}', subtitle: 'Paid after the booking ends'),
            PPListRow(leading: PPIconBox(PPIcons.walk, background: c.ground, color: c.ink2), title: 'Services', subtitle: s.services.join(', ')),
            PPListRow(leading: PPIconBox(PPIcons.paw, background: c.ground, color: c.ink2), title: 'Looks after', subtitle: s.species.map(speciesLabel).join(', ')),
            PPListRow(leading: PPIconBox(PPIcons.clock, background: c.ground, color: c.ink2), title: 'Usually replies', subtitle: 'In ${s.repliesIn}'),
            PPListRow(leading: PPIconBox(PPIcons.pin, background: c.ground, color: c.ink2), title: s.area, subtitle: '${distLabel(context, s.distKm)} from you'),
          ]),
        ),
        const PPSectionHeader('Reviews'),
        if (s.reviews.isEmpty)
          const PPEmpty('New on PawPilot. No reviews yet.')
        else
          for (final r in s.reviews)
            PPCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(r.by, style: PPText.bodyStrong.copyWith(color: c.ink))),
                  Stars(r.stars.toDouble(), size: 13),
                ]),
                const SizedBox(height: 4),
                Text(r.text, style: PPText.text(15, color: c.ink2)),
                const SizedBox(height: 4),
                Text(Fmt.ago(r.t), style: PPText.caption.copyWith(color: c.muted, fontSize: 12)),
              ]),
            ),
        Center(child: PPTap(onTap: () => showReportSheet(context, kind: 'sitter', ref: s.id), semanticLabel: 'Report this sitter', child: Text('Report this sitter', style: PPText.label.copyWith(color: c.muted)))),
      ],
    );
  }
}

// ------------------------------------------------------------------ booking

/// Book a sitter: service, pet, dates, notes, demo payment. Args: String sitterId.
class SitterBookScreen extends StatefulWidget {
  const SitterBookScreen({super.key});
  @override
  State<SitterBookScreen> createState() => _SitterBookScreenState();
}

class _SitterBookScreenState extends State<SitterBookScreen> {
  String? _service;
  final Set<String> _pets = {};
  late DateTime _from, _to;
  final _notes = TextEditingController();
  bool _init = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    final app = context.appRead;
    final s = app.community.sitter(routeArg(context));
    final t = DateTime.now();
    _from = _to = DateTime(t.year, t.month, t.day).add(const Duration(days: 1));
    if (s != null) {
      _service = s.services.first;
      final ok = app.pets.pets.where((p) => s.species.contains(p.species)).toList();
      final pick = ok.where((p) => p.id == app.pets.activeId).firstOrNull ?? ok.firstOrNull;
      if (pick != null) _pets.add(pick.id);
      if (_service == 'Overnight sitting') _to = _from.add(const Duration(days: 1));
    }
  }

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _confirm(Sitter s, List<Pet> pets, double total) async {
    final app = context.appRead;
    if (pets.isEmpty) return toastPP(context, 'Choose at least one pet');
    final ok = await showPPSheet<bool>(
      context,
      title: 'Confirm booking',
      builder: (ctx) {
        final c = ctx.pp;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PPCard(
            color: c.soft,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('$_service with ${s.firstName}', style: PPText.bodyStrong.copyWith(color: c.ink)),
              Text('${pets.map((p) => p.name).join(' & ')} · ${_range(_from, _to)}', style: PPText.caption.copyWith(color: c.muted)),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: Text('Total', style: PPText.label.copyWith(color: c.ink))),
                Text(Fmt.money(total, app.currency), style: PPText.number(22, color: c.ink)),
              ]),
            ]),
          ),
          const SizedBox(height: 12),
          Row(children: [
            PPIconBox(PPIcons.card, background: c.ground, color: c.ink2, size: 36, iconSize: 18),
            const SizedBox(width: 10),
            Expanded(child: Text('Visa •••• 4242', style: PPText.bodyStrong.copyWith(color: c.ink))),
            PPBadge('DEMO', background: c.amberSoft, color: c.amberText, height: 22),
          ]),
          const SizedBox(height: 10),
          Text('This is a demo: nothing is charged. In real use you\'d pay after the booking ends, with free cancellation up to 24 hours before.', style: PPText.caption.copyWith(color: c.muted)),
          const SizedBox(height: 16),
          PPButton('Confirm and send request', onTap: () => Navigator.pop(ctx, true)),
          const SizedBox(height: 8),
          PPButton('Not now', kind: PPButtonKind.secondary, onTap: () => Navigator.pop(ctx, false)),
        ]);
      },
    );
    if (ok != true || !mounted) return;
    final j = app.community.book(sitterId: s.id, pets: pets, service: _service!, from: _from, to: _to, price: total, currency: app.currency, notes: _notes.text);
    toastPP(context, 'Request sent. ${s.firstName} usually replies in ${s.repliesIn}.');
    Navigator.pushReplacementNamed(context, Routes.sitterJob, arguments: j.id);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final s = app.community.sitter(routeArg(context));
    if (s == null) return const PPSubPage(title: 'Book', children: [PPEmpty('This sitter is not available.')]);
    final unitPrice = CommunityStore.localPrice(s.priceUsd, app.region);
    final units = CommunityStore.units(_service!, _from, _to);
    final pets = app.pets.pets.where((p) => _pets.contains(p.id)).toList();
    final total = unitPrice * units * (pets.isEmpty ? 1 : pets.length.clamp(1, 2) == 2 ? 1.5 : 1);
    final unitWord = _service == 'Overnight sitting' ? 'night' : (_service == 'Dog walking' ? 'walk' : (_service == 'Drop-in visits' ? 'visit' : 'day'));
    final today = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    return PPSubPage(
      title: 'Book ${s.firstName}',
      bottom: PPButton('Request · ${Fmt.money(total, app.currency)}', onTap: () => _confirm(s, pets, total)),
      children: [
        Text('Service', style: PPText.label.copyWith(color: c.ink)),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final x in s.services)
            PPChip(x, selected: _service == x, expand: false, onTap: () => setState(() {
                  _service = x;
                  if (x == 'Overnight sitting' && !_to.isAfter(_from)) _to = _from.add(const Duration(days: 1));
                })),
        ]),
        Text('Which pet?', style: PPText.label.copyWith(color: c.ink)),
        Wrap(spacing: 10, runSpacing: 10, children: [
          for (final p in app.pets.pets)
            Builder(builder: (context) {
              final ok = s.species.contains(p.species);
              final on = _pets.contains(p.id);
              return Opacity(
                opacity: ok ? 1 : .45,
                child: PPTap(
                  onTap: ok ? () => setState(() => on ? _pets.remove(p.id) : _pets.add(p.id)) : () => toastPP(context, '${s.firstName} doesn\'t look after ${p.speciesLabel.toLowerCase()}s'),
                  selected: on,
                  semanticLabel: p.name,
                  child: AnimatedContainer(
                    duration: PPMotion.select,
                    padding: const EdgeInsets.fromLTRB(4, 4, 14, 4),
                    decoration: BoxDecoration(color: on ? c.ink : c.surface, borderRadius: BorderRadius.circular(999)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      PetAvatar(spec: p.avatar, size: 36, background: colorHex(c.ground), animate: false, label: p.name),
                      const SizedBox(width: 8),
                      Text(p.name, style: PPText.text(15, weight: 700, color: on ? c.onInk : c.ink)),
                    ]),
                  ),
                ),
              );
            }),
        ]),
        Text(_service == 'Overnight sitting' ? 'Check-in' : 'From', style: PPText.label.copyWith(color: c.ink)),
        _DateStrip(
          first: today,
          selected: _from,
          onPick: (d) => setState(() {
            _from = d;
            if (_to.isBefore(_from) || (_service == 'Overnight sitting' && !_to.isAfter(_from))) _to = _service == 'Overnight sitting' ? d.add(const Duration(days: 1)) : d;
          }),
        ),
        Text(_service == 'Overnight sitting' ? 'Check-out' : 'To', style: PPText.label.copyWith(color: c.ink)),
        _DateStrip(first: _service == 'Overnight sitting' ? _from.add(const Duration(days: 1)) : _from, selected: _to, onPick: (d) => setState(() => _to = d)),
        PPField(label: 'Notes for ${s.firstName}', controller: _notes, maxLines: 3, hint: 'Feeding, medicines, walk routine…'),
        PPCard(
          child: Column(children: [
            Row(children: [
              Expanded(child: Text('${Fmt.money(unitPrice, app.currency)} × $units $unitWord${units == 1 ? '' : 's'}${pets.length > 1 ? ' · 2 pets' : ''}', style: PPText.text(15, color: c.ink2))),
              Text(Fmt.money(total, app.currency), style: PPText.text(15, weight: 700, color: c.ink)),
            ]),
            Divider(height: 20, color: c.line),
            Row(children: [
              Expanded(child: Text('Total', style: PPText.bodyStrong.copyWith(color: c.ink))),
              Text(Fmt.money(total, app.currency), style: PPText.number(22, color: c.ink)),
            ]),
            const SizedBox(height: 6),
            Text('Paid after the booking ends. Free cancellation up to 24 hours before.', style: PPText.caption.copyWith(color: c.muted)),
          ]),
        ),
      ],
    );
  }
}

class _DateStrip extends StatelessWidget {
  const _DateStrip({required this.first, required this.selected, required this.onPick});
  final DateTime first, selected;
  final ValueChanged<DateTime> onPick;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return SizedBox(
      height: 70,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: 21,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final d = first.add(Duration(days: i));
          final on = isSameDay(d, selected);
          return PPTap(
            onTap: () => onPick(d),
            selected: on,
            semanticLabel: Fmt.dayLabel(d),
            child: AnimatedContainer(
              duration: PPMotion.select,
              width: 54,
              decoration: BoxDecoration(color: on ? c.ink : c.surface, borderRadius: BorderRadius.circular(16)),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(Fmt.weekday(d), style: PPText.caption.copyWith(color: on ? c.onInk : c.muted, fontSize: 12)),
                Text('${d.day}', style: PPText.number(20, color: on ? c.onInk : c.ink)),
                Text(Fmt.monthName(d.month), style: PPText.caption.copyWith(color: on ? c.onInk : c.muted, fontSize: 11)),
              ]),
            ),
          );
        },
      ),
    );
  }
}

// ------------------------------------------------------------------ live job

/// A booking: status, live walk map, photo updates and chat link. Args: String jobId.
class SitterJobScreen extends StatefulWidget {
  const SitterJobScreen({super.key});
  @override
  State<SitterJobScreen> createState() => _SitterJobScreenState();
}

class _SitterJobScreenState extends State<SitterJobScreen> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    // Demo live timeline: a new update every few seconds while this screen is open.
    _timer = Timer.periodic(const Duration(seconds: 7), (_) {
      if (!mounted) return;
      final store = context.appRead.community;
      final id = routeArg(context);
      final j = store.job(id);
      if (j?.status == 'active') {
        store.tickJob(id);
        setState(() {}); // refresh the walk progress
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _rate(SitterJob j, Sitter s) async {
    var stars = 5;
    final note = TextEditingController();
    final ok = await showPPSheet<bool>(
      context,
      title: 'Rate ${s.firstName}',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 1; i <= 5; i++)
              PPTap(
                onTap: () => set(() => stars = i),
                semanticLabel: '$i stars',
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: PPIcon(i <= stars ? PPIcons.star.replaceFirst('fill="none"', 'fill="currentColor"') : PPIcons.star, size: 36, color: const Color(0xFFE0A21B)),
                ),
              ),
          ]),
          const SizedBox(height: 12),
          PPField(controller: note, hint: 'What went well? (optional)', maxLines: 3),
          const SizedBox(height: 16),
          PPButton('Send rating', onTap: () => Navigator.pop(ctx, true)),
        ]),
      ),
    );
    if (ok == true && mounted) {
      final app = context.appRead;
      app.community.rateJob(j.id, stars, text: note.text.trim(), by: app.account.firstName);
      toastPP(context, 'Thanks! You gave ${s.firstName} $stars stars');
    }
    note.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final store = app.community;
    final j = store.job(routeArg(context));
    final s = store.sitter(j?.sitterId);
    if (j == null || s == null) return const PPSubPage(title: 'Booking', children: [PPEmpty('We couldn\'t find this booking.')]);
    final st = _jobStatus(context, j.status);
    final pet = j.petIds.map(app.pets.byId).whereType<Pet>().firstOrNull;
    final walking = j.status == 'active' && j.isWalk && j.walkStart != null;
    Widget? bottom;
    if (j.status == 'accepted') {
      bottom = PPButton(j.isWalk ? 'Demo: start the walk now' : 'Demo: start the booking now', kind: PPButtonKind.strong, onTap: () => store.startJob(j.id));
    } else if (j.status == 'active') {
      bottom = PPButton('Finish and pay ${Fmt.money(j.price, j.currency)}', onTap: () async {
        if (await confirmPP(context, title: 'Finish the booking?', message: 'Demo payment: nothing is charged.', confirm: 'Finish and pay')) {
          store.finishJob(j.id);
          if (context.mounted) toastPP(context, 'Paid ${Fmt.money(j.price, j.currency)} (demo)');
        }
      });
    } else if (j.status == 'done' && j.rated == 0) {
      bottom = PPButton('Rate ${s.firstName}', icon: PPIcons.star, onTap: () => _rate(j, s));
    }
    return PPSubPage(
      title: j.service,
      subtitle: _range(j.from, j.to),
      bottom: bottom,
      children: [
        PPCard(
          child: Row(children: [
            PersonAvatar(s.initials, color: hexColor(s.color), size: 52),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.name, style: PPText.bodyStrong.copyWith(color: c.ink)),
                Text('${j.petNames} · ${_range(j.from, j.to)}', style: PPText.caption.copyWith(color: c.muted)),
                const SizedBox(height: 6),
                PPBadge(st.$1, background: st.$2, color: st.$3, height: 24),
              ]),
            ),
            PPPillButton('Message', icon: PPIcons.msg, onTap: () {
              final t = store.threadFor(type: 'sitter', peerId: s.id, peerName: s.name, about: j.petNames);
              Navigator.pushNamed(context, Routes.thread, arguments: t.id);
            }),
          ]),
        ),
        if (walking)
          PPCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Ping(color: c.red, child: Container(width: 10, height: 10, decoration: BoxDecoration(color: c.red, shape: BoxShape.circle))),
                const SizedBox(width: 8),
                Expanded(child: Text('Live walk', style: PPText.headline.copyWith(color: c.ink))),
                Text('${(j.walkProgress * j.walkMins).round()} of ${j.walkMins} min', style: PPText.caption.copyWith(color: c.muted)),
              ]),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: SizedBox(height: 180, child: CustomPaint(painter: _WalkPainter(j.walkProgress, c.isDark ? c.soft : const Color(0xFFDDE7CF), c.isDark ? c.surface : Colors.white, c.tan, c.sky, c.line))),
              ),
              const SizedBox(height: 10),
              PPProgressBar(value: j.walkProgress, color: c.leaf),
              const SizedBox(height: 8),
              Text('${distLabel(context, (j.walkProgress * 2.4 * 10).round() / 10 + .01)} walked', style: PPText.caption.copyWith(color: c.ink2)),
            ]),
          ),
        if (j.status == 'requested')
          PPCard(color: c.amberSoft, child: Text('Waiting for ${s.firstName} to accept. You\'ll get a message as soon as they do.', style: PPText.text(15, color: c.amberText))),
        const PPSectionHeader('Updates'),
        if (j.updates.isEmpty)
          const PPEmpty('Photo updates appear here during the booking.')
        else
          PPCard(
            child: Column(children: [
              for (var i = 0; i < j.updates.length; i++)
                PPEnter(
                  key: ValueKey('${j.id}-${j.updates.length - i}'),
                  child: _TimelineRow(u: j.updates[i], last: i == j.updates.length - 1, pet: pet, scene: j.updates.length - i),
                ),
            ]),
          ),
        PPCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(children: [
            PPListRow(divider: false, title: 'Price', subtitle: j.status == 'done' ? 'Paid (demo)' : 'Paid after the booking ends', trailing: Text(Fmt.money(j.price, j.currency), style: PPText.number(18, color: c.ink))),
            PPListRow(title: 'Card', subtitle: j.card),
            if (j.notes.isNotEmpty) PPListRow(title: 'Your notes', subtitle: j.notes),
            if (j.rated > 0) PPListRow(title: 'Your rating', trailing: Stars(j.rated.toDouble())),
          ]),
        ),
        if (j.status == 'requested' || j.status == 'accepted')
          PPButton('Cancel booking', kind: PPButtonKind.danger, onTap: () async {
            if (await confirmPP(context, title: 'Cancel this booking?', message: 'You won\'t be charged.', confirm: 'Cancel booking', danger: true)) {
              store.cancelJob(j.id);
              if (context.mounted) toastPP(context, 'Booking cancelled');
            }
          }),
      ],
    );
  }
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({required this.u, required this.last, required this.pet, required this.scene});
  final JobUpdate u;
  final bool last;
  final Pet? pet;
  final int scene;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Column(children: [
          PPIconBox(_jobIcon(u.icon), background: u.photo ? c.tanSoft : c.leafSoft, color: u.photo ? c.tanText : c.leaf, size: 34, iconSize: 17, radius: 17),
          if (!last) Expanded(child: Container(width: 2, margin: const EdgeInsets.symmetric(vertical: 4), color: c.line)),
        ]),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: last ? 0 : 16, top: 6),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(u.text, style: PPText.text(15, weight: 600, color: c.ink)),
              Text('${Fmt.time(u.t)} · ${Fmt.ago(u.t)}', style: PPText.caption.copyWith(color: c.muted, fontSize: 12)),
              if (u.photo && pet != null) ...[
                const SizedBox(height: 8),
                PetPhoto(spec: pet!.avatar, height: 140, scene: scene, mood: scene.isEven ? 'happy' : 'calm'),
              ],
            ]),
          ),
        ),
      ]),
    );
  }
}

class _WalkPainter extends CustomPainter {
  _WalkPainter(this.pct, this.ground, this.road, this.done, this.dot, this.route);
  final double pct;
  final Color ground, road, done, dot, route;
  static const _pts = [Offset(30, 150), Offset(70, 120), Offset(95, 70), Offset(150, 50), Offset(210, 60), Offset(250, 100), Offset(235, 150), Offset(180, 165), Offset(120, 160), Offset(60, 165), Offset(30, 150)];

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 280, sy = size.height / 200;
    Offset t(Offset p) => Offset(p.dx * sx, p.dy * sy);
    canvas.drawRect(Offset.zero & size, Paint()..color = ground);
    final r = Paint()
      ..color = road
      ..strokeWidth = 8;
    for (final y in [40.0, 110.0, 180.0]) {
      canvas.drawLine(t(Offset(0, y)), t(Offset(280, y)), r);
    }
    for (final x in [60.0, 140.0, 220.0]) {
      canvas.drawLine(t(Offset(x, 0)), t(Offset(x, 200)), r);
    }
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromPoints(t(const Offset(160, 118)), t(const Offset(210, 152))), const Radius.circular(8)), Paint()..color = const Color(0xFF9CC28A));
    final all = Path()..moveTo(t(_pts[0]).dx, t(_pts[0]).dy);
    for (final p in _pts.skip(1)) {
      all.lineTo(t(p).dx, t(p).dy);
    }
    canvas.drawPath(all, Paint()
      ..color = route
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round);
    final n = (_pts.length - 1) * pct;
    final i = n.floor().clamp(0, _pts.length - 2);
    final f = n - i;
    final cur = Offset.lerp(_pts[i], _pts[i + 1], f)!;
    final walked = Path()..moveTo(t(_pts[0]).dx, t(_pts[0]).dy);
    for (var k = 1; k <= i; k++) {
      walked.lineTo(t(_pts[k]).dx, t(_pts[k]).dy);
    }
    walked.lineTo(t(cur).dx, t(cur).dy);
    canvas.drawPath(walked, Paint()
      ..color = done
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round);
    canvas.drawCircle(t(_pts[0]), 6, Paint()..color = const Color(0xFF1F3A2E));
    canvas.drawCircle(t(cur), 11, Paint()..color = Colors.white);
    canvas.drawCircle(t(cur), 8, Paint()..color = dot);
  }

  @override
  bool shouldRepaint(_WalkPainter old) => old.pct != pct || old.ground != ground;
}

// ------------------------------------------------------------------ apply

/// Become a sitter (or see your application). ID photo is kept on the device only.
class SitterApplyScreen extends StatefulWidget {
  const SitterApplyScreen({super.key});
  @override
  State<SitterApplyScreen> createState() => _SitterApplyScreenState();
}

class _SitterApplyScreenState extends State<SitterApplyScreen> {
  final Set<String> _services = {'Dog walking'};
  String _per = 'walk';
  String _idDoc = 'Passport';
  bool _agree = false;
  bool _idPhoto = false;
  final _price = TextEditingController();
  final _area = TextEditingController();
  final _about = TextEditingController();

  @override
  void dispose() {
    _price.dispose();
    _area.dispose();
    _about.dispose();
    super.dispose();
  }

  Future<void> _pickId() async {
    try {
      final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600);
      if (x != null) setState(() => _idPhoto = true);
    } catch (_) {
      if (mounted) toastPP(context, 'Couldn\'t open your photos');
    }
  }

  void _send() {
    final price = double.tryParse(_price.text.replaceAll(',', '.').trim());
    String? err;
    if (_services.isEmpty) {
      err = 'Choose at least one service';
    } else if (price == null || price <= 0) {
      err = 'Add your price';
    } else if (_area.text.trim().isEmpty) {
      err = 'Add your area';
    } else if (!_idPhoto) {
      err = 'Add a photo of your ID';
    } else if (!_agree) {
      err = 'Please agree to the ID check';
    }
    if (err != null) return toastPP(context, err);
    context.appRead.community.applyAsSitter(SitterApplication(
      services: _services.toList(),
      price: price!,
      per: _per,
      area: _area.text.trim(),
      about: _about.text.trim(),
      idDoc: _idDoc,
      sent: DateTime.now(),
    ));
    toastPP(context, 'Sent for checking');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final a = app.community.application;
    if (a != null) {
      final ok = a.status == 'approved';
      return PPSubPage(
        title: 'Your sitter profile',
        children: [
          PPCard(
            color: ok ? c.leafSoft : c.amberSoft,
            child: Row(children: [
              PPIcon(ok ? PPIcons.shield : PPIcons.clock, color: ok ? c.leaf : c.amberText),
              const SizedBox(width: 10),
              Expanded(
                child: Text(ok ? 'Your ID is checked and your profile is live.' : 'We\'re checking your ID. This usually takes one working day.',
                    style: PPText.text(15, weight: 700, color: ok ? c.leaf : c.amberText)),
              ),
            ]),
          ),
          PPCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(children: [
              PPListRow(divider: false, title: 'Services', subtitle: a.services.join(', ')),
              PPListRow(title: 'Price', subtitle: '${Fmt.money(a.price, app.currency)} per ${a.per}'),
              PPListRow(title: 'Area', subtitle: a.area),
              if (a.about.isNotEmpty) PPListRow(title: 'About you', subtitle: a.about),
              PPListRow(title: 'ID document', subtitle: '${a.idDoc} · sent ${Fmt.ago(a.sent)}'),
            ]),
          ),
          PPButton('Withdraw application', kind: PPButtonKind.danger, onTap: () async {
            if (await confirmPP(context, title: 'Withdraw your application?', confirm: 'Withdraw', danger: true)) app.community.withdrawApplication();
          }),
        ],
      );
    }
    return PPSubPage(
      title: 'Become a sitter',
      bottom: PPButton('Send for checking', onTap: _send),
      children: [
        Text('Earn by walking and caring for pets near you. We check every sitter\'s ID before they appear.', style: PPText.body.copyWith(color: c.ink2)),
        Text('Services', style: PPText.label.copyWith(color: c.ink)),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final s in CommunityStore.services) PPChip(s, selected: _services.contains(s), showCheck: true, expand: false, onTap: () => setState(() => _services.contains(s) ? _services.remove(s) : _services.add(s))),
        ]),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(child: PPField(label: 'Price (${app.currency})', controller: _price, keyboardType: const TextInputType.numberWithOptions(decimal: true), hint: '20')),
          const SizedBox(width: 10),
          Expanded(
            child: PPSegmented<String>(options: const [('walk', 'Walk'), ('day', 'Day'), ('night', 'Night')], value: _per, fontSize: 13, onChanged: (v) => setState(() => _per = v)),
          ),
        ]),
        PPField(label: 'Area', controller: _area, hint: 'e.g. Oak Park'),
        PPField(label: 'About you', controller: _about, maxLines: 4, hint: 'Experience with pets, your home, when you\'re free'),
        Text('ID document', style: PPText.label.copyWith(color: c.ink)),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final d in const ['Passport', 'Driving licence', 'National ID']) PPChip(d, selected: _idDoc == d, expand: false, onTap: () => setState(() => _idDoc = d)),
        ]),
        PPCard(
          onTap: _pickId,
          semanticLabel: 'Add a photo of your ID',
          border: _idPhoto ? c.leaf : null,
          child: Row(children: [
            PPIconBox(_idPhoto ? PPIcons.check : PPIcons.camera, background: _idPhoto ? c.leafSoft : c.ground, color: _idPhoto ? c.leaf : c.ink2),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_idPhoto ? 'ID photo added' : 'Add a photo of your ID', style: PPText.bodyStrong.copyWith(color: c.ink)),
                Text('Stays on this device in the demo', style: PPText.caption.copyWith(color: c.muted)),
              ]),
            ),
          ]),
        ),
        PPCard(child: PPSwitchRow(label: 'I agree to an ID check', subtitle: 'And the PawPilot sitter code of conduct', value: _agree, onChanged: (v) => setState(() => _agree = v))),
      ],
    );
  }
}
