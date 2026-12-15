import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:pawpilot/data/app_services.dart';
import 'package:pawpilot/data/cloud.dart';
import 'package:pawpilot/data/content.dart';

/// Runs the real app code against the online Supabase project (needs internet):
/// create an account, change data, "new phone" (local data wiped), log in, data is back, delete.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('accounts and data sync through Supabase', (t) async {
    await AppContent.load();
    final cloud = await Cloud.start();
    expect(cloud, isNotNull, reason: 'could not connect to Supabase');
    final app = AppServices(cloud: cloud);
    await app.init();

    final email = 'pawpilot.app.${DateTime.now().millisecondsSinceEpoch}@gmail.com';
    expect(await app.createAccount(email: email, password: 'TestPass-123!', name: 'Sync Test'), isNull);
    app.account.set((a) => a.phone = '0300-1234567');
    await cloud!.flush();

    // new phone: sign out and remove everything this account saved locally
    await app.signOut();
    for (final k in app.prefs.getKeys().where((k) => k.startsWith('pp:$email:')).toList()) {
      await app.prefs.remove(k);
    }
    expect(await app.logIn(email, 'wrong-password'), Cloud.wrongPassword);
    expect(await app.logIn(email, 'TestPass-123!'), isNull);
    expect(app.account.name, 'Sync Test');
    expect(app.account.phone, '0300-1234567');

    expect(await app.deleteAccount(), isNull);
    expect(await app.logIn(email, 'TestPass-123!'), Cloud.noAccount);
  });
}
