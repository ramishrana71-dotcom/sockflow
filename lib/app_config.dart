/// Supabase connection. Paste your project values below (Supabase dashboard ->
/// Project Settings -> API). The anon key is meant to be public; NEVER put the
/// service_role key here.
///
/// You can also pass them at build time:
///   flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
///
/// While both are empty the app runs in LOCAL mode (data stays on the device).
class AppConfig {
  static const String supabaseUrl =
      String.fromEnvironment('SUPABASE_URL', defaultValue: 'https://vvqpvxeyaluilvqfolrl.supabase.co');
  static const String supabaseAnonKey =
      String.fromEnvironment('SUPABASE_ANON_KEY',
          defaultValue: 'sb_publishable_GEiSdH_GFD6g-gI1lsw1Bw_vHOJLiUr');

  static bool get hasSupabase => supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
}
