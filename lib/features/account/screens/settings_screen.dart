import 'package:material_ui/material_ui.dart';

import '../../../core/avatar/avatar_catalog.dart';
import '../../../core/avatar/pet_avatar.dart';
import '../../../core/avatar/sample_photos.dart';
import '../../../core/format.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/pets_store.dart';
import '../account_local.dart';
import 'recovery_screens.dart';

/// Settings (design 56): profile, your pets (edit photo / details, add), appearance, app sections,
/// legal, log out. Long-press a pet card to remove that pet; password and recovery live in the profile sheet.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _editProfile(BuildContext context) async {
    final app = context.appRead;
    final a = app.account;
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
          PPField(label: 'Phone', controller: phone, keyboardType: TextInputType.phone),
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
          const SizedBox(height: 10),
          PPButton(
            app.online && !app.isDemo ? 'Change password' : (app.hasRecoveryCode() ? 'Password and recovery code' : 'Get a recovery code'),
            kind: PPButtonKind.outline,
            icon: PPIcons.lock,
            height: 48,
            onTap: () {
              Navigator.pop(ctx);
              showPasswordSheet(context);
            },
          ),
        ],
      ),
    );
    disposeAfterSheet([name, phone]);
  }

  Future<void> _petMenu(BuildContext context, Pet p) async {
    final remove = await showPPSheet<bool>(
      context,
      title: p.name,
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PPButton(
            'Edit details',
            kind: PPButtonKind.secondary,
            height: 48,
            onTap: () {
              Navigator.pop(ctx);
              Navigator.pushNamed(context, Routes.petBasics, arguments: p.id);
            },
          ),
          const SizedBox(height: 8),
          PPButton('Remove ${p.name}', kind: PPButtonKind.danger, icon: PPIcons.trash, height: 48, onTap: () => Navigator.pop(ctx, true)),
        ],
      ),
    );
    if (remove == true && context.mounted) await _removePet(context, p);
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
    final ok = await confirmPP(
      context,
      title: 'Log out?',
      message: 'Your data stays on this phone. Log in with your email and password to get it back.',
      confirm: 'Log out',
    );
    if (!ok || !context.mounted) return;
    final nav = Navigator.of(context);
    await context.appRead.signOut();
    nav.popUntil((r) => r.isFirst);
  }

  void _qr(BuildContext context, List<Pet> pets) {
    if (pets.length == 1) {
      Navigator.pushNamed(context, Routes.tag, arguments: pets.first.id);
      return;
    }
    showPPSheet<void>(
      context,
      title: 'QR tags',
      builder: (ctx) => PPGroup(
        children: [
          for (final p in pets)
            PPListRow(
              leading: PetAvatar(
                spec: p.avatar,
                photo: p.photoPath,
                size: 42,
                background: petTint(p.species, name: p.name, chosen: p.photoBg),
                animate: false,
                label: p.name,
              ),
              title: p.name,
              subtitle: "Print or share ${p.name}'s tag",
              chevron: true,
              onTap: () {
                Navigator.pop(ctx);
                Navigator.pushNamed(context, Routes.tag, arguments: p.id);
              },
            ),
        ],
      ),
    );
  }

  static String _companionSummary(AppServices app) {
    if (!app.account.companion) return 'Off. A pet that walks around the app';
    final pet = app.pets.active;
    final s = companionFor(app.account.companionId, photoPath: pet?.photoPath, species: pet?.species ?? 'dog');
    return s == null ? 'On' : 'On · ${s.label}';
  }

  static String _notifSummary(bool meds, bool checkIn, String time) {
    final s = [if (meds) 'Meds, vaccines', if (checkIn) 'check-in at ${time12(time)}'].join(', ');
    return s.isEmpty ? 'Off' : s[0].toUpperCase() + s.substring(1);
  }

  static String _and(List<String> names) => names.length <= 1 ? names.join() : '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final a = app.account;
    final local = AccountLocal.of(app);
    Widget eyebrow(String t) => Padding(
      padding: const EdgeInsets.fromLTRB(2, 22, 2, 10),
      child: Text(t, style: PPText.eyebrow.copyWith(color: c.muted)),
    );
    return ListenableBuilder(
      listenable: Listenable.merge([local, app.chats]),
      builder: (context, _) {
        final pets = app.pets.pets;
        final names = pets.map((p) => p.name).toList();
        return PPSubPage(
          title: 'Settings',
          gap: 0,
          children: [
            PPEnter(
              child: PPCard(
                onTap: () => _editProfile(context),
                semanticLabel: 'Edit your profile',
                child: Row(
                  children: [
                    PersonPic(name: a.name.isEmpty ? a.initial : a.name, size: 52),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(a.name.isEmpty ? 'Add your name' : a.name, style: PPText.h4.copyWith(color: c.ink)),
                          const SizedBox(height: 4),
                          Text(
                            a.email,
                            style: PPText.xs.copyWith(color: c.muted),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    PPIcon(PPIcons.edit, size: 18, color: c.ink),
                  ],
                ),
              ),
            ),
            // the Petlee team only: everyone else never sees this row
            if (app.chats.isAdmin) ...[
              const SizedBox(height: 10),
              PPGroup(
                children: [
                  PPListRow(
                    leading: PPIconBox(PPIcons.shield, background: c.mossT, color: c.moss),
                    title: 'Admin portal',
                    subtitle: 'Reports, people, communities',
                    chevron: app.chats.openReports == 0,
                    trailing: app.chats.openReports == 0 ? null : PPBadge('${app.chats.openReports}', background: c.clay, color: Colors.white),
                    onTap: () => Navigator.pushNamed(context, Routes.admin),
                  ),
                ],
              ),
            ],
            eyebrow('YOUR PETS'),
            for (final (i, p) in pets.indexed) ...[
              if (i > 0) const SizedBox(height: 10),
              PPEnter(
                index: 1,
                child: _PetCard(
                  pet: p,
                  unit: a.weightUnit,
                  onMenu: p.isShared ? () => Navigator.pushNamed(context, Routes.family) : () => _petMenu(context, p),
                ),
              ),
            ],
            const SizedBox(height: 10),
            DashedAddButton(label: 'Add another pet', onTap: () => Navigator.pushNamed(context, Routes.petBasics)),
            eyebrow('APPEARANCE'),
            PPSegmented<String>(
              options: const [('light', 'Light'), ('dark', 'Dark'), ('system', 'Match phone')],
              value: a.theme,
              onChanged: (v) => a.set((x) => x.theme = v),
            ),
            eyebrow('APP'),
            PPEnter(
              index: 2,
              child: PPGroup(
                children: [
                  PPListRow(
                    leading: PPIconBox(PPIcons.users, background: c.sageT, color: c.sage),
                    title: 'Family and carers',
                    subtitle: 'Share your pets with people who help care for them',
                    chevron: true,
                    onTap: () => Navigator.pushNamed(context, Routes.family),
                  ),
                  PPListRow(
                    leading: PPIconBox(PPIcons.paw, background: c.clayT, color: c.clay),
                    title: 'Walking companion',
                    subtitle: _companionSummary(app),
                    chevron: true,
                    onTap: () => Navigator.pushNamed(context, Routes.companion),
                  ),
                  PPListRow(
                    leading: PPIconBox(PPIcons.bell, background: c.amberT, color: c.amber),
                    title: 'Reminders and notifications',
                    subtitle: _notifSummary(a.notifyReminders, a.notifyDailyCheckIn, a.checkInTime),
                    chevron: true,
                    onTap: () => Navigator.pushNamed(context, Routes.notifications),
                  ),
                  PPListRow(
                    leading: PPIconBox(PPIcons.ask, background: PPColors.yolk, color: c.amber),
                    title: 'Petlee AI',
                    subtitle: 'Memory ${a.aiMemory ? 'on' : 'off'}',
                    chevron: true,
                    onTap: () => Navigator.pushNamed(context, Routes.aiSettings),
                  ),
                  PPListRow(
                    leading: PPIconBox(PPIcons.globe, background: c.skyT, color: c.sky),
                    title: 'Units and region',
                    subtitle: '${app.region.name} · ${a.weightUnit}',
                    chevron: true,
                    onTap: () => Navigator.pushNamed(context, Routes.region),
                  ),
                  if (pets.isNotEmpty)
                    PPListRow(
                      leading: PPIconBox(PPIcons.qr, background: c.soft, color: c.ink),
                      title: 'QR tags',
                      subtitle: _and(names),
                      chevron: true,
                      onTap: () => _qr(context, pets),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            PPEnter(
              index: 3,
              child: PPGroup(
                children: [
                  PPListRow(
                    leading: PPIconBox(PPIcons.lock, background: c.soft, color: c.ink),
                    title: 'Privacy and data',
                    chevron: true,
                    onTap: () => Navigator.pushNamed(context, Routes.privacy),
                  ),
                  PPListRow(
                    leading: PPIconBox(PPIcons.doc, background: c.soft, color: c.ink),
                    title: 'Terms of use',
                    chevron: true,
                    onTap: () => Navigator.pushNamed(context, Routes.legal, arguments: 'terms'),
                  ),
                  PPListRow(
                    leading: PPIconBox(PPIcons.shield, background: c.soft, color: c.ink),
                    title: 'Privacy notice',
                    chevron: true,
                    onTap: () => Navigator.pushNamed(context, Routes.legal, arguments: 'privacy'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            PPButton('Log out', kind: PPButtonKind.outline, icon: PPIcons.logout, height: 44, onTap: () => _signOut(context)),
            const SizedBox(height: 16),
            Text(
              'Petlee 2.0 · made for ${names.isEmpty ? 'pets' : names.join(', ')} and friends',
              style: PPText.xs.copyWith(color: c.muted),
              textAlign: TextAlign.center,
            ),
          ],
        );
      },
    );
  }
}

/// "19:00" → "7:00 PM".
String time12(String hhmm) {
  final p = hhmm.split(':');
  final h = int.tryParse(p.first) ?? 19, m = p.length > 1 ? int.tryParse(p[1]) ?? 0 : 0;
  return Fmt.time(DateTime(2000, 1, 1, h, m));
}

/// "Delete account" with a confirmation. Wipes every store and the account extras, then signs out.
Future<void> deleteAccountFlow(BuildContext context) async {
  final ok = await confirmPP(
    context,
    title: 'Delete your account?',
    message: 'This removes your account and your pets, health logs, bills and settings, from this phone and online. It cannot be undone. Export your data first if you want a copy.',
    confirm: 'Delete everything',
    danger: true,
  );
  if (!ok || !context.mounted) return;
  final app = context.appRead;
  final nav = Navigator.of(context);
  final err = await app.deleteAccount();
  if (err != null) {
    if (context.mounted) toastPP(context, err);
    return;
  }
  await AccountLocal.of(app).wipe();
  nav.popUntil((r) => r.isFirst);
}

/// Ghost button with a dashed outline (design `.btn.ghost` + `border-style:dashed`).
class DashedAddButton extends StatelessWidget {
  const DashedAddButton({super.key, required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return PPTap(
      onTap: onTap,
      semanticLabel: label,
      child: CustomPaint(
        foregroundPainter: _DashPainter(c.line2),
        child: Container(
          height: 56,
          decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(999)),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              PPIcon(PPIcons.plus, size: 20, color: c.ink),
              const SizedBox(width: 8),
              Text(label, style: PPText.text(16, weight: 700, color: c.ink).copyWith(letterSpacing: -.16)),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashPainter extends CustomPainter {
  _DashPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius((Offset.zero & size).deflate(.5), Radius.circular(size.height / 2));
    final path = Path()..addRRect(r);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = color;
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 7) {
        canvas.drawPath(m.extractPath(d, d + 4), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashPainter o) => o.color != color;
}

class _PetCard extends StatelessWidget {
  const _PetCard({required this.pet, required this.unit, required this.onMenu});
  final Pet pet;
  final String unit;
  final VoidCallback onMenu;

  void _photo(BuildContext context) => Navigator.pushNamed(context, Routes.studio, arguments: pet.id);

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final line1 = [
      if (pet.breed.isNotEmpty) pet.breed else pet.speciesLabel,
      pet.sex == 'f' ? 'Female' : 'Male',
      if (pet.ageLabel.isNotEmpty) pet.ageLabel,
      if (pet.weightKg != null) Fmt.weight(pet.weightKg!, unit),
    ].join(' · ');
    return GestureDetector(
      onLongPress: onMenu,
      child: PPCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Row(
              children: [
                PPTap(
                  onTap: pet.isShared ? null : () => _photo(context),
                  semanticLabel: pet.isShared ? "${pet.name}'s photo" : 'Change ${pet.name}\'s avatar',
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      PetAvatar(
                        spec: pet.avatar,
                        photo: pet.photoPath,
                        size: 64,
                        background: petTint(pet.species, name: pet.name, chosen: pet.photoBg),
                        animate: false,
                        label: "${pet.name}'s photo",
                      ),
                      if (!pet.isShared)
                        Positioned(
                          right: -4,
                          bottom: -4,
                          child: Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              color: c.surface,
                              shape: BoxShape.circle,
                              border: Border.all(color: c.line),
                            ),
                            child: Center(child: PPIcon(PPIcons.camera, size: 13, color: c.ink)),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(pet.name, style: PPText.h3.copyWith(color: c.ink)),
                      const SizedBox(height: 4),
                      Text(line1, style: PPText.xs.copyWith(color: c.muted)),
                      if (pet.allergies.isNotEmpty) Text('Allergic to ${pet.allergies.toLowerCase()}', style: PPText.xs.copyWith(color: c.muted)),
                    ],
                  ),
                ),
                if (pet.isShared) PPBadge.plain(context, '${pet.sharedBy}’s'),
              ],
            ),
            const SizedBox(height: 12),
            if (pet.isShared)
              Text('You help care for ${pet.name}. Only ${pet.sharedBy} can change the profile.', style: PPText.xs.copyWith(color: c.muted))
            else
              Row(
                children: [
                  Expanded(
                    child: PPButton(
                      'Edit photo',
                      icon: PPIcons.edit,
                      height: 44,
                      onTap: () => Navigator.pushNamed(context, Routes.studio, arguments: pet.id),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: PPButton(
                      'Edit details',
                      kind: PPButtonKind.secondary,
                      height: 44,
                      onTap: () => Navigator.pushNamed(context, Routes.petBasics, arguments: pet.id),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
