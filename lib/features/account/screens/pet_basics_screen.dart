import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/avatar/avatar_spec.dart';
import '../../../core/avatar/pet_avatar.dart';
import '../../../core/format.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/content.dart';
import '../../../data/pets_store.dart';
import '../../../data/repo.dart';
import '../widgets/account_widgets.dart';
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
    );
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

  Widget _speciesTile(String key, String label) {
    final c = context.pp;
    final on = _species == key;
    return PPTap(
      onTap: () => setState(() => _species = key),
      selected: on,
      semanticLabel: label,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: PPMotion.spring,
        height: 86,
        transform: Matrix4.translationValues(0, on ? -2 : 0, 0),
        decoration: BoxDecoration(
          color: on ? c.ink : c.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: on ? c.ink : c.line, width: 1.5),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            key == 'other'
                ? PPIcon(PPIcons.paw, size: 30, color: on ? c.onInk : c.ink)
                : PetAvatar(spec: AvatarSpec.forSpecies(key), size: 38, background: on ? '#FFFFFF' : '#EEF2E6', animate: false, label: label),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: PPText.text(13, weight: 700, color: on ? c.onInk : c.ink),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _fields() {
    final c = context.pp;
    final unit = context.app.account.weightUnit;
    final sp = _speciesList;
    final petName = _name.text.trim().isEmpty ? 'your pet' : _name.text.trim();
    return [
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Species', style: PPText.label.copyWith(color: c.ink)),
          const SizedBox(height: 10),
          GridView.count(
            crossAxisCount: 4,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: .86,
            padding: const EdgeInsets.only(top: 2),
            children: [for (final (k, l) in sp) _speciesTile(k, l)],
          ),
        ],
      ),
      PPField(label: 'Name', controller: _name, hint: 'e.g. Milo', onChanged: (_) => setState(() => _error = null), helper: _error, textInputAction: TextInputAction.next),
      PPField(label: 'Breed', controller: _breed, hint: 'e.g. Beagle mix (optional)', textInputAction: TextInputAction.next),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Birthday', style: PPText.label.copyWith(color: c.ink)),
                const SizedBox(height: 8),
                PPTap(
                  onTap: _pickBirthday,
                  semanticLabel: 'Birthday',
                  child: Container(
                    height: 54,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: c.line, width: 1.5),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _birthday == null ? 'Pick a date' : Fmt.date(_birthday!, withYear: true),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: PPText.text(17, weight: _birthday == null ? 500 : 600, color: _birthday == null ? c.muted : c.ink),
                          ),
                        ),
                        PPIcon(PPIcons.calendar, size: 18, color: c.muted),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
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
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Sex', style: PPText.label.copyWith(color: c.ink)),
          const SizedBox(height: 10),
          PPSegmented<String>(options: const [('m', 'Male'), ('f', 'Female')], value: _sex, onChanged: (v) => setState(() => _sex = v)),
        ],
      ),
      PPSwitchRow(label: 'Spayed or neutered', value: _neutered, onChanged: (v) => setState(() => _neutered = v)),
      PPField(label: 'Allergies', controller: _allergies, hint: 'e.g. Chicken (optional)'),
      PPField(label: 'Long-term conditions', controller: _conditions, hint: 'e.g. Arthritis (optional)', helper: 'The AI uses this to tailor advice to $petName.'),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final name = _name.text.trim();
    final cta = _editing != null ? 'Save changes' : "Next: create ${name.isEmpty ? 'the' : "$name's"} avatar";
    final bottom = PPButton(cta, trailingIcon: _editing == null ? PPIcons.arrow : null, onTap: _save);

    final fields = _fields();
    if (!_onboarding) {
      return PPSubPage(
        title: _editing == null ? 'Add a pet' : 'Edit ${_editing!.name}',
        onBack: _back,
        bottom: bottom,
        children: [for (var i = 0; i < fields.length; i++) PPEnter(index: i.clamp(0, 5), child: fields[i])],
      );
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        backgroundColor: c.ground,
        body: ListView(
          padding: EdgeInsets.fromLTRB(24, MediaQuery.paddingOf(context).top + 12, 24, 130),
          children: [
            OnboardingBar(step: 2, onBack: _back),
            const SizedBox(height: 22),
            PPEnter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Who are we caring for?', style: PPText.largeTitle.copyWith(color: c.ink)),
                  const SizedBox(height: 8),
                  Text("The AI uses this to tailor advice to your pet's age, size and breed.", style: PPText.body.copyWith(color: c.ink2)),
                ],
              ),
            ),
            for (var i = 0; i < fields.length; i++) ...[const SizedBox(height: 20), PPEnter(index: (i + 1).clamp(0, 6), child: fields[i])],
          ],
        ),
        bottomNavigationBar: PPBottomBar(child: bottom),
      ),
    );
  }
}
