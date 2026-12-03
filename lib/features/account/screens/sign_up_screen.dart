import 'package:material_ui/material_ui.dart';

import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/content.dart';
import '../widgets/account_widgets.dart';
import 'recovery_screens.dart';

/// 02 · Create account: name, email and password, saved only on this phone (the password as a hash).
/// Then the gate shows "add your pet".
class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});
  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  String? _error;
  String _errorField = ''; // 'email' | 'password' | 'confirm'
  bool _busy = false, _show = false;
  String _region = guessRegion(); // currency, units and the right helplines in SOS

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _continue() async {
    final email = _email.text.trim();
    void fail(String field, String msg) => setState(() {
      _errorField = field;
      _error = msg;
    });
    if (!kEmailRe.hasMatch(email)) {
      return fail('email', 'Please check your email address.');
    }
    if (_password.text.length < 8) {
      return fail('password', 'Use at least 8 characters.');
    }
    if (_confirm.text != _password.text) {
      return fail('confirm', "The passwords don't match.");
    }
    setState(() {
      _error = null;
      _errorField = '';
      _busy = true;
    });
    final nav = Navigator.of(context);
    final name = _name.text.trim();
    final err = await context.appRead.createAccount(
      email: email,
      password: _password.text,
      name: name.isEmpty ? null : name,
    );
    if (!mounted) return;
    if (err != null) {
      setState(() => _busy = false);
      return fail('email', err);
    }
    context.appRead.account.set((a) => a.region = _region);
    // Recovery code for a forgotten password (there is no email reset), shown once.
    final code = await context.appRead.newRecoveryCode();
    if (!mounted) return;
    await showRecoveryCode(context, code);
    // The gate now shows "add your pet" (or the tabs for a returning account).
    nav.popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: c.ground,
      body: AutofillGroup(
        child: ListView(
          padding: EdgeInsets.fromLTRB(24, top + 12, 24, 24),
          children: [
            const OnboardingBar(step: 1),
            const SizedBox(height: 22),
            PPEnter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Create your account',
                    style: PPText.largeTitle.copyWith(color: c.ink),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    "Save your pet's health history on this phone.",
                    style: PPText.body.copyWith(color: c.ink2),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 26),
            PPEnter(
              index: 1,
              child: PPField(
                label: 'Your name',
                controller: _name,
                hint: 'e.g. Sara',
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.name],
              ),
            ),
            const SizedBox(height: 16),
            PPEnter(
              index: 2,
              child: PPField(
                label: 'Email',
                controller: _email,
                hint: 'you@example.com',
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.email],
                helper: _errorField == 'email' ? _error : null,
                error: _errorField == 'email',
              ),
            ),
            const SizedBox(height: 16),
            PPEnter(
              index: 2,
              child: PPField(
                label: 'Password',
                controller: _password,
                hint: 'At least 8 characters',
                obscure: !_show,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.newPassword],
                trailing: ShowPasswordButton(
                  shown: _show,
                  onTap: () => setState(() => _show = !_show),
                ),
                helper: _errorField == 'password' ? _error : null,
                error: _errorField == 'password',
              ),
            ),
            const SizedBox(height: 16),
            PPEnter(
              index: 2,
              child: PPField(
                label: 'Confirm password',
                controller: _confirm,
                hint: 'Type it again',
                obscure: !_show,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _continue(),
                autofillHints: const [AutofillHints.newPassword],
                helper: _errorField == 'confirm' ? _error : null,
                error: _errorField == 'confirm',
              ),
            ),
            const SizedBox(height: 16),
            PPEnter(
              index: 2,
              child: _CountryField(code: _region, onChanged: (v) => setState(() => _region = v)),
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
                      child: Text(
                        'Everything stays on your phone. Nothing is uploaded.',
                        style: PPText.text(14, weight: 600, color: c.ink),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: PPBottomBar(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PPButton(
              _busy ? 'One moment…' : 'Create account',
              trailingIcon: PPIcons.arrow,
              onTap: _busy ? null : _continue,
            ),
            PPTap(
              onTap: () => Navigator.maybePop(context),
              semanticLabel: 'Already have an account? Log in',
              child: SizedBox(
                height: 44,
                child: Center(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: 'Already have an account? ',
                          style: PPText.text(14, color: c.ink2),
                        ),
                        TextSpan(
                          text: 'Log in',
                          style: PPText.text(14, weight: 800, color: c.ink),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'By continuing you agree to the ',
                  style: PPText.text(12, color: c.muted),
                ),
                _Link(
                  'Terms',
                  () => Navigator.pushNamed(
                    context,
                    Routes.legal,
                    arguments: 'terms',
                  ),
                ),
                Text(' and ', style: PPText.text(12, color: c.muted)),
                _Link(
                  'Privacy notice',
                  () => Navigator.pushNamed(
                    context,
                    Routes.legal,
                    arguments: 'privacy',
                  ),
                ),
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
      style: PPText.text(
        12,
        weight: 800,
        color: context.pp.ink,
      ).copyWith(decoration: TextDecoration.underline),
    ),
  );
}

/// The phone's own country, if PawPilot supports it (else United States).
String guessRegion() {
  final cc = (WidgetsBinding.instance.platformDispatcher.locale.countryCode ?? '').toUpperCase();
  final code = cc == 'GB' ? 'UK' : cc;
  return AppContent.instance.regions.any((r) => r.code == code) ? code : 'US';
}

/// "Country": sets money, units and the emergency helplines shown in SOS.
class _CountryField extends StatelessWidget {
  const _CountryField({required this.code, required this.onChanged});
  final String code;
  final ValueChanged<String> onChanged;

  Future<void> _pick(BuildContext context) async {
    final v = await showPPSheet<String>(context, title: 'Your country', builder: (ctx) {
      final c = ctx.pp;
      final list = AppContent.instance.regions;
      return Column(children: [
        for (final (i, r) in list.indexed)
          PPListRow(
            divider: i > 0,
            title: r.name,
            subtitle: r.currency,
            trailing: r.code == code ? PPIcon(PPIcons.check, color: c.leaf) : null,
            onTap: () => Navigator.pop(ctx, r.code),
          ),
      ]);
    });
    if (v != null) onChanged(v);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final r = AppContent.instance.region(code);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Country', style: PPText.label.copyWith(color: c.ink)),
      const SizedBox(height: 8),
      PPTap(
        onTap: () => _pick(context),
        semanticLabel: 'Country: ${r.name}. Tap to change',
        child: Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: c.line, width: 1.5)),
          child: Row(children: [
            Expanded(child: Text('${r.name} · ${r.currency}', style: PPText.text(16, color: c.ink))),
            PPIcon(PPIcons.down, size: 18, color: c.ink2),
          ]),
        ),
      ),
      const SizedBox(height: 6),
      Text('Used for money and the emergency helplines in SOS.', style: PPText.caption.copyWith(color: c.muted)),
    ]);
  }
}
