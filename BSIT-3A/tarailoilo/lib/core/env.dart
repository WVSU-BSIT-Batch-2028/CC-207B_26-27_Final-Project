/// Build-time configuration supplied with `--dart-define-from-file`.
abstract final class Env {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const contentfulSpaceId = String.fromEnvironment(
    'CONTENTFUL_SPACE_ID',
  );
  static const contentfulDeliveryToken = String.fromEnvironment(
    'CONTENTFUL_DELIVERY_TOKEN',
  );
  static const contentfulEnvironment = String.fromEnvironment(
    'CONTENTFUL_ENVIRONMENT',
    defaultValue: 'master',
  );
  static const contentfulPhraseContentType = String.fromEnvironment(
    'CONTENTFUL_PHRASE_CONTENT_TYPE',
    defaultValue: 'phrase',
  );

  /// Google Cloud "Web application" OAuth client ID used for Google sign-in.
  /// It is public (not a secret), so the team default is built in; the
  /// matching client secret lives only in Supabase.
  static const googleWebClientId = String.fromEnvironment(
    'GOOGLE_WEB_CLIENT_ID',
    defaultValue: '428962672783-g4r37r0kmitcfr4d0levng20bd8qh2to.apps.googleusercontent.com',
  );

  /// `false` when Supabase URL and anon key were not supplied at build time.
  static bool get hasSupabase =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  static bool get hasContentful =>
      contentfulSpaceId.isNotEmpty && contentfulDeliveryToken.isNotEmpty;
}
