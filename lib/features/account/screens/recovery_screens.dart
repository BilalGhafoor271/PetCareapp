import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../widgets/account_widgets.dart';

/// Shows a recovery code once, with Copy and Save buttons. The owner needs it if they forget the password.
Future<void> showRecoveryCode(BuildContext context, String code) => showPPSheet<void>(
  context,
  title: 'Your recovery code',
  builder: (ctx) {
    final c = ctx.pp;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('If you ever forget your password, this code lets you set a new one. Write it down or save it somewhere safe.', style: PPText.body.copyWith(color: c.ink2)),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 18),
          decoration: BoxDecoration(color: c.soft, borderRadius: BorderRadius.circular(18)),
          alignment: Alignment.center,
          child: SelectableText(code, style: PPText.number(28, color: c.ink).copyWith(letterSpacing: 2)),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: PPButton(
                'Copy',
                kind: PPButtonKind.outline,
                height: 48,
                onTap: () async {
                  await Clipboard.setData(ClipboardData(text: code));
                  if (ctx.mounted) toastPP(ctx, 'Copied');
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: PPButton(
                'Save',
                kind: PPButtonKind.outline,
                icon: PPIcons.share,
                height: 48,
                onTap: () => SharePlus.instance.share(ShareParams(text: 'Petlee recovery code: $code')),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        PPButton("I've saved it", onTap: () => Navigator.pop(ctx)),
        const SizedBox(height: 8),
        Text(
          'Nobody else can see this code. Petlee cannot show it again, but you can make a new one in Settings.',
          textAlign: TextAlign.center,
          style: PPText.caption.copyWith(color: c.muted),
        ),
      ],
    );
  },
);

/// Forgot password: email + recovery code + new password. Args: String? email.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});
  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _email = TextEditingController(), _code = TextEditingController(), _pass = TextEditingController();
  bool _show = false, _busy = false, _init = false, _noCode = false, _sent = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    final a = ModalRoute.of(context)?.settings.arguments;
    if (a is String) _email.text = a;
  }

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _reset() async {
    final app = context.appRead;
    final email = _email.text.trim();
    if (!kEmailRe.hasMatch(email)) return setState(() => _error = 'Please check your email address.');
    if (app.online) return _resetOnline(email);
    if (app.accountExists(email) && !app.hasRecoveryCode(email)) return setState(() => _noCode = true);
    setState(() {
      _busy = true;
      _error = null;
    });
    final nav = Navigator.of(context);
    final err = await app.resetPassword(email: email, code: _code.text, newPassword: _pass.text);
    if (!mounted) return;
    if (err != null) {
      return setState(() {
        _busy = false;
        _error = err;
      });
    }
    toastPP(context, 'Password changed. Welcome back!');
    nav.popUntil((r) => r.isFirst);
  }

  /// Online accounts: email a code, then set the new password with it.
  Future<void> _resetOnline(String email) async {
    final app = context.appRead;
    final nav = Navigator.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = _sent ? await app.resetWithCode(email: email, code: _code.text, newPassword: _pass.text) : await app.sendResetCode(email);
    if (!mounted) return;
    if (err != null) {
      return setState(() {
        _busy = false;
        _error = err;
      });
    }
    if (!_sent) {
      setState(() {
        _busy = false;
        _sent = true;
      });
      return toastPP(context, 'We emailed you a code. Check your inbox (and spam).');
    }
    toastPP(context, 'Password changed. Welcome back!');
    nav.popUntil((r) => r.isFirst);
  }

  Future<void> _startOver() async {
    final email = _email.text.trim();
    final ok = await confirmPP(
      context,
      title: 'Remove this account?',
      message: 'This deletes the pets and records saved for $email on this phone, so you can create the account again. It cannot be undone.',
      confirm: 'Remove and start over',
      danger: true,
    );
    if (!ok || !mounted) return;
    await context.appRead.removeLockedAccount(email);
    if (!mounted) return;
    toastPP(context, 'Removed. You can create the account again.');
    Navigator.of(context).pushReplacementNamed(Routes.signUp);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    if (context.app.online) return _onlineBody(c);
    return PPSubPage(
      title: 'Forgot password',
      gap: 0,
      bottom: _noCode ? null : PPButton(_busy ? 'One moment…' : 'Set new password', onTap: _busy ? null : _reset),
      children: [
        PPCard(
          color: c.skyT,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PPIcon(PPIcons.info, size: 20, color: c.ink),
              const SizedBox(width: 12),
              Expanded(
                child: Text("Use the recovery code you saved when you made your account. It's 12 letters and numbers.", style: PPText.sm.copyWith(color: c.ink)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        PPField(label: 'Email', controller: _email, keyboardType: TextInputType.emailAddress, hint: 'you@example.com', onChanged: (_) => setState(() => _noCode = false)),
        EmailTypoHint(_email, onFixed: () => setState(() => _noCode = false)),
        const SizedBox(height: 18),
        if (_noCode) ...[
          PPCard(
            color: c.amberT,
            child: Text(
              'This account was made before recovery codes, so its password can\'t be reset. If you can\'t remember it, you can remove the account from this phone and start again.',
              style: PPText.sm.copyWith(color: c.ink),
            ),
          ),
          const SizedBox(height: 12),
          PPButton('Remove and start over', kind: PPButtonKind.danger, onTap: _startOver),
        ] else ...[
          _CodeField(controller: _code),
          const SizedBox(height: 18),
          PPField(
            label: 'New password',
            controller: _pass,
            obscure: !_show,
            password: true,
            hint: 'At least 8 characters',
            trailing: ShowPasswordButton(shown: _show, onTap: () => setState(() => _show = !_show)),
            helper: _error,
            error: _error != null,
          ),
          const SizedBox(height: 12),
          Text("Lost the code too? Your data can't be recovered without it — that's the trade-off for keeping it all on your phone.", style: PPText.xs.copyWith(color: c.muted)),
        ],
      ],
    );
  }

  Widget _onlineBody(PPColors c) => PPSubPage(
    title: 'Forgot password',
    gap: 0,
    bottom: PPButton(_busy ? 'One moment…' : (_sent ? 'Set new password' : 'Email me a code'), onTap: _busy ? null : _reset),
    children: [
      PPCard(
        color: c.skyT,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PPIcon(PPIcons.info, size: 20, color: c.ink),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                _sent ? 'Enter the 6-digit code we emailed you, and choose a new password.' : "We'll email you a 6-digit code to set a new password.",
                style: PPText.sm.copyWith(color: c.ink),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 18),
      PPField(
        label: 'Email',
        controller: _email,
        keyboardType: TextInputType.emailAddress,
        hint: 'you@example.com',
        helper: _sent ? null : _error,
        error: !_sent && _error != null,
        onChanged: (_) {
          if (_sent) setState(() => _sent = false); // a different email needs a new code
        },
      ),
      EmailTypoHint(_email, onFixed: () => setState(() => _sent = false)),
      if (_sent) ...[
        const SizedBox(height: 18),
        _CodeField(controller: _code, label: 'Code from the email', hint: '123456'),
        const SizedBox(height: 18),
        PPField(
          label: 'New password',
          controller: _pass,
          obscure: !_show,
          password: true,
          hint: 'At least 8 characters',
          trailing: ShowPasswordButton(shown: _show, onTap: () => setState(() => _show = !_show)),
          helper: _error,
          error: _error != null,
        ),
        const SizedBox(height: 12),
        PPTap(
          onTap: _busy ? null : () => setState(() => _sent = false),
          child: Text(
            'No email? Send a new code',
            style: PPText.sm.copyWith(color: c.ink2, decoration: TextDecoration.underline),
          ),
        ),
      ],
    ],
  );
}

/// "Recovery code" field: like [PPField] but with tabular figures and wide letter spacing (design 03).
class _CodeField extends StatefulWidget {
  const _CodeField({required this.controller, this.label = 'Recovery code', this.hint = 'K7QD-M2PX-9HTA'});
  final TextEditingController controller;
  final String label, hint;
  @override
  State<_CodeField> createState() => _CodeFieldState();
}

class _CodeFieldState extends State<_CodeField> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final on = _focus.hasFocus;
    final none = OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none);
    // design: ui-monospace with .08em tracking; the bundled Figtree with tabular figures keeps it readable everywhere
    TextStyle mono(Color color) => PPText.text(15.5, color: color).copyWith(letterSpacing: 15.5 * .08, fontFeatures: const [FontFeature.tabularFigures()]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 0, 2, 8),
          child: Text(widget.label, style: PPText.label.copyWith(color: c.ink2)),
        ),
        AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          height: 54,
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: on ? c.ink : c.line),
            boxShadow: on ? [BoxShadow(color: PPColors.yolk.withValues(alpha: .35), spreadRadius: 4)] : null,
          ),
          child: TextField(
            focusNode: _focus,
            controller: widget.controller,
            textCapitalization: TextCapitalization.characters,
            autocorrect: false,
            enableSuggestions: false,
            cursorColor: c.ink,
            style: mono(c.ink),
            decoration: InputDecoration(
              hintText: widget.hint,
              hintStyle: mono(c.muted),
              filled: false,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
              border: none,
              enabledBorder: none,
              focusedBorder: none,
            ),
          ),
        ),
      ],
    );
  }
}

/// Settings sheet: change password, or make a new recovery code.
Future<void> showPasswordSheet(BuildContext context) async {
  final app = context.appRead;
  // online accounts just change it here (a forgotten one is reset with a code sent by email)
  final choice = app.online && !app.isDemo
      ? 'change'
      : await showPPSheet<String>(
          context,
          title: 'Password and recovery',
          builder: (ctx) {
            final c = ctx.pp;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PPButton('Change password', kind: PPButtonKind.outline, icon: PPIcons.lock, onTap: () => Navigator.pop(ctx, 'change')),
                const SizedBox(height: 10),
                PPButton(app.hasRecoveryCode() ? 'Make a new recovery code' : 'Get a recovery code', kind: PPButtonKind.outline, icon: PPIcons.shield, onTap: () => Navigator.pop(ctx, 'code')),
                const SizedBox(height: 8),
                Text(
                  app.hasRecoveryCode() ? 'A new code replaces your old one.' : 'You don\'t have a recovery code yet. Get one so you can reset a forgotten password.',
                  textAlign: TextAlign.center,
                  style: PPText.caption.copyWith(color: c.muted),
                ),
              ],
            );
          },
        );
  if (choice == null || !context.mounted) return;
  if (choice == 'code') {
    final code = await app.newRecoveryCode();
    if (context.mounted) await showRecoveryCode(context, code);
    return;
  }
  final cur = TextEditingController(), next = TextEditingController();
  final ok = await showPPSheet<bool>(
    context,
    title: 'Change password',
    builder: (ctx) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PPField(label: 'Current password', controller: cur, obscure: true),
        const SizedBox(height: 12),
        PPField(label: 'New password', controller: next, obscure: true, hint: 'At least 8 characters'),
        const SizedBox(height: 16),
        PPButton('Save', onTap: () => Navigator.pop(ctx, true)),
      ],
    ),
  );
  final (a, b) = (cur.text, next.text);
  disposeAfterSheet([cur, next]);
  if (ok != true || !context.mounted) return;
  final err = await app.changePassword(current: a, newPassword: b);
  if (context.mounted) toastPP(context, err ?? 'Password changed');
}
