import 'package:material_ui/material_ui.dart';

import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../widgets/account_widgets.dart';

/// 02 · Create account: name + email, saved only on this phone. Then the gate shows "add your pet".
class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});
  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  String? _error;
  bool _busy = false;

  static final _emailRe = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _continue() async {
    final email = _email.text.trim();
    if (!_emailRe.hasMatch(email)) {
      setState(() => _error = 'Please check your email address.');
      return;
    }
    setState(() {
      _error = null;
      _busy = true;
    });
    final nav = Navigator.of(context);
    final name = _name.text.trim();
    await context.appRead.signIn(email, name: name.isEmpty ? null : name);
    if (!mounted) return;
    // The gate now shows "add your pet" (or the tabs for a returning account).
    nav.popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: c.ground,
      body: ListView(
        padding: EdgeInsets.fromLTRB(24, top + 12, 24, 24),
        children: [
          const OnboardingBar(step: 1),
          const SizedBox(height: 22),
          PPEnter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Create your account', style: PPText.largeTitle.copyWith(color: c.ink)),
                const SizedBox(height: 8),
                Text("Save your pet's health history and share it with family. No password needed.", style: PPText.body.copyWith(color: c.ink2)),
              ],
            ),
          ),
          const SizedBox(height: 26),
          PPEnter(
            index: 1,
            child: PPField(label: 'Your name', controller: _name, hint: 'e.g. Sara', textInputAction: TextInputAction.next),
          ),
          const SizedBox(height: 16),
          PPEnter(
            index: 2,
            child: PPField(
              label: 'Email',
              controller: _email,
              hint: 'you@example.com',
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _continue(),
              helper: _error ?? 'Your account is saved only on this phone.',
            ),
          ),
          const SizedBox(height: 18),
          PPEnter(
            index: 3,
            child: PPCard(
              color: c.leafSoft,
              child: Row(
                children: [
                  PPIcon(PPIcons.lock, size: 18, color: c.leaf),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text('Everything stays on your phone. Nothing is uploaded.', style: PPText.text(14, weight: 600, color: c.ink)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: PPBottomBar(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PPButton(_busy ? 'One moment…' : 'Continue', trailingIcon: PPIcons.arrow, onTap: _busy ? null : _continue),
            const SizedBox(height: 10),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('By continuing you agree to the ', style: PPText.text(12, color: c.muted)),
                _Link('Terms', () => Navigator.pushNamed(context, Routes.legal, arguments: 'terms')),
                Text(' and ', style: PPText.text(12, color: c.muted)),
                _Link('Privacy notice', () => Navigator.pushNamed(context, Routes.legal, arguments: 'privacy')),
                Text('.', style: PPText.text(12, color: c.muted)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Link extends StatelessWidget {
  const _Link(this.text, this.onTap);
  final String text;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Text(
      text,
      style: PPText.text(12, weight: 800, color: context.pp.ink).copyWith(decoration: TextDecoration.underline),
    ),
  );
}
