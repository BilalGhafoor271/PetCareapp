import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/avatar/avatar_spec.dart';
import '../../../core/avatar/pet_avatar.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../widgets/account_widgets.dart';

/// 01 · Log in: the first screen when signed out. Email + password, checked on this phone.
/// Links to Create account and the demo. Works as the app's root (AppGate) and as a pushed route.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _show = false, _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _logIn() async {
    final email = _email.text.trim();
    if (!kEmailRe.hasMatch(email)) {
      return setState(() => _error = 'Please check your email address.');
    }
    if (_password.text.isEmpty) {
      return setState(() => _error = 'Please enter your password.');
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final nav = Navigator.of(context);
    final err = await context.appRead.logIn(email, _password.text);
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _busy = false;
        _error = err;
      });
      return;
    }
    nav.popUntil(
      (r) => r.isFirst,
    ); // the gate now shows the app (or "add your pet")
  }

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
    return Scaffold(
      backgroundColor: c.ground,
      body: AutofillGroup(
        child: ListView(
          padding: EdgeInsets.fromLTRB(24, top + 18, 24, bottom + 20),
          children: [
            PPEnter(child: const BrandRow()),
            const SizedBox(height: 8),
            const SizedBox(height: 210, child: PetTrio()),
            const SizedBox(height: 8),
            PPEnter(
              index: 1,
              child: Text(
                'Welcome back',
                style: PPText.display(
                  34,
                  height: 38,
                  spacing: -1,
                  color: c.ink,
                ),
              ),
            ),
            const SizedBox(height: 6),
            PPEnter(
              index: 1,
              child: Text(
                'Log in to see your pets.',
                style: PPText.body.copyWith(color: c.ink2),
              ),
            ),
            const SizedBox(height: 20),
            PPEnter(
              index: 2,
              child: PPField(
                label: 'Email',
                controller: _email,
                hint: 'you@example.com',
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [
                  AutofillHints.email,
                  AutofillHints.username,
                ],
                error: _error != null && _error!.contains('email'),
              ),
            ),
            const SizedBox(height: 14),
            PPEnter(
              index: 2,
              child: PPField(
                label: 'Password',
                controller: _password,
                hint: 'Your password',
                obscure: !_show,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _logIn(),
                autofillHints: const [AutofillHints.password],
                trailing: ShowPasswordButton(
                  shown: _show,
                  onTap: () => setState(() => _show = !_show),
                ),
                helper: _error,
                error: _error != null,
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: PPTap(
                onTap: _busy ? null : () => Navigator.pushNamed(context, Routes.forgotPassword, arguments: _email.text.trim()),
                semanticLabel: 'Forgot password?',
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text('Forgot password?', style: PPText.label.copyWith(color: c.ink, decoration: TextDecoration.underline, decorationColor: c.line)),
                ),
              ),
            ),
            const SizedBox(height: 6),
            PPEnter(
              index: 3,
              child: PPButton(
                _busy ? 'One moment…' : 'Log in',
                trailingIcon: PPIcons.arrow,
                onTap: _busy ? null : _logIn,
              ),
            ),
            const SizedBox(height: 12),
            PPEnter(
              index: 3,
              child: PPButton(
                'Create an account',
                kind: PPButtonKind.secondary,
                onTap: _busy
                    ? null
                    : () => Navigator.pushNamed(context, Routes.signUp),
              ),
            ),
            const SizedBox(height: 4),
            PPTap(
              onTap: _busy ? null : _demo,
              semanticLabel: 'Try the demo account',
              child: SizedBox(
                height: 48,
                child: Center(
                  child: Text(
                    'Try the demo account',
                    style: PPText.text(16, weight: 700, color: c.ink),
                  ),
                ),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                PPIcon(PPIcons.lock, size: 14, color: c.muted),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    'Your account is saved only on this phone.',
                    style: PPText.caption.copyWith(color: c.muted),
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

/// Logo mark + "PawPilot".
class BrandRow extends StatelessWidget {
  const BrandRow({super.key});
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: c.ink,
            borderRadius: BorderRadius.circular(12),
          ),
          alignment: Alignment.center,
          child: PPIcon(PPIcons.paw, size: 22, color: const Color(0xFFFF8A3D)),
        ),
        const SizedBox(width: 10),
        Text('PawPilot', style: PPText.display(20, color: c.ink)),
      ],
    );
  }
}

/// Three floating pets (dog, cat, rabbit) on soft hills, from the design's welcome screen.
class PetTrio extends StatelessWidget {
  const PetTrio({super.key});
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final hill1 = c.isDark ? colorHex(c.soft) : '#DDE7CF';
    final hill2 = c.isDark ? colorHex(c.surface) : '#CBDAB9';
    final ground = colorHex(c.ground);
    final sun = colorHex(c.tanSoft);
    final hills =
        '<svg viewBox="0 0 390 300" xmlns="http://www.w3.org/2000/svg" preserveAspectRatio="none">'
        '<defs><linearGradient id="a" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="$hill2"/><stop offset="1" stop-color="$ground"/></linearGradient>'
        '<linearGradient id="b" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="$hill1"/><stop offset="1" stop-color="$ground"/></linearGradient></defs>'
        '<path d="M0 150 C80 110 170 125 240 145 C300 160 350 145 390 130 L390 300 L0 300Z" fill="url(#b)"/>'
        '<path d="M0 200 C90 175 160 190 230 208 C300 225 350 210 390 196 L390 300 L0 300Z" fill="url(#a)"/></svg>';
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth, h = box.maxHeight, k = (h / 210).clamp(.6, 1.2);
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: -24,
              right: -24,
              top: 0,
              bottom: 0,
              child: SvgPicture.string(hills, fit: BoxFit.fill),
            ),
            Positioned(
              right: 4,
              top: 4,
              child: Container(width: 56, height: 56, decoration: BoxDecoration(color: hexColor(sun), shape: BoxShape.circle)),
            ),
            Positioned(
              left: 0,
              top: h * .36,
              child: Bob(
                delay: .5,
                child: PetAvatar(
                  spec: const AvatarSpec(
                    species: 'cat',
                    fur: '#4A4A4F',
                    pattern: 'blaze',
                    mood: 'calm',
                    acc: 'collar',
                    accColor: '#2C6FBF',
                  ),
                  size: 96 * k,
                  background: '#FFFFFF',
                  label: 'Cat avatar',
                ),
              ),
            ),
            Positioned(
              right: 0,
              top: h * .40,
              child: Bob(
                delay: 1,
                child: PetAvatar(
                  spec: const AvatarSpec(
                    species: 'rabbit',
                    fur: '#EFD9B4',
                    pattern: 'none',
                    mood: 'happy',
                    acc: 'bow',
                    accColor: '#E26D9A',
                  ),
                  size: 90 * k,
                  background: '#FFFFFF',
                  label: 'Rabbit avatar',
                ),
              ),
            ),
            Positioned(
              left: (w - 150 * k) / 2,
              top: h * .06,
              child: Bob(
                child: PetAvatar(
                  spec: const AvatarSpec(
                    species: 'dog',
                    fur: '#D9A066',
                    pattern: 'patch',
                    mood: 'happy',
                    acc: 'bandana',
                    accColor: '#FF8A3D',
                  ),
                  size: 150 * k,
                  background: '#FFF8EE',
                  label: 'Dog avatar',
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
