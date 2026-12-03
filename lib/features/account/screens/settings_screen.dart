import 'package:material_ui/material_ui.dart';

import '../../../core/avatar/pet_avatar.dart';
import '../../../core/avatar/pet_photo.dart';
import '../../../core/format.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/pets_store.dart';
import '../account_local.dart';
import '../widgets/account_widgets.dart';
import 'recovery_screens.dart';

/// Settings: profile, pets (edit avatar / details, add, remove), app sections, display, sign out.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _editProfile(BuildContext context) async {
    final a = context.appRead.account;
    final name = TextEditingController(text: a.name);
    final phone = TextEditingController(text: a.phone);
    await showPPSheet<void>(
      context,
      title: 'Your profile',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PPField(label: 'Name', controller: name, textInputAction: TextInputAction.next),
          const SizedBox(height: 14),
          PPField(label: 'Phone', controller: phone, keyboardType: TextInputType.phone, helper: 'Kept only on this phone. Never shown to other people.'),
          const SizedBox(height: 14),
          PPField(label: 'Email', hint: a.email, helper: 'Your email is how you sign in, so it cannot be changed here.'),
          const SizedBox(height: 18),
          PPButton(
            'Save',
            onTap: () {
              a.set((x) {
                x.name = name.text.trim();
                x.phone = phone.text.trim();
              });
              Navigator.pop(ctx);
            },
          ),
        ],
      ),
    );
  }

  Future<void> _removePet(BuildContext context, Pet p) async {
    final ok = await confirmPP(
      context,
      title: 'Remove ${p.name}?',
      message: "${p.name}'s profile is removed from this phone. Health logs and bills stay in your exported data only.",
      confirm: 'Remove ${p.name}',
      danger: true,
    );
    if (!ok || !context.mounted) return;
    final app = context.appRead;
    final nav = Navigator.of(context);
    app.pets.remove(p.id);
    if (!app.pets.hasPets) nav.popUntil((r) => r.isFirst);
  }

  Future<void> _signOut(BuildContext context) async {
    final ok = await confirmPP(context, title: 'Sign out?', message: 'Your data stays on this phone. Log in with your email and password to get it back.', confirm: 'Sign out');
    if (!ok || !context.mounted) return;
    final nav = Navigator.of(context);
    await context.appRead.signOut();
    nav.popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final a = app.account;
    final local = AccountLocal.of(app);
    return ListenableBuilder(
      listenable: local,
      builder: (context, _) {
        final fam = local.family.where((f) => f.status == 'active').map((f) => f.name.split(' ').first).toList();
        final region = app.region;
        final pets = app.pets.pets;
        return PPSubPage(
          title: 'Settings',
          largeTitle: true,
          gap: 18,
          children: [
            PPEnter(
              child: PPCard(
                onTap: () => _editProfile(context),
                semanticLabel: 'Edit your profile',
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Row(
                  children: [
                    LetterAvatar(a.initial, size: 52),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(a.name.isEmpty ? 'Add your name' : a.name, style: PPText.headline.copyWith(color: c.ink)),
                          Text(
                            a.email,
                            style: PPText.text(14, color: c.muted),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    PPIcon(PPIcons.edit, size: 18, color: c.muted),
                  ],
                ),
              ),
            ),
            PPEnter(
              index: 1,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const PPGroupLabel('Your pets'),
                  const SizedBox(height: 10),
                  for (final p in pets) ...[_PetCard(pet: p, unit: a.weightUnit, onRemove: () => _removePet(context, p)), const SizedBox(height: 10)],
                  PPTap(
                    onTap: () => Navigator.pushNamed(context, Routes.petBasics),
                    semanticLabel: 'Add another pet',
                    child: Container(
                      height: 60,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: c.isDark ? c.line : const Color(0xFFB9C6AC), width: 1.5),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          PPIcon(PPIcons.plus, size: 20, color: c.ink),
                          const SizedBox(width: 8),
                          Text('Add another pet', style: PPText.text(15, weight: 800, color: c.ink)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            PPEnter(
              index: 2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const PPGroupLabel('App'),
                  const SizedBox(height: 10),
                  RowsCard(
                    children: [
                      SettingsRow(
                        divider: false,
                        icon: PPIcons.users,
                        title: 'Family and helpers',
                        subtitle: fam.isEmpty ? 'People who help care for your pets' : '${fam.join(', ')} help with check-ins',
                        bg: c.leafSoft,
                        fg: c.leaf,
                        onTap: () => Navigator.pushNamed(context, Routes.family),
                      ),
                      SettingsRow(
                        icon: PPIcons.bell,
                        title: 'Reminders and notifications',
                        subtitle: a.notifyDailyCheckIn ? 'Meds, vaccines, daily check-in at ${_time12(a.checkInTime)}' : 'Meds and vaccines',
                        bg: c.tanSoft,
                        fg: c.tanText,
                        onTap: () => Navigator.pushNamed(context, Routes.notifications),
                      ),
                      SettingsRow(
                        icon: PPIcons.msg,
                        title: 'PawPilot AI',
                        subtitle: 'Runs on your phone',
                        bg: c.skySoft,
                        fg: c.skyText,
                        onTap: () => Navigator.pushNamed(context, Routes.aiSettings),
                      ),
                      SettingsRow(
                        icon: PPIcons.globe,
                        title: 'Units and region',
                        subtitle: '${a.weightUnit} · ${region.currency} · ${region.name}',
                        bg: c.soft,
                        fg: c.ink2,
                        onTap: () => Navigator.pushNamed(context, Routes.region),
                      ),
                      if (app.pets.active != null)
                        SettingsRow(
                          icon: PPIcons.tag,
                          title: 'Lost-pet QR tag',
                          subtitle: "Print ${app.pets.active!.name}'s tag",
                          bg: c.leafSoft,
                          fg: c.leaf,
                          onTap: () => Navigator.pushNamed(context, Routes.tag, arguments: app.pets.active!.id),
                        ),
                      SettingsRow(
                        icon: PPIcons.shield,
                        title: 'Password and recovery',
                        subtitle: app.hasRecoveryCode() ? 'Change password or recovery code' : 'Get a recovery code for a forgotten password',
                        bg: app.hasRecoveryCode() ? c.soft : c.amberSoft,
                        fg: app.hasRecoveryCode() ? c.ink2 : c.amberText,
                        onTap: () => showPasswordSheet(context),
                      ),
                      SettingsRow(
                        icon: PPIcons.lock,
                        title: 'Privacy and data',
                        subtitle: 'Export or delete your data',
                        bg: c.soft,
                        fg: c.ink2,
                        onTap: () => Navigator.pushNamed(context, Routes.privacy),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            PPEnter(
              index: 3,
              child: RowsCard(
                children: [
                  SettingsRow(
                    divider: false,
                    icon: PPIcons.file,
                    title: 'Terms of use',
                    bg: c.soft,
                    fg: c.ink2,
                    onTap: () => Navigator.pushNamed(context, Routes.legal, arguments: 'terms'),
                  ),
                  SettingsRow(
                    icon: PPIcons.shield,
                    title: 'Privacy notice',
                    bg: c.soft,
                    fg: c.ink2,
                    onTap: () => Navigator.pushNamed(context, Routes.legal, arguments: 'privacy'),
                  ),
                ],
              ),
            ),
            PPEnter(
              index: 4,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const PPGroupLabel('Display'),
                  const SizedBox(height: 10),
                  PPCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Appearance', style: PPText.label.copyWith(color: c.ink)),
                        const SizedBox(height: 8),
                        PPSegmented<String>(options: const [('system', 'Auto'), ('light', 'Light'), ('dark', 'Dark')], value: a.theme, onChanged: (v) => a.set((x) => x.theme = v)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            PPEnter(
              index: 5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PPButton('Sign out', kind: PPButtonKind.danger, height: 54, onTap: () => _signOut(context)),
                  const SizedBox(height: 4),
                  PPTap(
                    onTap: () => deleteAccountFlow(context),
                    semanticLabel: 'Delete account',
                    child: SizedBox(
                      height: 44,
                      child: Center(
                        child: Text('Delete account', style: PPText.text(14, weight: 700, color: c.muted)),
                      ),
                    ),
                  ),
                  const FootNote('PawPilot 1.0 · Made for pets and their people'),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

String _time12(String hhmm) {
  final p = hhmm.split(':');
  final h = int.tryParse(p.first) ?? 19, m = p.length > 1 ? int.tryParse(p[1]) ?? 0 : 0;
  return Fmt.time(DateTime(2000, 1, 1, h, m));
}

/// "Delete account" with a confirmation. Wipes every store and the account extras, then signs out.
Future<void> deleteAccountFlow(BuildContext context) async {
  final ok = await confirmPP(
    context,
    title: 'Delete your account?',
    message: 'This removes your pets, health logs, bills and settings from this phone. It cannot be undone. Export your data first if you want a copy.',
    confirm: 'Delete everything',
    danger: true,
  );
  if (!ok || !context.mounted) return;
  final app = context.appRead;
  final nav = Navigator.of(context);
  await AccountLocal.of(app).wipe();
  await app.deleteAccount();
  nav.popUntil((r) => r.isFirst);
}

class _PetCard extends StatelessWidget {
  const _PetCard({required this.pet, required this.unit, required this.onRemove});
  final Pet pet;
  final String unit;
  final VoidCallback onRemove;

  Future<void> _photo(BuildContext context) async {
    final pets = context.appRead.pets;
    final choice = await choosePetPhoto(context, petId: pet.id, petName: pet.name, current: pet.photoPath);
    if (choice == null) return;
    pet.photoPath = choice is PetPhotoPicked ? choice.path : null;
    pets.update(pet);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final line1 = [if (pet.breed.isNotEmpty) pet.breed else pet.speciesLabel, pet.sex == 'f' ? 'Female' : 'Male', if (pet.ageLabel.isNotEmpty) pet.ageLabel].join(' · ');
    final line2 = [if (pet.weightKg != null) Fmt.weight(pet.weightKg!, unit), if (pet.allergies.isNotEmpty) 'Allergic to ${pet.allergies.toLowerCase()}'].join(' · ');
    return PPCard(
      radius: 24,
      child: Column(
        children: [
          Row(
            children: [
              PPTap(
                onTap: () => _photo(context),
                semanticLabel: pet.photoPath == null ? 'Add a photo of ${pet.name}' : 'Change ${pet.name}\'s photo',
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Bob(child: PetAvatar(spec: pet.avatar, photo: pet.photoPath, size: 84, label: "${pet.name}'s avatar")),
                    Positioned(
                      right: -4,
                      bottom: -2,
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(color: c.ink, shape: BoxShape.circle, border: Border.all(color: c.surface, width: 2.5)),
                        child: Center(child: PPIcon(PPIcons.camera, size: 14, color: c.onInk)),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(pet.name, style: PPText.display(22, color: c.ink)),
                    const SizedBox(height: 2),
                    Text(line1, style: PPText.text(14, color: c.muted)),
                    if (line2.isNotEmpty) Text(line2, style: PPText.text(14, color: c.muted)),
                  ],
                ),
              ),
              PPIconButton(PPIcons.trash, label: 'Remove ${pet.name}', background: Colors.transparent, color: c.muted, iconSize: 18, onTap: onRemove),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: PPButton(
                  'Edit avatar',
                  kind: PPButtonKind.strong,
                  icon: PPIcons.edit,
                  height: 46,
                  radius: 14,
                  fontSize: 15,
                  onTap: () => Navigator.pushNamed(context, Routes.studio, arguments: pet.id),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: PPButton(
                  'Edit details',
                  kind: PPButtonKind.secondary,
                  height: 46,
                  radius: 14,
                  fontSize: 15,
                  onTap: () => Navigator.pushNamed(context, Routes.petBasics, arguments: pet.id),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
