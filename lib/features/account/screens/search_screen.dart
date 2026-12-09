import 'package:material_ui/material_ui.dart';

import '../../../core/avatar/pet_avatar.dart';
import '../../../core/avatar/sample_photos.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';

typedef _ScreenLink = (String label, String keywords, String route, String icon);

/// Global search (design 09): pill search field + Cancel, pets, "Jump to", recent searches.
/// Typing searches pets, screens, first-aid guides and conditions, all on this phone.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _q = TextEditingController();
  final _focus = FocusNode();
  String _query = '';
  bool _focused = false;

  /// The design's "Jump to" list: (label, subtitle, route, icon).
  static final List<(String, String?, String, String)> _jump = [
    ('Symptom check', 'Describe what you see', Routes.symptomCheck, PPIcons.pulse),
    ("Where's the problem?", 'Tap a spot on the body', Routes.bodyMap, PPIcons.target),
    ('First aid', 'Step-by-step, works offline', Routes.firstAid, PPIcons.aid),
    ('Can my pet eat this?', null, Routes.food, PPIcons.bowl),
    ('Past checks', null, Routes.aiHistory, PPIcons.history),
    ('Emergency (SOS)', 'Helplines and first aid', Routes.sos, PPIcons.siren),
  ];

  static final List<_ScreenLink> _screens = [
    ('Symptom check', 'sick ill symptoms vomit diarrhea check ai', Routes.symptomCheck, PPIcons.pulse),
    ("Where's the problem?", 'body map pain where hurt', Routes.bodyMap, PPIcons.target),
    ('First aid', 'first aid emergency help', Routes.firstAid, PPIcons.aid),
    ('Emergency (SOS)', 'sos emergency urgent poison helpline', Routes.sos, PPIcons.siren),
    ('Can my pet eat this?', 'food safe toxic eat chocolate grapes', Routes.food, PPIcons.bowl),
    ('Past checks', 'ai history checks', Routes.aiHistory, PPIcons.history),
    ('Ask Petlee AI', 'chat ask question ai', Routes.chat, PPIcons.ask),
    ('Reminders', 'reminders due vaccine medicine nail trim', Routes.reminders, PPIcons.bell),
    ('Weight', 'weight scale kg lb', Routes.weight, PPIcons.scale),
    ('Health log', 'log check-in history mood', Routes.healthLog, PPIcons.history),
    ('Daily care checklist', 'care tasks feed walk water', Routes.careTasks, PPIcons.check),
    ('Add a medicine', 'medicine pill meds', Routes.medicine, PPIcons.pill),
    ('Add a vaccine', 'vaccine shot booster rabies', Routes.vaccine, PPIcons.syringe),
    ('Add an expense', 'expense cost money bill spend', Routes.expense, PPIcons.receipt),
    ('Emergency savings', 'fund savings emergency money', Routes.fund, PPIcons.jar),
    ('Budget', 'budget monthly money', Routes.budget, PPIcons.wallet),
    ('Messages', 'messages chat inbox', Routes.messages, PPIcons.chat),
    ('Notifications', 'notifications inbox alerts', Routes.inbox, PPIcons.bell),
    ('Settings', 'settings profile account theme dark', Routes.settings, PPIcons.sliders),
    ('Family and helpers', 'family helpers share partner sitter', Routes.family, PPIcons.users),
    ('Reminders and notifications', 'notifications reminders time', Routes.notifications, PPIcons.bell),
    ('Petlee AI', 'ai memory photos privacy', Routes.aiSettings, PPIcons.ask),
    ('Units and region', 'region currency country units kg lb', Routes.region, PPIcons.globe),
    ('Privacy and data', 'privacy export delete data', Routes.privacy, PPIcons.lock),
  ];

  String get _recentKey => 'pp:${context.appRead.currentAccount.isEmpty ? 'guest' : context.appRead.currentAccount}:recentSearch';

  /// Recent searches on this phone (the demo account starts with a few, like the rest of its sample data).
  List<String> _recent(AppServices app) =>
      app.prefs.getStringList(_recentKey) ?? (app.currentAccount == 'sara@example.com' ? const ['chocolate', 'nail trim cost', 'rabies', 'vomiting'] : const []);

  void _remember() {
    final q = _query.trim().toLowerCase();
    if (q.length < 2) return;
    final app = context.appRead;
    final list = [q, ..._recent(app).where((r) => r != q)].take(6).toList();
    app.prefs.setStringList(_recentKey, list);
  }

  void _open(String route, [Object? args]) {
    _remember();
    Navigator.pushNamed(context, route, arguments: args);
  }

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() => _focused = _focus.hasFocus));
  }

  @override
  void dispose() {
    _q.dispose();
    _focus.dispose();
    super.dispose();
  }

  bool _match(String text) {
    final t = text.toLowerCase();
    return _query.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).every(t.contains);
  }

  Widget _eyebrow(String text, {double top = 24}) => Padding(
        padding: EdgeInsets.only(top: top, bottom: 10),
        child: Text(text.toUpperCase(), style: PPText.eyebrow.copyWith(color: context.pp.muted)),
      );

  Widget _section(String title, List<PPListRow> rows, {double top = 24}) => rows.isEmpty
      ? const SizedBox.shrink()
      : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [_eyebrow(title, top: top), PPGroup(children: rows)]);

  Widget _field() {
    final c = context.pp;
    final none = OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: BorderSide.none);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      height: 48,
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: _focused ? c.ink : c.line),
        boxShadow: _focused ? [BoxShadow(color: PPColors.yolk.withValues(alpha: .35), spreadRadius: 4)] : null,
      ),
      alignment: Alignment.centerLeft,
      child: TextField(
        controller: _q,
        focusNode: _focus,
        autofocus: true,
        textInputAction: TextInputAction.search,
        onChanged: (v) => setState(() => _query = v),
        onSubmitted: (_) => setState(_remember),
        cursorColor: c.ink,
        style: PPText.text(15.5, color: c.ink),
        decoration: InputDecoration(
          hintText: 'Pets, guides, symptoms…',
          hintStyle: PPText.text(15.5, color: c.muted),
          isDense: true,
          filled: false,
          contentPadding: const EdgeInsets.symmetric(vertical: 14),
          border: none,
          enabledBorder: none,
          focusedBorder: none,
          prefixIcon: Padding(padding: const EdgeInsets.only(left: 16, right: 10), child: PPIcon(PPIcons.search, size: 20, color: c.ink)),
          prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
          suffixIcon: _query.isEmpty
              ? null
              : PPTap(
                  onTap: () => setState(() {
                    _q.clear();
                    _query = '';
                  }),
                  semanticLabel: 'Clear search',
                  child: Padding(padding: const EdgeInsets.only(right: 12), child: PPIcon(PPIcons.x, size: 18, color: c.muted)),
                ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final has = _query.trim().isNotEmpty;

    final pets = has ? app.pets.pets.where((p) => _match('${p.name} ${p.breed} ${p.speciesLabel}')).toList() : app.pets.pets;
    final screens = has ? _screens.where((s) => _match('${s.$1} ${s.$2}')).take(8).toList() : const <_ScreenLink>[];
    final guides = has ? app.content.guides.where((g) => _match('${g['t']} ${g['id']}')).take(6).toList() : const <Map<String, dynamic>>[];
    final conditions = has ? app.engine.all.where((x) => _match('${x.name} ${x.keywords.join(' ')}')).take(8).toList() : const [];
    final empty = has && pets.isEmpty && screens.isEmpty && guides.isEmpty && conditions.isEmpty;
    final recent = _recent(app);

    return Scaffold(
      backgroundColor: c.ground,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(20, 4, 20, 40 + MediaQuery.paddingOf(context).bottom),
          children: [
            SizedBox(
              height: 56,
              child: Row(children: [
                Expanded(child: _field()),
                const SizedBox(width: 10),
                PPTap(
                  onTap: () => Navigator.of(context).maybePop(),
                  semanticLabel: 'Cancel',
                  child: Center(child: Text('Cancel', style: PPText.text(13, weight: 600, color: c.ink).copyWith(decoration: TextDecoration.underline, decorationColor: c.line2))),
                ),
              ]),
            ),
            if (empty)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: PPCard(child: PPEmpty('Nothing found for "${_query.trim()}". Try a simpler word, like "vomit" or "vaccine".')),
              ),
            _section('Pets', top: 16, [
              for (final p in pets)
                PPListRow(
                  leading: PetAvatar(spec: p.avatar, photo: p.photoPath, size: 42, background: petTint(p.species, name: p.name, chosen: p.photoBg), animate: false, label: p.name),
                  title: p.name,
                  subtitle: [if (p.breed.isNotEmpty) p.breed else p.speciesLabel, if (p.ageLabel.isNotEmpty) p.ageLabel].join(' · '),
                  chevron: true,
                  onTap: () => _open(Routes.petBasics, p.id),
                ),
            ]),
            if (!has)
              _section('Jump to', [
                for (final j in _jump)
                  PPListRow(
                    leading: PPIconBox(j.$4, background: c.soft, color: j.$3 == Routes.sos ? c.sos : c.ink),
                    title: j.$1,
                    subtitle: j.$2,
                    chevron: true,
                    onTap: () => _open(j.$3),
                  ),
              ])
            else ...[
              _section('Screens', [
                for (final s in screens)
                  PPListRow(leading: PPIconBox(s.$4, background: c.soft, color: s.$3 == Routes.sos ? c.sos : c.ink), title: s.$1, chevron: true, onTap: () => _open(s.$3)),
              ]),
              _section('First aid', [
                for (final g in guides)
                  PPListRow(
                    leading: PPIconBox(PPIcons.aid, background: c.sosT, color: c.sos),
                    title: g['t'] as String? ?? '',
                    subtitle: g['sev'] as String?,
                    chevron: true,
                    onTap: () => _open(Routes.guide, g['id']),
                  ),
              ]),
              _section('Conditions', [
                for (final x in conditions)
                  PPListRow(
                    leading: PPIconBox(PPIcons.heart, background: c.mossT, color: c.moss),
                    title: x.shortName,
                    subtitle: switch (x.urgency) {
                      'emergency' => 'Emergency',
                      'today' => 'Act today',
                      'soon' => 'Watch closely',
                      _ => 'Often fine at home',
                    },
                    chevron: true,
                    onTap: () => _open(Routes.condition, x.id),
                  ),
              ]),
            ],
            if (!has && recent.isNotEmpty) ...[
              _eyebrow('Recent'),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final r in recent)
                  PPChip(r, selected: false, expand: false, onTap: () => setState(() {
                    _q.text = r;
                    _q.selection = TextSelection.collapsed(offset: r.length);
                    _query = r;
                  })),
              ]),
            ],
            if (!has) Padding(padding: const EdgeInsets.only(top: 24), child: Text('Search works offline, on this phone.', style: PPText.xs.copyWith(color: c.muted), textAlign: TextAlign.center)),
          ],
        ),
      ),
    );
  }
}
