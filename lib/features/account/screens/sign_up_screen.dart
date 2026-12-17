import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/content.dart';
import '../../chat/chat_hub.dart';
import '../../chat/chat_safety.dart';
import '../widgets/account_widgets.dart';
import '../widgets/crew.dart';
import 'recovery_screens.dart';

/// 02 · Create account ("Cartoon crew"): name, a unique @username (suggested from the name and
/// email, checked as it is typed), email, password and country, on yellow with the cartoon pets.
/// Then the gate shows "add your pet".
class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});
  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  Timer? _userWait;
  String? _userNote; // "@x is available" / problem
  bool _userFree = false, _userTyped = false;
  String? _error;
  String _errorField = ''; // 'username' | 'email' | 'password'
  bool _busy = false, _show = false, _typingPassword = false;
  String _region = guessRegion(); // currency, units and the right helplines in SOS
  late final _termsTap = TapGestureRecognizer()..onTap = () => Navigator.pushNamed(context, Routes.legal, arguments: 'terms');

  @override
  void initState() {
    super.initState();
    _password.addListener(() => setState(() {})); // strength bar
    // name and email feed the username suggestions
    _name.addListener(() => setState(() {}));
    _email.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _email.dispose();
    _password.dispose();
    _userWait?.cancel();
    _termsTap.dispose();
    super.dispose();
  }

  /// Checks the username as it is typed (format at once, availability after a short pause).
  void _checkUsername(String v) {
    _userWait?.cancel();
    final u = v.trim().toLowerCase();
    final bad = u.isEmpty ? null : ChatHub.usernameProblem(u);
    setState(() {
      _userFree = false;
      _userNote = bad;
      if (_errorField == 'username') _errorField = '';
    });
    if (bad != null || u.isEmpty) return;
    _userWait = Timer(const Duration(milliseconds: 400), () async {
      final db = context.appRead.cloud?.client;
      if (db == null) return;
      final free = await ChatHub.usernameFree(db, u);
      if (!mounted || _username.text.trim().toLowerCase() != u) return;
      setState(() {
        _userFree = free == true;
        _userNote = free == null ? null : (free ? '@$u is available' : '@$u is taken. Try another one');
      });
    });
  }

  void _pickUsername(String u) {
    _username.text = u;
    _username.selection = TextSelection.collapsed(offset: u.length);
    _checkUsername(u);
  }

  Future<void> _continue() async {
    final email = _email.text.trim();
    void fail(String field, String msg) => setState(() {
      _errorField = field;
      _error = msg;
    });
    final online = context.appRead.cloud != null;
    final username = _username.text.trim().toLowerCase();
    if (online) {
      final bad = ChatHub.usernameProblem(username);
      if (bad != null) return fail('username', username.isEmpty ? 'Choose a username. People find you by it.' : bad);
    }
    if (!kEmailRe.hasMatch(email)) return fail('email', 'Please check your email address.');
    if (_password.text.length < 8) return fail('password', 'Use at least 8 characters.');
    setState(() {
      _error = null;
      _errorField = '';
      _busy = true;
    });
    if (online) {
      final free = await ChatHub.usernameFree(context.appRead.cloud!.client, username);
      if (!mounted) return;
      if (free == false) {
        setState(() => _busy = false);
        return fail('username', '@$username is taken. Try another one');
      }
    }
    final nav = Navigator.of(context);
    final name = _name.text.trim();
    final err = await context.appRead.createAccount(email: email, password: _password.text, name: name.isEmpty ? null : name);
    if (!mounted) return;
    if (err != null) {
      setState(() => _busy = false);
      return fail('email', err);
    }
    context.appRead.account.set((a) => a.region = _region);
    if (online) {
      try {
        await context.appRead.chats.setUsername(username);
      } catch (e) {
        // taken a moment ago by someone else: Chats asks for one again
        debugPrint('Username: $e');
      }
      if (!mounted) return;
    }
    // Phone-only accounts get a recovery code for a forgotten password, shown once.
    // Online accounts reset it with a code sent by email instead.
    if (!context.appRead.online) {
      final code = await context.appRead.newRecoveryCode();
      if (!mounted) return;
      await showRecoveryCode(context, code);
    }
    // The gate now shows "add your pet".
    nav.popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final online = context.app.cloud != null;
    return CrewPage(
      compact: true, // the whole form fits without scrolling
      shy: _typingPassword && !_show, // the pets look away while the password is typed
      child: AutofillGroup(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Join the crew', textAlign: TextAlign.center, style: PPText.d2.copyWith(color: c.ink)),
          const SizedBox(height: 6),
          Text("Sign up, add your pet, and we'll draw them as a cartoon like these.", textAlign: TextAlign.center, style: PPText.sm.copyWith(color: c.ink2)),
          const SizedBox(height: 12),
          PPField(icon: PPIcons.user, controller: _name, hint: 'Your name', textInputAction: TextInputAction.next, autofillHints: const [AutofillHints.name]),
          if (online) ...[
            const SizedBox(height: 8),
            PPField(
              icon: PPIcons.users,
              controller: _username,
              hint: 'Username, e.g. sara.and.milo',
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.newUsername],
              onChanged: (v) {
                _userTyped = v.isNotEmpty;
                _checkUsername(v);
              },
              // a tick when it is free; words only for a problem
              trailing: _userFree && _errorField != 'username' ? Padding(padding: const EdgeInsets.only(right: 14), child: PPIcon(PPIcons.check, size: 20, color: c.moss)) : null,
              helper: _errorField == 'username' ? _error : (_userFree ? null : _userNote),
              error: _errorField == 'username' || (_userNote != null && !_userFree),
            ),
            UsernameSuggestions(
              label: false,
              name: _name.text,
              email: _email.text,
              chosen: _username.text,
              onPick: (u) {
                _userTyped = true;
                _pickUsername(u);
              },
              // until the person types their own, fill in the best free one
              onReady: (list) {
                if (list.isNotEmpty && !_userTyped) _pickUsername(list.first);
              },
            ),
          ],
          const SizedBox(height: 8),
          PPField(
            icon: PPIcons.mail,
            controller: _email,
            hint: 'you@example.com',
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.email],
            helper: _errorField == 'email' ? _error : null,
            error: _errorField == 'email',
          ),
          EmailTypoHint(_email, onFixed: () => setState(() => _error = null)),
          const SizedBox(height: 8),
          Focus(
            canRequestFocus: false, // only listens: the text field inside takes the focus
            skipTraversal: true,
            onFocusChange: (f) => setState(() => _typingPassword = f),
            child: PPField(
              icon: PPIcons.lock,
              controller: _password,
              hint: 'Password (8+ characters)',
              obscure: !_show,
              password: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _continue(),
              autofillHints: const [AutofillHints.newPassword],
              trailing: ShowPasswordButton(shown: _show, onTap: () => setState(() => _show = !_show)),
              helper: _errorField == 'password' ? _error : null,
              error: _errorField == 'password',
            ),
          ),
          StrengthBar(_password.text),
          const SizedBox(height: 8),
          _CountryField(code: _region, compact: true, onChanged: (v) => setState(() => _region = v)),
          const SizedBox(height: 14),
          PPGoButton(_busy ? 'One moment…' : 'Create account', onTap: _busy ? null : _continue),
          const SizedBox(height: 12),
          Text.rich(
            TextSpan(children: [
              const TextSpan(text: 'By signing up you agree to the '),
              TextSpan(text: 'Terms', style: UnderlineLink.style(context, 12), recognizer: _termsTap),
              const TextSpan(text: '.'),
            ]),
            textAlign: TextAlign.center,
            style: PPText.xs.copyWith(color: c.muted, height: 1.45),
          ),
        ]),
      ),
    );
  }
}

/// For an online account that has no @username yet (made before usernames existed): choose one
/// before using the app. People log in and find each other with it, and it can't be changed.
class ChooseUsernameScreen extends StatefulWidget {
  const ChooseUsernameScreen({super.key});
  @override
  State<ChooseUsernameScreen> createState() => _ChooseUsernameScreenState();
}

class _ChooseUsernameScreenState extends State<ChooseUsernameScreen> {
  final _username = TextEditingController();
  Timer? _wait;
  String? _note, _error;
  bool _free = false, _busy = false, _typed = false;

  @override
  void dispose() {
    _username.dispose();
    _wait?.cancel();
    super.dispose();
  }

  void _check(String v) {
    _wait?.cancel();
    final u = v.trim().toLowerCase();
    final bad = u.isEmpty ? null : ChatHub.usernameProblem(u);
    setState(() {
      _free = false;
      _note = bad;
      _error = null;
    });
    if (bad != null || u.isEmpty) return;
    _wait = Timer(const Duration(milliseconds: 400), () async {
      final db = context.appRead.cloud?.client;
      if (db == null) return;
      final free = await ChatHub.usernameFree(db, u);
      if (!mounted || _username.text.trim().toLowerCase() != u) return;
      setState(() {
        _free = free == true;
        _note = free == null ? null : (free ? '@$u is available' : '@$u is taken. Try another one');
      });
    });
  }

  void _pick(String u) {
    _username.text = u;
    _username.selection = TextSelection.collapsed(offset: u.length);
    _check(u);
  }

  Future<void> _save() async {
    final u = _username.text.trim().toLowerCase();
    final bad = ChatHub.usernameProblem(u);
    if (bad != null) return setState(() => _error = u.isEmpty ? 'Choose a username.' : bad);
    setState(() => _busy = true);
    try {
      await context.appRead.chats.setUsername(u); // the gate then opens the app
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e is ChatError ? e.message : 'Could not save it. Check your connection and try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.appRead;
    return PopScope(
      canPop: false,
      child: CrewPage(
        logo: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Pick your username', textAlign: TextAlign.center, style: PPText.d2.copyWith(color: c.ink)),
          const SizedBox(height: 6),
          Text('You can log in with it, and friends find you by it.', textAlign: TextAlign.center, style: PPText.p.copyWith(color: c.ink2)),
          const SizedBox(height: 16),
          PPField(
            icon: PPIcons.users,
            controller: _username,
            hint: 'Username, e.g. sara.and.milo',
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.newUsername],
            onChanged: (v) {
              _typed = v.isNotEmpty;
              _check(v);
            },
            onSubmitted: (_) => _save(),
            helper: _error ?? _note ?? "Unique to you, and it can't be changed later.",
            error: _error != null || (_note != null && !_free),
          ),
          UsernameSuggestions(
            name: app.account.name,
            email: app.account.email,
            pet: app.pets.active?.name ?? '',
            chosen: _username.text,
            onPick: (u) {
              _typed = true;
              _pick(u);
            },
            onReady: (list) {
              if (list.isNotEmpty && !_typed) _pick(list.first);
            },
          ),
          const SizedBox(height: 18),
          PPGoButton(_busy ? 'One moment…' : 'Save', onTap: _busy ? null : _save),
          const SizedBox(height: 4),
          Center(child: UnderlineLink('Log out', size: 13, padding: const EdgeInsets.symmetric(vertical: 10), onTap: _busy ? null : () => app.signOut())),
        ]),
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
  const _CountryField({required this.code, required this.onChanged, this.compact = false});
  final String code;
  final bool compact; // one line: no label above or note below
  final ValueChanged<String> onChanged;

  Future<void> _pick(BuildContext context) async {
    final v = await showPPSheet<String>(
      context,
      title: 'Your country',
      builder: (ctx) {
        final c = ctx.pp;
        final list = AppContent.instance.regions;
        return Column(
          children: [
            for (final (i, r) in list.indexed)
              PPListRow(
                divider: i > 0,
                title: r.name,
                subtitle: r.currency,
                trailing: r.code == code ? PPIcon(PPIcons.check, color: c.leaf) : null,
                onTap: () => Navigator.pop(ctx, r.code),
              ),
          ],
        );
      },
    );
    if (v != null) onChanged(v);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final r = AppContent.instance.region(code);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!compact)
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 0, 2, 8),
            child: Text('Country', style: PPText.label.copyWith(color: c.ink2)),
          ),
        PPTap(
          onTap: () => _pick(context),
          semanticLabel: 'Country: ${r.name}. Tap to change',
          child: Container(
            height: 54,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: c.line),
            ),
            child: Row(
              children: [
                PPBadge(r.code, background: c.btn, color: c.btnFg, height: 26),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '${r.name} · ${r.currency}',
                    style: PPText.text(15.5, color: c.ink),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (compact) Padding(padding: const EdgeInsets.only(right: 6), child: Text('Country', style: PPText.text(12.5, color: c.muted))),
                PPIcon(PPIcons.down, size: 18, color: c.ink),
              ],
            ),
          ),
        ),
        if (!compact) ...[
          const SizedBox(height: 8),
          Text('Sets your currency and the emergency helplines in SOS.', style: PPText.xs.copyWith(color: c.muted)),
        ],
      ],
    );
  }
}
