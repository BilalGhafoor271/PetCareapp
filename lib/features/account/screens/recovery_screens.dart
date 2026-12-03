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
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('If you ever forget your password, this code lets you set a new one. Write it down or save it somewhere safe.', style: PPText.body.copyWith(color: c.ink2)),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 18),
            decoration: BoxDecoration(color: c.soft, borderRadius: BorderRadius.circular(18)),
            alignment: Alignment.center,
            child: SelectableText(code, style: PPText.number(28, color: c.ink).copyWith(letterSpacing: 2)),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: PPButton('Copy', kind: PPButtonKind.outline, height: 48, onTap: () async {
                await Clipboard.setData(ClipboardData(text: code));
                if (ctx.mounted) toastPP(ctx, 'Copied');
              }),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: PPButton('Save', kind: PPButtonKind.outline, icon: PPIcons.share, height: 48,
                  onTap: () => SharePlus.instance.share(ShareParams(text: 'PawPilot recovery code: $code'))),
            ),
          ]),
          const SizedBox(height: 12),
          PPButton("I've saved it", onTap: () => Navigator.pop(ctx)),
          const SizedBox(height: 8),
          Text('Nobody else can see this code. PawPilot cannot show it again, but you can make a new one in Settings.', textAlign: TextAlign.center, style: PPText.caption.copyWith(color: c.muted)),
        ]);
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
  bool _show = false, _busy = false, _init = false, _noCode = false;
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

  Future<void> _startOver() async {
    final email = _email.text.trim();
    final ok = await confirmPP(context,
        title: 'Remove this account?',
        message: 'This deletes the pets and records saved for $email on this phone, so you can create the account again. It cannot be undone.',
        confirm: 'Remove and start over',
        danger: true);
    if (!ok || !mounted) return;
    await context.appRead.removeLockedAccount(email);
    if (!mounted) return;
    toastPP(context, 'Removed. You can create the account again.');
    Navigator.of(context).pushReplacementNamed(Routes.signUp);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return PPSubPage(
      title: 'Forgot password',
      bottom: _noCode ? null : PPButton(_busy ? 'One moment…' : 'Set new password', onTap: _busy ? null : _reset),
      children: [
        Text('Use the recovery code you saved when you made your account.', style: PPText.body.copyWith(color: c.ink2)),
        PPField(label: 'Email', controller: _email, keyboardType: TextInputType.emailAddress, hint: 'you@example.com', onChanged: (_) => setState(() => _noCode = false)),
        if (_noCode) ...[
          PPCard(
            color: c.amberSoft,
            child: Text('This account was made before recovery codes, so its password can\'t be reset. If you can\'t remember it, you can remove the account from this phone and start again.', style: PPText.text(15, color: c.amberText)),
          ),
          PPButton('Remove and start over', kind: PPButtonKind.danger, onTap: _startOver),
        ] else ...[
          PPField(label: 'Recovery code', controller: _code, hint: 'e.g. K7QD-M2PX-9HTA'),
          PPField(
            label: 'New password',
            controller: _pass,
            obscure: !_show,
            hint: 'At least 8 characters',
            trailing: ShowPasswordButton(shown: _show, onTap: () => setState(() => _show = !_show)),
            helper: _error,
            error: _error != null,
          ),
        ],
      ],
    );
  }
}

/// Settings sheet: change password, or make a new recovery code.
Future<void> showPasswordSheet(BuildContext context) async {
  final app = context.appRead;
  final choice = await showPPSheet<String>(context, title: 'Password and recovery', builder: (ctx) {
    final c = ctx.pp;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PPButton('Change password', kind: PPButtonKind.outline, icon: PPIcons.lock, onTap: () => Navigator.pop(ctx, 'change')),
      const SizedBox(height: 10),
      PPButton(app.hasRecoveryCode() ? 'Make a new recovery code' : 'Get a recovery code', kind: PPButtonKind.outline, icon: PPIcons.shield, onTap: () => Navigator.pop(ctx, 'code')),
      const SizedBox(height: 8),
      Text(app.hasRecoveryCode() ? 'A new code replaces your old one.' : 'You don\'t have a recovery code yet. Get one so you can reset a forgotten password.',
          textAlign: TextAlign.center, style: PPText.caption.copyWith(color: c.muted)),
    ]);
  });
  if (choice == null || !context.mounted) return;
  if (choice == 'code') {
    final code = await app.newRecoveryCode();
    if (context.mounted) await showRecoveryCode(context, code);
    return;
  }
  final cur = TextEditingController(), next = TextEditingController();
  final ok = await showPPSheet<bool>(context, title: 'Change password', builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PPField(label: 'Current password', controller: cur, obscure: true),
        const SizedBox(height: 12),
        PPField(label: 'New password', controller: next, obscure: true, hint: 'At least 8 characters'),
        const SizedBox(height: 16),
        PPButton('Save', onTap: () => Navigator.pop(ctx, true)),
      ]));
  final (a, b) = (cur.text, next.text);
  disposeAfterSheet([cur, next]);
  if (ok != true || !context.mounted) return;
  final err = await app.changePassword(current: a, newPassword: b);
  if (context.mounted) toastPP(context, err ?? 'Password changed');
}
