import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../engine/symptom_engine.dart';
import '../ai_brain.dart';
import '../widgets/ai_widgets.dart';

/// Type or tap symptoms (live AI suggestions while typing), tick serious signs, then run the offline triage.
/// Args: `List<String>?` preselected chips (a chip `dur:<duration>` sets how long it has been going on).
class SymptomCheckScreen extends StatefulWidget {
  const SymptomCheckScreen({super.key});
  @override
  State<SymptomCheckScreen> createState() => _SymptomCheckScreenState();
}

class _SymptomCheckScreenState extends State<SymptomCheckScreen> {
  final _ctl = TextEditingController();
  final List<String> _chipOptions = [];
  final Set<String> _chips = {};
  final Set<String> _serious = {};
  String _dur = 'Today';
  bool _allSigns = false;
  Timer? _debounce;
  List<ScoredCondition> _live = const [];
  List<String> _hints = const [];
  bool _init = false;
  late final AiBrain _brain = AiBrain(SymptomEngine.instance);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    final content = SymptomEngine.instance.content;
    _chipOptions.addAll(((content['SYMPTOMS'] as List?) ?? const []).map((e) => (e as List).first as String));
    for (final s in ((content['SYMS'] as List?) ?? const []).cast<String>()) {
      if (!_chipOptions.any((o) => o.toLowerCase().startsWith(s.toLowerCase().split(' ').first))) _chipOptions.add(s);
    }
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is List) {
      for (final a in args.cast<String>()) {
        if (a.startsWith('dur:')) {
          _dur = a.substring(4);
        } else {
          if (!_chipOptions.contains(a)) _chipOptions.insert(0, a);
          _chips.add(a);
        }
      }
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _ctl.dispose();
    super.dispose();
  }

  void _onChanged(String t) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      final pet = context.appRead.pets.active;
      if (pet == null) return;
      final live = _brain.liveSuggest(t, pet.species, ageYears: pet.ageYears);
      // signs from the closest match that the owner might also be seeing
      final hints = <String>[];
      for (final s in live.take(2)) {
        for (final q in s.condition.quickSymptoms) {
          if (hints.length < 4 && !hints.contains(q) && !_chips.contains(q)) hints.add(q);
        }
      }
      setState(() {
        _live = live;
        _hints = hints;
      });
    });
  }

  void _run() {
    final app = context.appRead;
    final pet = app.pets.active;
    if (pet == null) return;
    final r = _brain.triage(petInfo(pet), _ctl.text.trim(), chips: [..._chips, ..._serious], duration: _dur, region: regionOf(app));
    Navigator.pushNamed(context, Routes.triage, arguments: r);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final c = context.pp;
    final pet = app.pets.active;
    final name = pet?.name ?? 'your pet';
    final species = pet?.species ?? 'dog';
    final signs = SymptomEngine.instance.emergencySignsFor(species);
    final ready = _ctl.text.trim().isNotEmpty || _chips.isNotEmpty || _serious.isNotEmpty;
    final related = relatedSigns('${_ctl.text} ${_chips.join(' ')}', signs);
    final shown = _allSigns ? signs : [...related, ...signs.where((x) => _serious.contains(x) && !related.contains(x))];

    return PPSubPage(
      title: 'Symptom check',
      subtitle: 'About $name',
      bottom: PPButton('Check urgency', trailingIcon: PPIcons.arrow, onTap: ready ? _run : null),
      children: [
        Text('What do you see?', style: PPText.display(28, height: 32, spacing: -.6, color: c.ink)),
        PPField(
          controller: _ctl,
          hint: 'e.g. $name threw up twice and seems tired',
          maxLines: 3,
          onChanged: (t) {
            setState(() {}); // update the button
            _onChanged(t);
          },
        ),
        if (_live.isNotEmpty)
          PPCard(
            color: c.skySoft,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const AiLabel('Could be'),
              const SizedBox(height: 4),
              for (final s in _live)
                PPListRow(
                  divider: false,
                  minHeight: 44,
                  title: s.condition.shortName,
                  titleStyle: PPText.text(15, weight: 700, color: c.ink),
                  trailing: urgencyBadge(context, s.condition.urgency),
                  chevron: true,
                  onTap: () => Navigator.pushNamed(context, Routes.condition, arguments: s.id),
                ),
              if (_hints.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text('Also seeing any of these?', style: PPText.caption.copyWith(color: c.skyText)),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final h in _hints)
                    SkyChip(h, height: 34, onTap: () => setState(() {
                          if (!_chipOptions.contains(h)) _chipOptions.insert(0, h);
                          _chips.add(h);
                          _hints = _hints.where((x) => x != h).toList();
                        })),
                ]),
              ],
            ]),
          ),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Or tap what fits', style: PPText.label.copyWith(color: c.ink)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in _chipOptions)
              PPChip(s, expand: false, selected: _chips.contains(s), showCheck: true, onTap: () => setState(() => _chips.contains(s) ? _chips.remove(s) : _chips.add(s))),
          ]),
        ]),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('How long?', style: PPText.label.copyWith(color: c.ink)),
          const SizedBox(height: 8),
          PPSegmented<String>(
            options: const [('Today', 'Today'), ('2–3 days', '2–3 days'), ('More than 3 days', 'Longer')],
            value: ['Today', '2–3 days', 'More than 3 days'].contains(_dur) ? _dur : 'Today',
            fontSize: 14,
            onChanged: (v) => setState(() => _dur = v),
          ),
        ]),
        if (ready) ...[
          if (shown.isNotEmpty)
            PPCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Also seeing any of these?', style: PPText.headline.copyWith(color: c.ink, fontSize: 16)),
                const SizedBox(height: 4),
                Text('These can be serious with what you picked. Tick only if you see it.', style: PPText.caption.copyWith(color: c.muted)),
                const SizedBox(height: 10),
                for (final s in shown)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _CheckRow(label: s, value: _serious.contains(s), onChanged: (v) => setState(() => v ? _serious.add(s) : _serious.remove(s))),
                  ),
              ]),
            ),
          if (!_allSigns && shown.length < signs.length)
            Center(
              child: PPTap(
                onTap: () => setState(() => _allSigns = true),
                semanticLabel: 'See all emergency signs',
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(shown.isEmpty ? 'Something serious? See emergency signs' : 'See all emergency signs',
                      style: PPText.label.copyWith(color: c.redText, decoration: TextDecoration.underline, decorationColor: c.redText)),
                ),
              ),
            ),
        ],
        if (_serious.isNotEmpty)
          PPCard(
            color: c.redSoft,
            child: Row(children: [
              PPIcon(PPIcons.warn, size: 18, color: c.redText),
              const SizedBox(width: 10),
              Expanded(child: Text('This can be an emergency. Check urgency to see first aid now.', style: PPText.text(14, weight: 700, color: c.redText))),
            ]),
          ),
      ],
    );
  }
}

class _CheckRow extends StatelessWidget {
  const _CheckRow({required this.label, required this.value, required this.onChanged});
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return PPTap(
      onTap: () => onChanged(!value),
      semanticLabel: label,
      selected: value,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: value ? c.redSoft : c.soft, borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          AnimatedContainer(
            duration: PPMotion.select,
            width: 24,
            height: 24,
            decoration: BoxDecoration(color: value ? c.red : c.surface, borderRadius: BorderRadius.circular(7), border: Border.all(color: value ? c.red : c.line, width: 2)),
            child: value ? Center(child: PPIcon(PPIcons.check, size: 14, color: Colors.white)) : null,
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(label, style: PPText.text(15, weight: value ? 800 : 600, color: value ? c.redText : c.ink))),
        ]),
      ),
    );
  }
}

/// Serious signs that go with what the owner typed or tapped (at most 4), so the list fits the problem.
/// Each rule: words in the symptoms → start of the emergency-sign labels to show.
const _signRules = <(String, List<String>)>[
  (r'vomit|throw|threw|retch|diarr|poo|stool|belly|tummy|bloat|not eating|appetite|drool', ['Ate something toxic', 'Swollen hard belly', 'Swallowed an object', 'Not eating or pooping']),
  (r'breath|cough|wheez|gag|chok|pant', ['Struggling to breathe', 'Pale, white', 'Swallowed an object']),
  (r'tired|letharg|weak|wobbl|tremb|shiver', ['Collapsed', 'Pale, white', 'Seizure']),
  (r'seiz|fit\b|twitch', ['Seizure', 'Collapsed']),
  (r'limp|\bleg|walk|stiff|jump|swollen toe', ["Can't walk", 'Fall, car accident', 'Heavy bleeding']),
  (r'\bcut|wound|bleed|blood|bite|bitten|fight|broken nail', ['Heavy bleeding', 'Fall, car accident', 'Caught by']),
  (r'\beyes?\b|squint|cloudy|blind', ['Eye injury']),
  (r'pee|urin|strain|litter', ["Straining but can't pee"]),
  (r'\bhot\b|heat|\bsun\b|\bcar\b', ['Overheated']),
  (r'\bate\b|eaten|swallow|chew|poison|toxic', ['Ate something toxic', 'Swallowed an object']),
];

List<String> relatedSigns(String text, List<String> signs) {
  final t = text.toLowerCase();
  final out = <String>[];
  for (final (re, starts) in _signRules) {
    if (!RegExp(re).hasMatch(t)) continue;
    for (final st in starts) {
      final hit = signs.where((x) => x.startsWith(st)).firstOrNull;
      if (hit != null && !out.contains(hit)) out.add(hit);
    }
  }
  return out.take(4).toList();
}
