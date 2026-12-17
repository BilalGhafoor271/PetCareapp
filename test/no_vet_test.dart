import 'package:flutter_test/flutter_test.dart';
import 'package:pawpilot/data/content.dart';
import 'package:pawpilot/engine/no_vet.dart';

/// The bundled first-aid text shows first aid and home care only: no vet referrals.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await AppContent.load();
  });

  test('cleanLine keeps the advice, drops pure referrals', () {
    expect(cleanLine('Get to a vet straight away'), isNull);
    expect(cleanLine('Dog or cat flea products unless your vet says so'), 'Dog or cat flea products');
    expect(cleanLine('Use tick prevention advised by your vet'), 'Use tick prevention');
    expect(cleanLine('Give small sips of water'), 'Give small sips of water');
  });

  test('guides, never-give and urgency text have no vet wording', () {
    for (final g in AppContent.instance.guides) {
      for (final s in [...(g['steps'] as List), ...((g['dont'] as List?) ?? const [])]) {
        expect(mentionsVet('$s'), isFalse, reason: '${g['id']}: $s');
      }
      expect((g['steps'] as List).isNotEmpty, isTrue, reason: '${g['id']} has no steps left');
    }
    for (final sp in ['dog', 'cat', 'rabbit', 'guinea', 'hamster', 'ferret', 'bird']) {
      expect(AppContent.instance.neverGive(sp), isNotEmpty);
      for (final s in AppContent.instance.neverGive(sp)) {
        expect(mentionsVet(s), isFalse, reason: s);
      }
    }
    for (final u in (AppContent.instance.raw['URGENCY'] as Map).values) {
      expect(mentionsVet('${u['label']} ${u['action']}'), isFalse);
    }
  });
}
