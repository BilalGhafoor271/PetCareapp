import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/avatar/pet_cutout.dart';
import '../../../core/avatar/pet_avatar.dart';
import '../../../core/format.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/pets_store.dart';
import '../cross.dart';
import '../widgets/account_widgets.dart';

/// 07 · Profile reveal: "PROFILE READY · Meet Milo." on yolk (in light and dark mode).
/// The pet's photo pops in inside a dashed ring with breed and weight tags. Arguments: String petId.
class RevealScreen extends StatefulWidget {
  const RevealScreen({super.key});
  @override
  State<RevealScreen> createState() => _RevealScreenState();
}

class _RevealScreenState extends State<RevealScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _pop = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  late final CurvedAnimation _popCurve = CurvedAnimation(parent: _pop, curve: const Cubic(.2, .9, .3, 1.2));

  static const _ink = Color(0xFF1F1B16);
  static const _cream = Color(0xFFFBF8F3);

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 120), () {
      if (mounted) _pop.forward();
    });
  }

  @override
  void dispose() {
    _popCurve.dispose();
    _pop.dispose();
    super.dispose();
  }

  String _age(Pet p) {
    final y = p.ageYears;
    if (y == null) return '';
    return y < 1 ? p.ageLabel : '${y.floor()} ${y.floor() == 1 ? 'year' : 'years'}';
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final arg = ModalRoute.of(context)?.settings.arguments;
    final pet = (arg is String ? app.pets.byId(arg) : null) ?? app.pets.active;
    final pad = MediaQuery.paddingOf(context);
    final width = MediaQuery.sizeOf(context).width;
    if (pet == null) {
      return Scaffold(
        backgroundColor: PPColors.yolk,
        body: Center(child: PPButton('Continue', expand: false, onTap: () => popToRoot(context))),
      );
    }
    final unit = app.account.weightUnit;
    final breed = pet.breed.isNotEmpty ? pet.breed : pet.speciesLabel;
    final weight = pet.weightKg == null ? null : Fmt.weight(pet.weightKg!, unit);
    final facts = [breed, _age(pet), ?weight].where((s) => s.isNotEmpty).join(' · ');
    final next = app.upcomingFor(pet.id, limit: 1).firstOrNull;
    final ring = math.min(300.0, width - 40);
    final reduced = PPMotion.reduced(context);

    final photo = PetAvatar(
      spec: pet.avatar,
      photo: pet.photoPath,
      size: ring - 44,
      background: pet.photoBg ?? '#FBF3E6',
      animate: pet.photoPath == null || isCutout(pet.photoPath),
      label: "${pet.name}'s photo",
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: PPColors.yolk,
        body: Stack(children: [
          ListView(
            padding: EdgeInsets.fromLTRB(20, pad.top, 20, pad.bottom + 150),
            children: [
              SizedBox(
                height: 52,
                child: Row(children: [
                  Expanded(child: Text('PROFILE READY', style: PPText.eyebrow.copyWith(color: _ink))),
                  PPTap(
                    onTap: () => Navigator.pushNamed(context, Routes.studio, arguments: pet.id),
                    semanticLabel: "Change ${pet.name}'s photo",
                    child: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _ink.withValues(alpha: .08),
                        border: Border.all(color: _ink.withValues(alpha: .1)),
                      ),
                      alignment: Alignment.center,
                      child: const PPIcon(PPIcons.edit, size: 18, color: _ink),
                    ),
                  ),
                ]),
              ),
              const SizedBox(height: 6),
              Center(
                child: SizedBox(
                  width: ring,
                  height: ring,
                  child: Stack(clipBehavior: Clip.none, children: [
                    Positioned.fill(child: CustomPaint(painter: _DashedRing(_ink.withValues(alpha: .25)))),
                    Positioned(
                      left: 22,
                      top: 22,
                      child: reduced
                          ? photo
                          : AnimatedBuilder(
                              animation: _popCurve,
                              builder: (_, child) {
                                final v = _popCurve.value;
                                return Opacity(opacity: v.clamp(0.0, 1.0), child: Transform.scale(scale: .6 + .4 * v, child: child));
                              },
                              child: photo,
                            ),
                    ),
                    Positioned(left: -6, top: ring * 70 / 300, child: _Tag(text: breed, icon: PPIcons.paw, background: _ink, color: PPColors.yolk)),
                    if (weight != null) Positioned(right: -4, bottom: ring * 64 / 300, child: _Tag(text: weight, background: _cream, color: _ink)),
                  ]),
                ),
              ),
              const SizedBox(height: 18),
              PPEnter(
                index: 2,
                child: Text(
                  'Meet\n${pet.name}.',
                  style: PPText.display(64, height: 57.6, weight: 800, spacing: -3.2, color: _ink),
                ),
              ),
              const SizedBox(height: 10),
              PPEnter(index: 2, child: Text(facts, style: PPText.text(15, color: const Color(0xFF4A4036)))),
              const SizedBox(height: 18),
              PPEnter(
                index: 3,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(color: _ink.withValues(alpha: .07), borderRadius: BorderRadius.circular(20)),
                  child: Column(children: [
                    _Line(
                      icon: next?.icon ?? PPIcons.cal,
                      text: next == null ? 'Daily care checklist is ready for ${pet.name}' : '${next.title} reminder set for ',
                      bold: next == null ? null : Fmt.date(next.due),
                    ),
                    Container(height: 1, color: _ink.withValues(alpha: .1)),
                    _Line(icon: PPIcons.ask, text: "Petlee AI now knows ${pet.name}'s age, weight and breed"),
                  ]),
                ),
              ),
            ],
          ),
          // dock: ink "go" button (fixed colours on yolk) + note
          Positioned(
            left: 20,
            right: 20,
            bottom: pad.bottom + 12,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              PPTap(
                onTap: () => popToRoot(context),
                semanticLabel: "Go to ${pet.name}'s home",
                child: Container(
                  height: 60,
                  padding: const EdgeInsets.fromLTRB(24, 0, 6, 0),
                  decoration: BoxDecoration(color: _ink, borderRadius: BorderRadius.circular(999)),
                  child: ExcludeSemantics(
                    child: Row(children: [
                      Expanded(
                        child: Text("Go to ${pet.name}'s home",
                            style: PPText.headline.copyWith(color: _cream, fontSize: 16.5), maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                      Container(
                        width: 48,
                        height: 48,
                        decoration: const BoxDecoration(color: PPColors.yolk, shape: BoxShape.circle),
                        alignment: Alignment.center,
                        child: const PPIcon(PPIcons.arrow, size: 22, color: _ink),
                      ),
                    ]),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text("Change ${pet.name}'s look anytime in Settings › Pets",
                  textAlign: TextAlign.center, style: PPText.text(12, color: const Color(0xFF6B5A2A))),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.text, required this.background, required this.color, this.icon});
  final String text;
  final Color background;
  final Color color;
  final String? icon;
  @override
  Widget build(BuildContext context) => Container(
        height: 30,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(999)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[PPIcon(icon!, size: 14, color: color), const SizedBox(width: 5)],
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 180),
            child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: PPText.text(12.5, weight: 700, color: color)),
          ),
        ]),
      );
}

class _Line extends StatelessWidget {
  const _Line({required this.icon, required this.text, this.bold});
  final String icon;
  final String text;
  final String? bold;
  static const _ink = Color(0xFF1F1B16);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(children: [
          PPIcon(icon, size: 18, color: _ink),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(text: text, children: [
                if (bold != null) TextSpan(text: bold, style: const TextStyle(fontWeight: FontWeight.w700)),
              ]),
              style: PPText.text(13.5, height: 18, color: _ink),
            ),
          ),
        ]),
      );
}

/// 1.5 px dashed circle (design: `border: 1.5px dashed rgba(31,27,22,.25)`).
class _DashedRing extends CustomPainter {
  _DashedRing(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final r = size.width / 2 - .75;
    final center = size.center(Offset.zero);
    final n = (2 * math.pi * r / 7).floor(); // ~4 px dash + 3 px gap
    final step = 2 * math.pi / n;
    for (var i = 0; i < n; i++) {
      canvas.drawArc(Rect.fromCircle(center: center, radius: r), i * step, step * 4 / 7, false, paint);
    }
  }

  @override
  bool shouldRepaint(_DashedRing old) => old.color != color;
}
