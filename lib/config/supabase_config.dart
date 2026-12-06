/// Public client configuration for TorneoForge Online Sync (Supabase).
///
/// Only the public Supabase URL and Publishable/Anon key belong in client code.
/// Never place a Supabase `service_role` or `sb_secret_` key here.
class SupabaseConfig {
  static const String projectUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://vxcgakzlpsukubrjkawa.supabase.co',
  );

  static const String publishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: 'sb_publishable_7xvjktkAbetGInPB8XDbHg_95Li7mmc',
  );

  static bool get isConfigured =>
      projectUrl.trim().isNotEmpty && publishableKey.trim().isNotEmpty;
}
