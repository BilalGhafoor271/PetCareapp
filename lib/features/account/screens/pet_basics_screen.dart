import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/avatar/avatar_catalog.dart';
import '../../../core/avatar/avatar_spec.dart';
import '../../../core/avatar/pet_avatar.dart';
import '../../../core/format.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/content.dart';
import '../../../data/pets_store.dart';
import '../../../data/repo.dart';
import '../../../core/avatar/sample_photos.dart';
import 'family_screen.dart' show ShareInvitesCard;
import 'studio_screen.dart';

/// 03 · Add or edit a pet. Arguments: String? petId (null = add a new pet).
/// As the app's root (signed in, no pets yet) it is onboarding step 2; Back signs out.
class PetBasicsScreen extends StatefulWidget {
  const PetBasicsScreen({super.key});
  @override
  State<PetBasicsScreen> createState() => _PetBasicsScreenState();
}

class _PetBasicsScreenState extends State<PetBasicsScreen> {
  final _name = TextEditingController();
  final _breed = TextEditingController();
  final _weight = TextEditingController();
  final _allergies = TextEditingController();
  final _conditions = TextEditingController();
  String _species = 'dog';
  String _sex = 'm';
  bool _neutered = false;
  DateTime? _birthday;
  Pet? _editing;
  bool _init = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    final arg = ModalRoute.of(context)?.settings.arguments;
    final app = context.appRead;
    _editing = arg is String ? app.pets.byId(arg) : null;
    final p = _editing;
    if (p != null) {
      _name.text = p.name;
      _breed.text = p.breed;
      _species = p.species;
      _sex = p.sex;
      _neutered = p.neutered;
      _birthday = p.birthday;
      _allergies.text = p.allergies;
      _conditions.text = p.conditions;
      if (p.weightKg != null) _weight.text = Fmt.fromKg(p.weightKg!, app.account.weightUnit).toStringAsFixed(1);
    }
  }

  @override
  void dispose() {
    for (final t in [_name, _breed, _weight, _allergies, _conditions]) {
      t.dispose();
    }
    super.dispose();
  }

  /// Onboarding = this screen is the gate's root (no pets yet).
  bool get _onboarding => _editing == null && !(ModalRoute.of(context)?.canPop ?? false);

  List<(String, String)> get _speciesList {
    final raw = (AppContent.instance.raw['SPECIES'] as Map?) ?? const {};
    return [for (final e in raw.entries) (e.key as String, ((e.value as List).first as String)), if (!raw.containsKey('other')) ('other', 'Other')];
  }

  Future<void> _pickBirthday() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _birthday ?? DateTime(now.year - 2, now.month, 1),
      firstDate: DateTime(now.year - 30),
      lastDate: now,
      helpText: 'Birthday (a guess is fine)',
    );
    if (d != null) setState(() => _birthday = d);
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'What is your pet called?');
      return;
    }
    final app = context.appRead;
    final w = double.tryParse(_weight.text.replaceAll(',', '.'));
    final kg = w == null || w <= 0 ? null : Fmt.toKg(w, app.account.weightUnit);
    final p = _editing;
    if (p != null) {
      final speciesChanged = p.species != _species;
      p
        ..name = name
        ..species = _species
        ..breed = _breed.text.trim()
        ..birthday = _birthday
        ..weightKg = kg
        ..sex = _sex
        ..neutered = _neutered
        ..allergies = _allergies.text.trim()
        ..conditions = _conditions.text.trim();
      if (speciesChanged && p.avatar.species != AvatarSpec.forSpecies(_species).species) p.avatar = AvatarSpec.forSpecies(_species);
      // a new species gets a matching sticker, unless the owner picked one of another species on purpose
      if (speciesChanged && (p.photoPath == null || isSticker(p.photoPath))) p.photoPath = defaultSticker(_species, p.breed)?.path ?? p.photoPath;
      app.pets.update(p);
      toastPP(context, '$name is up to date');
      Navigator.of(context).pop();
      return;
    }
    final pet = Pet(
      id: newId('p_'),
      name: name,
      species: _species,
      breed: _breed.text.trim(),
      birthday: _birthday,
      weightKg: kg,
      sex: _sex,
      neutered: _neutered,
      allergies: _allergies.text.trim(),
      conditions: _conditions.text.trim(),
    )..photoPath = defaultSticker(_species, _breed.text.trim())?.path;
    final nav = Navigator.of(context);
    final root = _onboarding;
    app.pets.add(pet);
    if (root) {
      nav.pushNamed(Routes.studio, arguments: StudioFlow(pet.id));
    } else {
      nav.pushReplacementNamed(Routes.studio, arguments: StudioFlow(pet.id));
    }
  }

  Future<void> _back() async {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
      return;
    }
    final ok = await confirmPP(context, title: 'Go back to the start?', message: 'You will be signed out. You can sign in again with the same email.', confirm: 'Sign out');
    if (ok && mounted) await context.appRead.signOut();
  }

  /// Species tile (design `speciesGrid`): photo on its tint (or a paw for Other) and the name.
  Widget _speciesTile(String key, String label) {
    final c = context.pp;
    final on = _species == key;
    final sample = switch (key) {
      'dog' => 'milo',
      'cat' => 'miso',
      'rabbit' => 'thumper',
      'guinea' => 'guinea pig',
      'hamster' => 'hamster',
      'ferret' => 'ferret',
      _ => null,
    };
    return PPTap(
      onTap: () => setState(() => _species = key),
      selected: on,
      semanticLabel: label,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.fromLTRB(4, 10, 4, 9),
        decoration: BoxDecoration(
          color: on ? c.btn : c.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: on ? Colors.transparent : c.line),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 44,
              height: 44,
              child: sample == null
                  ? Center(child: PPIcon(PPIcons.paw, size: 22, color: on ? c.btnFg : c.ink))
                  : PetPic(name: sample, species: key, size: 44, label: label),
            ),
            const SizedBox(height: 6),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: PPText.text(12, weight: 600, color: on ? c.btnFg : c.ink)),
          ],
        ),
      ),
    );
  }

  Widget _label(String text, {String? optional}) {
    final c = context.pp;
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 18, 2, 8),
      child: Row(children: [
        Expanded(child: Text(text, style: PPText.label.copyWith(color: c.ink2))),
        if (optional != null) Text(optional, style: PPText.text(13, color: c.muted)),
      ]),
    );
  }

  Widget _birthdayField() {
    final c = context.pp;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.fromLTRB(2, 0, 2, 8), child: Text('Birthday', style: PPText.label.copyWith(color: c.ink2))),
      PPTap(
        onTap: _pickBirthday,
        semanticLabel: _birthday == null ? 'Birthday: pick a date' : 'Birthday: ${Fmt.date(_birthday!, withYear: true)}',
        child: Container(
          height: 54,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: c.line)),
          child: Row(children: [
            Expanded(
              child: Text(
                _birthday == null ? 'Pick a date' : Fmt.date(_birthday!, withYear: true),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: PPText.text(15.5, color: _birthday == null ? c.muted : c.ink),
              ),
            ),
            PPIcon(PPIcons.cal, size: 18, color: c.muted),
          ]),
        ),
      ),
    ]);
  }

  List<Widget> _fields() {
    final c = context.pp;
    final app = context.app;
    final unit = app.account.weightUnit;
    final p = _editing;
    final petName = _name.text.trim().isEmpty ? 'your pet' : _name.text.trim();
    final owner = app.account.name.trim().isEmpty ? 'you' : app.account.name.trim();
    return [
      // admins can run the admin portal without a pet
      if (p == null && _onboarding && app.chats.isAdmin)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: PPNotice(
            'Admin',
            kind: PPNoticeKind.moss,
            icon: PPIcons.shield,
            child: Row(children: [
              Expanded(child: Text('You can skip this and add a pet later.', style: PPText.sm.copyWith(color: c.ink))),
              const SizedBox(width: 8),
              PPPillButton('Skip for now', onTap: () => app.skipPet()),
            ]),
          ),
        ),
      if (p == null)
        Text("Who's joining?", style: PPText.d3.copyWith(color: c.ink))
      else
        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 6),
          child: Row(children: [
            PetAvatar(spec: p.avatar, photo: p.photoPath, size: 64, background: petTint(p.species, name: p.name, chosen: p.photoBg), animate: false, label: p.name),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.name, style: PPText.h3.copyWith(color: c.ink), maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 4),
                Text(
                  [if (p.birthday != null) 'Born ${Fmt.date(p.birthday!, withYear: true)}', 'Owner: $owner'].join(' · '),
                  style: PPText.xs.copyWith(color: c.muted),
                ),
              ]),
            ),
          ]),
        ),
      _label('Species'),
      LayoutBuilder(builder: (context, box) {
        final w = (box.maxWidth - 3 * 8) / 4;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [for (final (k, l) in _speciesList) SizedBox(width: w, child: _speciesTile(k, l))],
        );
      }),
      _label('Name'),
      PPField(controller: _name, onChanged: (_) => setState(() => _error = null), helper: _error, error: _error != null, textInputAction: TextInputAction.next),
      _label('Breed', optional: p == null ? 'Optional' : null),
      PPField(controller: _breed, hint: 'e.g. Beagle mix', textInputAction: TextInputAction.next),
      const SizedBox(height: 18),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: _birthdayField()),
          const SizedBox(width: 10),
          Expanded(
            child: PPField(
              label: 'Weight',
              controller: _weight,
              hint: '0.0',
              suffix: unit,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
            ),
          ),
        ],
      ),
      _label('Sex'),
      PPSegmented<String>(options: const [('m', 'Male'), ('f', 'Female')], value: _sex, onChanged: (v) => setState(() => _sex = v)),
      const SizedBox(height: 12),
      PPCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Spayed or neutered', style: PPText.h4.copyWith(color: c.ink)),
              const SizedBox(height: 4),
              Text(
                p != null && _neutered ? "$petName won't appear in breeding search" : 'Used for breeding listings and AI advice',
                style: PPText.xs.copyWith(color: c.muted),
              ),
            ]),
          ),
          const SizedBox(width: 12),
          PPSwitch(value: _neutered, onChanged: (v) => setState(() => _neutered = v)),
        ]),
      ),
      // Not in the design's form, but the only place to keep them up to date: the AI and Health read these.
      if (p != null) ...[
        _label('Allergies', optional: 'Optional'),
        PPField(controller: _allergies, hint: 'e.g. Chicken'),
        _label('Long-term conditions', optional: 'Optional'),
        PPField(controller: _conditions, hint: 'e.g. Arthritis', helper: 'The AI uses this to tailor advice to $petName.'),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final p = _editing;
    final bottom = p != null ? PPButton('Save changes', onTap: _save) : PPGoButton('Next: pick an avatar', onTap: _save);
    final page = PPSubPage(
      title: p == null ? 'Add a pet' : 'Edit ${p.name}',
      subtitle: p == null ? 'Step 1 of 2' : null,
      onBack: _back,
      gap: 0,
      trailing: p == null
          ? null
          : PPIconButton(PPIcons.edit, label: "Change ${p.name}'s avatar", background: Colors.transparent, border: false, onTap: () => Navigator.pushNamed(context, Routes.studio, arguments: p.id)),
      bottom: bottom,
      children: [
        // someone invited this new account to help with their pets: accept here, no own pet needed
        if (p == null && context.app.sharing.invites.isNotEmpty) ...[
          const SizedBox(height: 8),
          const ShareInvitesCard(),
          Text('Or add your own pet:', style: PPText.label.copyWith(color: context.pp.ink2)),
        ],
        ..._fields(),
      ],
    );
    if (!_onboarding) return page;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: page,
    );
  }
}
