/// The online Supabase project the app connects to (accounts and synced data).
///
/// Both values are public by design: they are built into every copy of the app, so an APK shared
/// with anyone connects on its own. What a person can read or change is decided by the database's
/// Row Level Security rules (supabase/migrations), never by these values.
/// Never put a secret / service_role key here.
class BackendConfig {
  static const url = String.fromEnvironment('SUPABASE_URL', defaultValue: 'https://hnahwoojnxwwxhyarboi.supabase.co');
  static const publishableKey = String.fromEnvironment('SUPABASE_KEY', defaultValue: 'sb_publishable_y6KsQe2NBP_MkzS4_G8J9A_Ie7l9r4o');
}
