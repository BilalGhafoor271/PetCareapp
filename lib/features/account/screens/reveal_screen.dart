import 'package:material_ui/material_ui.dart';

import '../../../core/avatar/pet_avatar.dart';
import '../../../core/format.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/pets_store.dart';
import '../cross.dart';
import '../widgets/account_widgets.dart';

/// 05 · Meet your pet: paw confetti, ripples and the avatar popping in. Arguments: String petId.
class RevealScreen extends StatefulWidget {
  const RevealScreen({super.key});
  @override
  State<RevealScreen> createState() => _RevealScreenState();
}

class _RevealScreenState extends State<RevealScreen> with TickerProviderStateMixin {
  late final AnimationController _loop = AnimationController(vsync: this, duration: const Duration(seconds: 12))..repeat();
  late final AnimationController _pop = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  late final CurvedAnimation _popCurve = CurvedAnimation(parent: _pop, curve: const Cubic(.2, .9, .3, 1.2));

  static const _bg = Color(0xFF1F3A2E);
  static const _confetti = [Color(0xFFFF8A3D), Color(0xFF8FC2F5), Color(0xFFFFD27A), Color(0xFFB7E0C2), Color(0xFFFFB98A)];

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 150), () {
      if (mounted) _pop.forward();
    });
  }

  @override
  void dispose() {
    _loop.dispose();
    _popCurve.dispose();
    _pop.dispose();
    super.dispose();
  }

  String _facts(Pet p, String unit) => [
    if (p.breed.isNotEmpty) p.breed else p.speciesLabel,
    if (p.ageYears != null) p.ageYears! < 1 ? p.ageLabel : '${p.ageYears!.floor()} ${p.ageYears!.floor() == 1 ? 'year' : 'years'}',
    if (p.weightKg != null) Fmt.weight(p.weightKg!, unit),
  ].join(' · ');

  Widget _confettiLayer(Size size) => AnimatedBuilder(
    animation: _loop,
    builder: (_, _) {
      final secs = _loop.value * 12;
      return Stack(
        children: [
          for (var i = 0; i < 16; i++)
            () {
              final dur = 3.6 + (i % 4) * .5;
              final delay = (i * .37) % 4;
              final t = ((secs - delay) % dur) / dur;
              if (secs < delay) return const SizedBox.shrink();
              final sz = 14.0 + (i * 7) % 14;
              final opacity = t < .1 ? t / .1 : 1 - t;
              return Positioned(
                left: (i * 53) % (size.width - 20),
                top: -60 + t * (size.height + 60),
                child: Opacity(
                  opacity: opacity.clamp(0, 1),
                  child: Transform.rotate(
                    angle: t * 4.2,
                    child: PPIcon(PPIcons.paw, size: sz, color: _confetti[i % 5]),
                  ),
                ),
              );
            }(),
        ],
      );
    },
  );

  Widget _ripple(Color color, double offset) => AnimatedBuilder(
    animation: _loop,
    builder: (_, _) {
      final t = ((_loop.value * 12 + offset) % 2.4) / 2.4;
      return Transform.scale(
        scale: .6 + t,
        child: Opacity(
          opacity: (.6 * (1 - t)).clamp(0, 1),
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: color, width: 2),
            ),
          ),
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final arg = ModalRoute.of(context)?.settings.arguments;
    final pet = (arg is String ? app.pets.byId(arg) : null) ?? app.pets.active;
    final reduced = PPMotion.reduced(context);
    final media = MediaQuery.sizeOf(context);
    final pad = MediaQuery.paddingOf(context);
    if (pet == null) {
      return Scaffold(
        backgroundColor: _bg,
        body: Center(child: PPButton('Continue', expand: false, onTap: () => popToRoot(context))),
      );
    }
    final next = app.upcomingFor(pet.id, limit: 1).firstOrNull;
    final avatarSize = (media.height * .3).clamp(160.0, 240.0);
    final popCurve = _popCurve;

    return Scaffold(
      backgroundColor: _bg,
      body: Stack(
        children: [
          if (!reduced) Positioned.fill(child: ExcludeSemantics(child: _confettiLayer(media))),
          ListView(
            padding: EdgeInsets.fromLTRB(20, pad.top + 40, 20, 24),
            children: [
              Center(
                child: SizedBox(
                  width: avatarSize,
                  height: avatarSize,
                  child: Stack(
                    children: [
                      if (!reduced) ...[Positioned.fill(child: _ripple(const Color(0xFFFF8A3D), 0)), Positioned.fill(child: _ripple(const Color(0xFF8FC2F5), 1.2))],
                      Positioned.fill(
                        child: reduced
                            ? PetAvatar(spec: pet.avatar, size: avatarSize, background: '#EEF2E6', label: "${pet.name}'s avatar")
                            : AnimatedBuilder(
                                animation: popCurve,
                                builder: (_, child) {
                                  final v = popCurve.value;
                                  final scale = v < .6 ? .4 + (1.08 - .4) * (v / .6) : 1.08 - .08 * ((v - .6) / .4);
                                  final rot = v < .6 ? -8 + 10 * (v / .6) : 2 - 2 * ((v - .6) / .4);
                                  return Opacity(
                                    opacity: (v / .6).clamp(0, 1),
                                    child: Transform.rotate(
                                      angle: rot * 3.14159 / 180,
                                      child: Transform.scale(scale: scale, child: child),
                                    ),
                                  );
                                },
                                child: PetAvatar(spec: pet.avatar, size: avatarSize, background: '#EEF2E6', label: "${pet.name}'s avatar"),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 36),
              PPEnter(
                index: 3,
                child: Text(
                  'PROFILE READY',
                  textAlign: TextAlign.center,
                  style: PPText.text(15, weight: 700, color: const Color(0xFFFFB98A)).copyWith(letterSpacing: .4),
                ),
              ),
              const SizedBox(height: 8),
              PPEnter(
                index: 3,
                child: Text(
                  'Meet ${pet.name}',
                  textAlign: TextAlign.center,
                  style: PPText.display(48, height: 50, spacing: -1.4, color: Colors.white),
                ),
              ),
              const SizedBox(height: 8),
              PPEnter(
                index: 4,
                child: Text(
                  _facts(pet, app.account.weightUnit),
                  textAlign: TextAlign.center,
                  style: PPText.text(17, color: const Color(0xFFCFE0D4)),
                ),
              ),
              const SizedBox(height: 28),
              PPEnter(
                index: 5,
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .08),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: Colors.white.withValues(alpha: .12)),
                  ),
                  child: Column(
                    children: [
                      _InfoLine(
                        icon: next?.icon ?? PPIcons.calendar,
                        iconColor: const Color(0xFFFFB98A),
                        iconBg: const Color(0x2EFF8A3D),
                        text: next == null ? 'Daily care checklist is ready for ${pet.name}' : '${next.title}: reminder set for ',
                        bold: next == null ? null : Fmt.date(next.due),
                      ),
                      const SizedBox(height: 12),
                      _InfoLine(icon: PPIcons.spark, iconColor: const Color(0xFF8FC2F5), iconBg: const Color(0x2E8FC2F5), text: "PawPilot AI now knows ${pet.name}'s age, weight and breed"),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 120),
            ],
          ),
          Positioned(
            left: 20,
            right: 20,
            bottom: pad.bottom + 20,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                PPButton("Go to ${pet.name}'s home", onTap: () => popToRoot(context)),
                const SizedBox(height: 10),
                Text(
                  "Change ${pet.name}'s look anytime in Settings › Pets",
                  textAlign: TextAlign.center,
                  style: PPText.text(13, color: const Color(0xFFB9CCBF)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.icon, required this.iconColor, required this.iconBg, required this.text, this.bold});
  final String icon;
  final Color iconColor;
  final Color iconBg;
  final String text;
  final String? bold;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      PPIconBox(icon, background: iconBg, color: iconColor, size: 36, radius: 11),
      const SizedBox(width: 12),
      Expanded(
        child: Text.rich(
          TextSpan(
            text: text,
            children: [
              if (bold != null)
                TextSpan(
                  text: bold,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                ),
            ],
          ),
          style: PPText.text(15, color: const Color(0xFFE6EFE8)),
        ),
      ),
    ],
  );
}
