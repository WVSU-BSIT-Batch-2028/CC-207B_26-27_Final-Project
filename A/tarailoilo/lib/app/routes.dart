import '../data/content.dart';

/// Every route path in the app, in one place.
///
/// Always navigate with these constants/helpers (for example
/// `context.push(AppRoutes.dish(id))`) instead of typing raw strings, so a
/// path can be renamed safely. Screen codes (S1..S21, A1..A5) match
/// PROJECT_PROMPT.md section 5.
abstract final class AppRoutes {
  // ---- Entry flow (outside the bottom navigation) ----
  static const splash = '/splash'; // S1
  static const onboarding = '/onboarding'; // S2
  static const login = '/login'; // S3
  static const forgotPassword = '/login/forgot-password'; // S3 (sub-flow)

  // ---- Tab 1: Home ----
  static const home = '/home'; // S4
  // ---- Tab 6: Account (last item of the bottom navigation) ----
  static const profile = '/account'; // S8 Account
  // My Journey lives under Account, so Back returns to the Account page.
  static const placesPassed = '/account/journey'; // S16 My Journey
  static String route(String id) => '/account/journey/route/$id'; // S17 Your Route

  // ---- Tab 2: Dining ----
  static const dining = '/dining'; // S9
  static String dish(String id) => '/dining/dish/$id'; // S10
  static String restaurant(String id) => '/dining/restaurant/$id'; // S11

  // ---- Tab 3: Map ----
  static const map = '/map'; // S14
  static String landmark(String id) => '/map/landmark/$id'; // S15

  // ---- Tab 4: Language ----
  static const language = '/language'; // S18
  static String phrase(String id) => '/language/phrase/$id'; // S19
  static String phraseShow(String id) => '/language/phrase/$id/show'; // S19

  // ---- Tab 5: Events ----
  static const events = '/events'; // S20
  static String event(String id) => '/events/$id'; // S21

  // ---- Full-screen pages opened from any tab ----
  static const chat = '/chat'; // S6 (floating "Ask Guide" button)
  static String scan({String mode = 'dish'}) => '/scan?mode=$mode'; // S12
  static const scanResult = '/scan/result'; // S13

  static const loginEmail = '/login/email';
  static const loginCode = '/login/code'; // Authenticator code after password
  static const register = '/login/register';
  static const otp = '/login/otp'; // Authenticator setup during sign-up
  static const info = '/login/info';
  static const guest = '/login/guest';
  static const terms = '/terms';

  static String mapFocus(String slug, {bool route = false}) =>
      '$map?focus=${Uri.encodeComponent(slug)}${route ? '&route=1' : ''}';

  static String mapTo({
    required double lat,
    required double lng,
    String? name,
    bool showOnly = false,
  }) =>
      '$map?lat=$lat&lng=$lng&name=${Uri.encodeComponent(name ?? '')}'
      '${showOnly ? '&show=1' : ''}';

  static String forItem(ContentItem it) => switch (it.type) {
    ContentType.landmark => landmark(it.slug ?? it.id),
    ContentType.food => dish(it.id),
    ContentType.event => event(it.id),
  };
}
