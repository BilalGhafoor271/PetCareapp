import 'package:material_ui/material_ui.dart';

import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/cloud.dart';
import '../../chat/chat_hub.dart';
import '../widgets/account_widgets.dart';
import '../widgets/crew.dart';

/// 01 · Log in: the first screen when signed out ("Cartoon crew"): the logo and the cartoon pets
/// on yellow, then email, password, Log in, and a link to create an account.
/// Works as the app's root (AppGate) and as a pushed route.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _show = false, _busy = false, _typingPassword = false;
  String? _error;
  bool _errorOnLogin = false; // the message is about the email or username (else the password)

  @override
  void initState() {
    super.initState();
    // the online login ended by itself: fill in the email (the screen says why below)
    final ended = context.appRead.loginEnded.value;
    if (ended != null) _email.text = ended;
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _logIn() async {
    final email = _email.text.trim(); // the email or the @username
    void fail(String msg, {bool login = false}) => setState(() {
      _error = msg;
      _errorOnLogin = login;
    });
    if (email.isEmpty) return fail('Enter your email or username.', login: true);
    if (AppServices.isUsernameLogin(email)) {
      if (ChatHub.usernameProblem(email.replaceFirst('@', '')) != null) return fail('That username is not right. Please check it.', login: true);
    } else if (!kEmailRe.hasMatch(email)) {
      return fail('That is not a valid email address. Please check it.', login: true);
    }
    if (_password.text.isEmpty) return fail('Please enter your password.');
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
        // "no account with this email/username" belongs under the first box; the rest
        // (wrong password, too many tries, no internet) under the password
        _errorOnLogin = err == Cloud.noAccount || err == Cloud.noUsername || err.startsWith('No account');
      });
      return;
    }
    nav.popUntil((r) => r.isFirst); // the gate now shows the app (or "add a pet")
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return CrewPage(
      logo: true,
      shy: _typingPassword && !_show, // the pets look away while the password is typed
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Welcome back!',
              textAlign: TextAlign.center,
              style: PPText.d2.copyWith(color: c.ink),
            ),
            const SizedBox(height: 6),
            Text(
              context.app.loginEnded.value != null ? 'Your login ended on this phone. Log in again: your pets and records are safe.' : 'The gang missed you.',
              textAlign: TextAlign.center,
              style: PPText.p.copyWith(color: c.ink2),
            ),
            const SizedBox(height: 16),
            PPField(
              label: 'Email or username',
              icon: PPIcons.user,
              controller: _email,
              hint: 'Your email or @username',
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email, AutofillHints.username],
              onChanged: (_) {
                if (_errorOnLogin && _error != null) setState(() => _error = null);
              },
              helper: _errorOnLogin ? _error : null,
              error: _errorOnLogin && _error != null,
            ),
            EmailTypoHint(_email, onFixed: () => setState(() => _error = null)),
            const SizedBox(height: 13),
            Focus(
              canRequestFocus: false, // only listens: the text field inside takes the focus
              skipTraversal: true,
              onFocusChange: (f) => setState(() => _typingPassword = f),
              child: PPField(
                label: 'Password',
                icon: PPIcons.lock,
                controller: _password,
                hint: 'Your password',
                obscure: !_show,
                password: true,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _logIn(),
                autofillHints: const [AutofillHints.password],
                trailing: ShowPasswordButton(shown: _show, onTap: () => setState(() => _show = !_show)),
                onChanged: (_) {
                  if (!_errorOnLogin && _error != null) setState(() => _error = null);
                },
                helper: _errorOnLogin ? null : _error,
                error: !_errorOnLogin && _error != null,
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: UnderlineLink(
                'Forgot password?',
                size: 13,
                padding: const EdgeInsets.symmetric(vertical: 8),
                onTap: _busy ? null : () => Navigator.pushNamed(context, Routes.forgotPassword, arguments: _email.text.trim()),
              ),
            ),
            const SizedBox(height: 6),
            PPGoButton(_busy ? 'One moment…' : 'Log in', onTap: _busy ? null : _logIn),
            const SizedBox(height: 14),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('New here? ', style: PPText.text(14, color: c.ink2)),
                UnderlineLink('Create an account', size: 14, onTap: _busy ? null : () => Navigator.pushNamed(context, Routes.signUp)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
