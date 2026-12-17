import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pawpilot/core/email_typos.dart';
import 'package:pawpilot/core/theme/colors.dart';
import 'package:pawpilot/core/theme/theme.dart';
import 'package:pawpilot/features/account/widgets/account_widgets.dart';

void main() {
  test('common email typos get a fix', () {
    expect(emailTypoFix('pet.owner@gmail.coom'), 'pet.owner@gmail.com');
    expect(emailTypoFix('a@gmial.com'), 'a@gmail.com');
    expect(emailTypoFix('a@gmai.com'), 'a@gmail.com');
    expect(emailTypoFix('a@gmail.con'), 'a@gmail.com');
    expect(emailTypoFix('a@yahooo.com'), 'a@yahoo.com');
    expect(emailTypoFix('a@hotmial.com'), 'a@hotmail.com');
    expect(emailTypoFix('a@outlok.com'), 'a@outlook.com');
    expect(emailTypoFix('a@iclod.com'), 'a@icloud.com');
    expect(emailTypoFix(' A.B@Gmail.Comm '), 'A.B@gmail.com');
    expect(emailTypoFix('me@cybergen.con'), 'me@cybergen.com', reason: 'a broken .com on any domain');
  });

  test('real addresses are left alone', () {
    for (final ok in ['a@gmail.com', 'a@mail.com', 'a@gmx.com', 'muhammad@cybergen.ai', 'a@company.co', 'a@uni.edu.pk', 'a@yahoo.co.uk', 'a@proton.me', 'a@me.com']) {
      expect(emailTypoFix(ok), isNull, reason: ok);
    }
    for (final notEmail in ['', '@bilal', 'bilal', 'a@', 'a@localhost']) {
      expect(emailTypoFix(notEmail), isNull, reason: notEmail);
    }
  });

  testWidgets('"Did you mean" shows under the box and fixes it', (t) async {
    final ctl = TextEditingController(text: 'pet.owner@gmail.coom');
    var fixed = false;
    await t.pumpWidget(MaterialApp(theme: buildTheme(PPColors.light), home: Scaffold(body: EmailTypoHint(ctl, onFixed: () => fixed = true))));
    expect(find.textContaining('pet.owner@gmail.com', findRichText: true), findsOneWidget);
    await t.tap(find.byType(EmailTypoHint));
    await t.pump();
    expect(ctl.text, 'pet.owner@gmail.com');
    expect(fixed, isTrue);
    expect(find.textContaining('Did you mean', findRichText: true), findsNothing, reason: 'gone once fixed');
  });
}
