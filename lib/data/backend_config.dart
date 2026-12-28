/// Where the app's own server is (server/ in this repo: our Postgres + the Petlee API on the VPS).
///
/// Public by design: it is built into every copy of the app. What a person can read or change is
/// decided on the server (logins, and the database's Row Level Security rules in
/// supabase/migrations), never by this value. Never put a secret here.
class BackendConfig {
  /// Our server on the Linveo VPS, at an sslip.io address like the other project on that server
  /// (the name carries the server's IP; no domain or DNS needed). A test build can point elsewhere
  /// with --dart-define=API_URL=http://127.0.0.1:8787 (empty: the app runs on the phone only).
  static const apiUrl = String.fromEnvironment('API_URL', defaultValue: 'https://petlee.199-246-88-164.sslip.io');

  /// The start of a community invite link; the token follows. Opens Petlee on the community.
  /// With a website of your own (e.g. 'https://petlee.app/join/', set up for iOS universal links
  /// and Android app links), links shared in WhatsApp become tappable.
  static const inviteLinkBase = String.fromEnvironment('INVITE_LINK_BASE', defaultValue: 'petlee://join/');
}
