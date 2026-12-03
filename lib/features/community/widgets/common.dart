import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/avatar/avatar_spec.dart';
import '../../../core/avatar/pet_avatar.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../community_store.dart';

/// Extra line icons for this feature (same style as PPIcons).
const kEyeIcon = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M2 12s3.6-7 10-7 10 7 10 7-3.6 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/></svg>';
const kPrintIcon = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M7 9V3h10v6"/><rect x="3" y="9" width="18" height="8" rx="2"/><path d="M7 14h10v7H7z"/></svg>';
const kQrIcon = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="3" width="7" height="7" rx="1.5"/><rect x="14" y="3" width="7" height="7" rx="1.5"/><rect x="3" y="14" width="7" height="7" rx="1.5"/><path d="M14 14h3v3h-3zM20 14v.01M14 20h.01M17 20h4v-3"/></svg>';

/// Route argument as a String (empty when missing).
String routeArg(BuildContext context) => (ModalRoute.of(context)?.settings.arguments as String?) ?? '';

/// "0.8 km" or "0.5 mi" in the user's region unit.
String distLabel(BuildContext context, double km) {
  if (km <= 0) return 'Near you';
  final mi = context.app.region.distanceUnit == 'mi';
  final v = mi ? km * 0.621371 : km;
  return '${v.toStringAsFixed(1)} ${mi ? 'mi' : 'km'}';
}

String speciesLabel(String s) => switch (s) { 'dog' => 'Dog', 'cat' => 'Cat', 'rabbit' => 'Rabbit', 'guinea' => 'Guinea pig', 'hamster' => 'Hamster', 'ferret' => 'Ferret', _ => 'Pet' };

/// Another person's pet (never animated in lists, to keep scrolling calm).
class OtherPetAvatar extends StatelessWidget {
  const OtherPetAvatar(this.spec, {super.key, this.size = 44, this.background, this.label = 'Pet'});
  final AvatarSpec spec;
  final double size;
  final Color? background;
  final String label;
  @override
  Widget build(BuildContext context) =>
      PetAvatar(spec: spec, size: size, background: colorHex(background ?? context.pp.ground), animate: size >= 100 ? null : false, label: label);
}

/// Letter avatar for people (rescues, neighbours).
class PersonAvatar extends StatelessWidget {
  const PersonAvatar(this.initials, {super.key, required this.color, this.size = 44});
  final String initials;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: color.withValues(alpha: context.pp.isDark ? .35 : .14), shape: BoxShape.circle),
        child: Text(initials, style: PPText.number(size * .36, color: context.pp.isDark ? context.pp.ink : color)),
      );
}

/// Pulsing red dot used behind urgent lost-pet avatars (off with Reduce Motion).
class Ping extends StatefulWidget {
  const Ping({super.key, required this.child, this.color = const Color(0xFFD93A2B)});
  final Widget child;
  final Color color;
  @override
  State<Ping> createState() => _PingState();
}

class _PingState extends State<Ping> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (PPMotion.reduced(context)) {
      _a.stop();
    } else if (!_a.isAnimating) {
      _a.repeat();
    }
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
        Positioned.fill(
          child: AnimatedBuilder(
            animation: _a,
            builder: (_, _) => Transform.scale(
              scale: 1 + _a.value * .45,
              child: Opacity(opacity: (1 - _a.value) * .45, child: DecoratedBox(decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle))),
            ),
          ),
        ),
        widget.child,
      ]);
}

/// Star rating row.
class Stars extends StatelessWidget {
  const Stars(this.value, {super.key, this.size = 14});
  final double value;
  final double size;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < 5; i++)
          PPIcon(i < value.round() ? PPIcons.star.replaceFirst('fill="none"', 'fill="currentColor"') : PPIcons.star, size: size, color: const Color(0xFFE0A21B)),
      ]);
}

/// Small "Lost" / "Found" / "Reunited" pill.
Widget lostBadge(BuildContext context, LostPet l) {
  final c = context.pp;
  if (!l.open) return PPBadge('REUNITED', background: c.leafSoft, color: c.leaf, height: 22);
  return l.isLost ? PPBadge('LOST', background: c.redSoft, color: c.redText, height: 22) : PPBadge('FOUND', background: c.leafSoft, color: c.leaf, height: 22);
}


// ------------------------------------------------------------------ share

Future<void> shareText(String text, {String? subject}) => SharePlus.instance.share(ShareParams(text: text, subject: subject));

// ------------------------------------------------------------------ report

/// "Report this post" sheet with the REPORT_WHY reasons.
Future<void> showReportSheet(BuildContext context, {required String kind, required String ref}) async {
  final store = context.appRead.community;
  if (store.reported(kind, ref)) {
    toastPP(context, 'You already reported this. Thanks!');
    return;
  }
  String? why;
  final note = TextEditingController();
  final sent = await showPPSheet<bool>(
    context,
    title: 'Report',
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Our team checks every report. The poster isn\'t told who reported them.', style: PPText.body.copyWith(color: ctx.pp.ink2)),
        const SizedBox(height: 14),
        for (final r in CommunityStore.reportReasons) ...[
          PPChip(r, selected: why == r, showCheck: true, onTap: () => set(() => why = r)),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 6),
        PPField(label: 'Details (optional)', controller: note, maxLines: 3, hint: 'Anything that helps us check'),
        const SizedBox(height: 16),
        PPButton('Send report', kind: PPButtonKind.strong, onTap: why == null ? null : () => Navigator.pop(ctx, true)),
      ]),
    ),
  );
  if (sent == true && why != null) {
    store.report(kind: kind, ref: ref, why: why!, note: note.text);
    if (context.mounted) toastPP(context, 'Thanks. Our team will take a look.');
  }
  disposeAfterSheet([note]);
}

/// Tells people plainly that the community is sample data (there is no server).
class SampleNote extends StatelessWidget {
  const SampleNote({super.key});
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: c.amberSoft, borderRadius: BorderRadius.circular(14)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        PPIcon(PPIcons.warn, size: 16, color: c.amberText),
        const SizedBox(width: 8),
        Expanded(
          child: Text('Sample community: other people\'s posts and pets are examples. Your posts and messages are saved on this phone only and are not sent to anyone.',
              style: PPText.text(13, weight: 600, color: c.amberText)),
        ),
      ]),
    );
  }
}
