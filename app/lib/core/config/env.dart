/// Build-time configuration, supplied with
/// `--dart-define-from-file=env/<environment>.json`.
///
/// Only public values belong here (the Supabase URL and the publishable
/// key, which are safe to ship because Row Level Security protects the data).
/// Never put a service-role key or any other secret in these files.
class AppEnv {
  const AppEnv({
    required this.environment,
    required this.supabaseUrl,
    required this.supabasePublishableKey,
  });

  factory AppEnv.fromDefines() => const AppEnv(
    environment: String.fromEnvironment('APP_ENV', defaultValue: 'dev'),
    supabaseUrl: String.fromEnvironment('SUPABASE_URL'),
    supabasePublishableKey: String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY'),
  );

  final String environment;
  final String supabaseUrl;
  final String supabasePublishableKey;

  bool get isConfigured =>
      (supabaseUrl.startsWith('https://') ||
          supabaseUrl.startsWith('http://')) &&
      supabasePublishableKey.isNotEmpty;

  bool get isProduction => environment == 'prod';
}
