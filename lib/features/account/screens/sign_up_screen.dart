import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/content.dart';
import '../widgets/account_widgets.dart';
import 'recovery_screens.dart';

/// 02 · Create account: name, email and password; the account is made online (Supabase).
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
  late final _logInTap = TapGestureRecognizer()..onTap = () => Navigator.maybePop(context);
  late final _termsTap = TapGestureRecognizer()..onTap = () => Navigator.pushNamed(context, Routes.legal, arguments: 'terms');

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    _logInTap.dispose();
    _termsTap.dispose();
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
    // Phone-only accounts get a recovery code for a forgotten password, shown once.
    // Online accounts reset it with a code sent by email instead.
    if (!context.appRead.online) {
      final code = await context.appRead.newRecoveryCode();
      if (!mounted) return;
      await showRecoveryCode(context, code);
    }
    // The gate now shows "add your pet" (or the tabs for a returning account).
    nav.popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final noteStyle = PPText.xs.copyWith(color: c.muted);
    return Scaffold(
      backgroundColor: c.ground,
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          // nav bar: back · step dots (design `nb` with `.dots` on the right)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
            child: SizedBox(
              height: 52,
              child: Row(children: [
                PPIconButton(PPIcons.back, label: 'Back', onTap: () => Navigator.of(context).maybePop()),
                const Spacer(),
                const Padding(padding: EdgeInsets.only(right: 10), child: PPStepDots(step: 1)),
              ]),
            ),
          ),
          Expanded(
            child: AutofillGroup(
              child: ListView(
                padding: EdgeInsets.fromLTRB(20, 2, 20, 40 + MediaQuery.paddingOf(context).bottom),
                children: [
                  PPEnter(child: Text('Create your account', style: PPText.d2.copyWith(color: c.ink))),
                  const SizedBox(height: 6),
                  PPEnter(child: Text("Save your pet's health history.", style: PPText.p.copyWith(color: c.ink2))),
                  const SizedBox(height: 18),
                  PPEnter(
                    index: 1,
                    child: PPField(
                      label: 'Your name',
                      controller: _name,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.name],
                    ),
                  ),
                  const SizedBox(height: 18),
                  PPEnter(
                    index: 1,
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
                  const SizedBox(height: 18),
                  PPEnter(
                    index: 2,
                    child: PPField(
                      label: 'Password',
                      controller: _password,
                      hint: 'At least 8 characters',
                      obscure: !_show,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.newPassword],
                      trailing: ShowPasswordButton(shown: _show, onTap: () => setState(() => _show = !_show)),
                      helper: _errorField == 'password' ? _error : null,
                      error: _errorField == 'password',
                    ),
                  ),
                  const SizedBox(height: 18),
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
                  const SizedBox(height: 18),
                  PPEnter(index: 3, child: _CountryField(code: _region, onChanged: (v) => setState(() => _region = v))),
                ],
              ),
            ),
          ),
        ]),
      ),
      bottomNavigationBar: PPBottomBar(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PPGoButton(_busy ? 'One moment…' : 'Create account', onTap: _busy ? null : _continue),
            const SizedBox(height: 10),
            // "Already have an account? Log in · By continuing you agree to the Terms"
            Text.rich(
              TextSpan(children: [
                const TextSpan(text: 'Already have an account? '),
                TextSpan(text: 'Log in', style: UnderlineLink.style(context, 12), recognizer: _logInTap),
                const TextSpan(text: ' · By continuing you agree to the '),
                TextSpan(text: 'Terms', style: UnderlineLink.style(context, 12), recognizer: _termsTap),
              ]),
              textAlign: TextAlign.center,
              style: noteStyle.copyWith(height: 1.45),
            ),
          ],
        ),
      ),
    );
  }
}

/// The phone's own country, if Petlee supports it (else United States).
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
      Padding(padding: const EdgeInsets.fromLTRB(2, 0, 2, 8), child: Text('Country', style: PPText.label.copyWith(color: c.ink2))),
      PPTap(
        onTap: () => _pick(context),
        semanticLabel: 'Country: ${r.name}. Tap to change',
        child: Container(
          height: 54,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: c.line)),
          child: Row(children: [
            PPBadge(r.code, background: c.btn, color: c.btnFg, height: 26),
            const SizedBox(width: 10),
            Expanded(child: Text('${r.name} · ${r.currency}', style: PPText.text(15.5, color: c.ink), maxLines: 1, overflow: TextOverflow.ellipsis)),
            PPIcon(PPIcons.down, size: 18, color: c.ink),
          ]),
        ),
      ),
      const SizedBox(height: 8),
      Text('Sets your currency and the emergency helplines in SOS.', style: PPText.xs.copyWith(color: c.muted)),
    ]);
  }
}
