import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/avatar/avatar_spec.dart';
import '../../../core/avatar/pet_avatar.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../widgets/account_widgets.dart';

/// 01 · Log in: the first screen when signed out. Yolk hero with the logo and three pets, then
/// email + password (checked on this phone), Create account, Face ID and the demo link.
/// Works as the app's root (AppGate) and as a pushed route.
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
    nav.popUntil((r) => r.isFirst); // the gate now shows the app (or "add a pet")
  }

  Future<void> _demo() async {
    if (_busy) return;
    setState(() => _busy = true);
    final nav = Navigator.of(context);
    await context.appRead.startDemo();
    if (!mounted) return;
    nav.popUntil((r) => r.isFirst);
  }

  // There is no biometric package in the app yet, so Face ID can't unlock anything.
  void _faceId() => toastPP(context, "Face ID isn't set up yet. Log in with your password.");

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark, // dark status bar icons on the yolk hero, in both modes
      child: Scaffold(
        backgroundColor: c.ground,
        body: AutofillGroup(
          child: ListView(
            padding: EdgeInsets.only(bottom: bottom + 40),
            children: [
              const LoginHero(),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 24),
                    PPEnter(child: Text('Welcome back.', style: PPText.d1.copyWith(color: c.ink))),
                    const SizedBox(height: 6),
                    PPEnter(child: Text('Log in to see Milo, Miso and the rest of the family.', style: PPText.p.copyWith(color: c.ink2))),
                    const SizedBox(height: 18),
                    PPEnter(
                      index: 1,
                      child: PPField(
                        label: 'Email',
                        icon: PPIcons.mail,
                        controller: _email,
                        hint: 'you@example.com',
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.email, AutofillHints.username],
                        error: _error != null && _error!.contains('email'),
                      ),
                    ),
                    const SizedBox(height: 18),
                    PPEnter(
                      index: 1,
                      child: PPField(
                        label: 'Password',
                        icon: PPIcons.lock,
                        controller: _password,
                        hint: 'Your password',
                        obscure: !_show,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _logIn(),
                        autofillHints: const [AutofillHints.password],
                        trailing: ShowPasswordButton(shown: _show, onTap: () => setState(() => _show = !_show)),
                        helper: _error,
                        error: _error != null,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Align(
                      alignment: Alignment.centerRight,
                      child: UnderlineLink(
                        'Forgot password?',
                        size: 13,
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        onTap: _busy ? null : () => Navigator.pushNamed(context, Routes.forgotPassword, arguments: _email.text.trim()),
                      ),
                    ),
                    const SizedBox(height: 14),
                    PPEnter(index: 2, child: PPGoButton(_busy ? 'One moment…' : 'Log in', onTap: _busy ? null : _logIn)),
                    const SizedBox(height: 12),
                    PPEnter(
                      index: 2,
                      child: Row(children: [
                        Expanded(
                          child: PPButton('Create account', kind: PPButtonKind.outline, onTap: _busy ? null : () => Navigator.pushNamed(context, Routes.signUp)),
                        ),
                        const SizedBox(width: 10),
                        Expanded(child: PPButton('Face ID', kind: PPButtonKind.outline, icon: PPIcons.face, onTap: _faceId)),
                      ]),
                    ),
                    const SizedBox(height: 20),
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 6,
                      children: [
                        PPIcon(PPIcons.lock, size: 14, color: c.muted),
                        Text('Your account is saved only on this phone.', style: PPText.xs.copyWith(color: c.muted)),
                        UnderlineLink('Try the demo', size: 12, semanticLabel: 'Try the demo account', onTap: _busy ? null : _demo),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The yolk hero (design 01): logo + wordmark, Milo large bottom-right, Miso bottom-left, Thumper floating.
/// Yolk in light and dark mode.
class LoginHero extends StatelessWidget {
  const LoginHero({super.key});

  static Widget _pet(String key, String species, double size, String bg) =>
      PetAvatar(spec: AvatarSpec.forSpecies(species), photo: 'asset:assets/pets/$key.webp', size: size, background: bg, animate: false, label: '');

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    // the design's phone has a 54 pt status bar inside a 356 pt hero
    final h = 302 + top;
    return ExcludeSemantics(
      child: Container(
        height: h,
        clipBehavior: Clip.antiAlias,
        decoration: const BoxDecoration(color: PPColors.yolk, borderRadius: BorderRadius.vertical(bottom: Radius.circular(40))),
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned(right: -30, bottom: -34, child: _pet('milo', 'dog', 250, '#FBF3E6')),
          Positioned(left: 22, bottom: 28, child: _pet('miso', 'cat', 108, '#DCE5EC')),
          Positioned(left: 128, top: top + 64, child: _pet('thumper', 'rabbit', 72, '#FBF8F3')),
          Positioned(
            left: 24,
            top: top + 16,
            child: const Row(children: [
              PetleeMark(size: 30, fill: PPColors.onYolk, ink: PPColors.yolk),
              SizedBox(width: 8),
              PetleeWordmark(size: 26, color: PPColors.onYolk),
            ]),
          ),
        ]),
      ),
    );
  }
}
