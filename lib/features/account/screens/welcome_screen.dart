import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/avatar/avatar_spec.dart';
import '../../../core/avatar/pet_avatar.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../widgets/account_widgets.dart';

/// 01 · Welcome: three floating pet avatars, one promise, Get started or try the demo.
/// Works as the app's root (AppGate) and as a pushed route.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});
  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  bool _busy = false;

  Future<void> _demo() async {
    if (_busy) return;
    setState(() => _busy = true);
    final nav = Navigator.of(context);
    await context.appRead.startDemo();
    if (!mounted) return;
    nav.popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final top = MediaQuery.paddingOf(context).top;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final hill1 = c.isDark ? colorHex(c.soft) : '#DDE7CF';
    final hill2 = c.isDark ? colorHex(c.surface) : '#CBDAB9';
    final ground = colorHex(c.ground);
    final sun = colorHex(c.tanSoft);
    final hills =
        '<svg viewBox="0 0 390 520" xmlns="http://www.w3.org/2000/svg" preserveAspectRatio="none">'
        '<defs><linearGradient id="a" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="$hill2"/><stop offset="1" stop-color="$ground"/></linearGradient>'
        '<linearGradient id="b" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="$hill1"/><stop offset="1" stop-color="$ground"/></linearGradient></defs>'
        '<circle cx="318" cy="110" r="38" fill="$sun"/>'
        '<path d="M0 300 C80 250 170 270 240 292 C300 310 350 290 390 270 L390 520 L0 520Z" fill="url(#b)"/>'
        '<path d="M0 360 C90 330 160 350 230 372 C300 392 350 372 390 356 L390 520 L0 520Z" fill="url(#a)"/></svg>';

    return Scaffold(
      backgroundColor: c.ground,
      body: Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: 520 + top * .5,
            child: SvgPicture.string(hills, fit: BoxFit.fill),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(24, top + 18, 24, bottom + 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PPEnter(
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(color: c.ink, borderRadius: BorderRadius.circular(12)),
                        alignment: Alignment.center,
                        child: PPIcon(PPIcons.paw, size: 22, color: const Color(0xFFFF8A3D)),
                      ),
                      const SizedBox(width: 10),
                      Text('PawPilot', style: PPText.display(20, color: c.ink)),
                    ],
                  ),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final w = box.maxWidth;
                      final k = (box.maxHeight / 330).clamp(.6, 1.2);
                      return Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned(
                            left: 0,
                            top: box.maxHeight * .42,
                            child: Bob(
                              delay: .5,
                              child: PetAvatar(
                                spec: const AvatarSpec(species: 'cat', fur: '#4A4A4F', pattern: 'blaze', mood: 'calm', acc: 'collar', accColor: '#2C6FBF'),
                                size: 120 * k,
                                background: '#FFFFFF',
                                label: 'Cat avatar',
                              ),
                            ),
                          ),
                          Positioned(
                            right: 0,
                            top: box.maxHeight * .46,
                            child: Bob(
                              delay: 1,
                              child: PetAvatar(
                                spec: const AvatarSpec(species: 'rabbit', fur: '#EFD9B4', pattern: 'none', mood: 'happy', acc: 'bow', accColor: '#E26D9A'),
                                size: 112 * k,
                                background: '#FFFFFF',
                                label: 'Rabbit avatar',
                              ),
                            ),
                          ),
                          Positioned(
                            left: (w - 176 * k) / 2,
                            top: box.maxHeight * .18,
                            child: Bob(
                              child: PetAvatar(
                                spec: const AvatarSpec(species: 'dog', fur: '#D9A066', pattern: 'patch', mood: 'happy', acc: 'bandana', accColor: '#FF8A3D'),
                                size: 176 * k,
                                background: '#FFF8EE',
                                label: 'Dog avatar',
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                PPEnter(
                  index: 1,
                  child: Text('Every pet deserves a copilot.', style: PPText.display(40, height: 42, spacing: -1.2, color: c.ink)),
                ),
                const SizedBox(height: 14),
                PPEnter(
                  index: 2,
                  child: Text('Daily health, costs and care in one place, with an AI that knows your pet by name.', style: PPText.text(17, height: 24, color: c.ink2)),
                ),
                const SizedBox(height: 24),
                PPEnter(
                  index: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      PPButton('Get started', trailingIcon: PPIcons.arrow, onTap: () => Navigator.pushNamed(context, Routes.signUp)),
                      const SizedBox(height: 6),
                      PPTap(
                        onTap: _busy ? null : _demo,
                        semanticLabel: 'Try the demo account',
                        child: SizedBox(
                          height: 48,
                          child: Center(
                            child: Text(_busy ? 'Opening the demo…' : 'Try the demo account', style: PPText.text(16, weight: 700, color: c.ink)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
