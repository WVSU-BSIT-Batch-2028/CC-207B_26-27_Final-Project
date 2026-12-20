import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/remote/supabase_service.dart';
import '../features/auth/controllers/auth_service.dart' as auth;
import '../features/auth/screens/auth_screens.dart';
import '../features/auth/screens/terms_screen.dart';
import '../features/chatbot/screens/chatbot_screen.dart';
import '../features/dining/screens/dining_screen.dart';
import '../features/dining/screens/dish_detail_screen.dart';
import '../features/dining/screens/restaurant_detail_screen.dart';
import '../features/events/screens/event_detail_screen.dart';
import '../features/events/screens/events_calendar_screen.dart';
import '../features/home/screens/home_screen.dart';
import '../features/language/screens/phrase_show_mode_screen.dart';
import '../features/language/screens/phrase_detail_screen.dart';
import '../features/language/screens/phrasebook_screen.dart';
import '../features/map/screens/explore_map_screen.dart';
import '../features/map/screens/landmark_detail_screen.dart';
import '../features/map/screens/places_passed_screen.dart';
import '../features/map/screens/route_detail_screen.dart';
import '../features/profile/screens/profile_screen.dart';
import '../features/scan/screens/scan_camera_screen.dart';
import '../features/scan/screens/scan_result_screen.dart';
import '../features/scan/data/scan_models.dart';
import '../widgets/app_shell.dart';
import 'providers.dart';
import 'routes.dart';

/// Navigator that sits above the bottom navigation. Routes that use it
/// (chat, scan, show mode) cover the whole screen and hide the tabs.
final _rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

/// Builds the app's [GoRouter].
///
/// * The 6 tabs use a [StatefulShellRoute], so each tab keeps its own back
///   stack and scroll position when you switch tabs.
/// * [_redirect] is the single place that decides splash → login → tabs.
///   Admin tools are not in this app; they live in the separate admin website.
/// * The router re-checks the redirect whenever [sessionProvider] changes.
final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref.listen(sessionProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: AppRoutes.splash,
    refreshListenable: refresh,
    redirect: (context, state) => _redirect(ref.read(sessionProvider), state),
    routes: [
      // ---------------- Entry flow ----------------
      GoRoute(
        path: AppRoutes.splash,
        builder: (context, state) => LoadingScreen(
          onDone: () => ref.read(sessionProvider.notifier).finishSplash(),
        ),
      ),
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => WelcomeScreen(
          onLogin: () => context.push(AppRoutes.loginEmail),
          onGuest: () => context.push(AppRoutes.guest),
          onSignIn: () => context.push(AppRoutes.register),
        ),
        routes: [
          GoRoute(
            path: 'email',
            builder: (context, state) => LoginScreen(
              onBack: () => context.pop(),
              onOpenTerms: () => context.push(AppRoutes.terms),
              // Password accepted; next comes the Google Authenticator code.
              onDone: () => context.push(AppRoutes.loginCode),
            ),
          ),
          GoRoute(
            path: 'code',
            builder: (context, state) => OtpScreen(
              email: SupabaseService.currentUser?.email ?? '',
              onVerified: () async {
                // A first-time Google user has no profile yet: fill it in first.
                final profile = await auth.loadProfile().catchError((_) => null);
                if (!context.mounted) return;
                if (profile?['first_name'] == null) {
                  context.push(AppRoutes.info);
                } else {
                  ref.read(sessionProvider.notifier).signedIn();
                }
              },
            ),
          ),
          GoRoute(
            path: 'register',
            builder: (context, state) => SignInScreen(
              onBack: () => context.pop(),
              onOpenTerms: () => context.push(AppRoutes.terms),
              onNext: (email) => context.push(AppRoutes.otp, extra: email),
            ),
          ),
          GoRoute(
            path: 'otp',
            builder: (context, state) => OtpScreen(
              email: state.extra as String,
              onVerified: () => context.push(AppRoutes.info),
            ),
          ),
          GoRoute(
            path: 'info',
            builder: (context, state) => InfoScreen(
              onBack: () => context.go(AppRoutes.register),
              onOpenTerms: () => context.push(AppRoutes.terms),
              onComplete: () => ref.read(sessionProvider.notifier).signedIn(),
            ),
          ),
          GoRoute(
            path: 'guest',
            builder: (context, state) => GuestAvatarScreen(
              onBack: () => context.pop(),
              onOpenTerms: () => context.push(AppRoutes.terms),
              onComplete: () =>
                  ref.read(sessionProvider.notifier).continueAsGuest(),
            ),
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.terms,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => TermsScreen(onClose: () => context.pop()),
      ),

      // ---------------- Bottom navigation (6 tabs) ----------------
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            AppShell(navigationShell: navigationShell, location: state.uri.path),
        branches: [
          // Tab 1: Home
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.home,
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          // Tab 2: Dining
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.dining,
                builder: (context, state) => const DiningScreen(),
                routes: [
                  GoRoute(
                    path: 'dish/:id',
                    builder: (context, state) =>
                        DishDetailScreen(dishId: state.pathParameters['id']!),
                  ),
                  GoRoute(
                    path: 'restaurant/:id',
                    builder: (context, state) => RestaurantDetailScreen(
                      restaurantId: state.pathParameters['id']!,
                    ),
                  ),
                ],
              ),
            ],
          ),
          // Tab 3: Map
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.map,
                builder: (context, state) {
                  final q = state.uri.queryParameters;
                  return ExploreMapScreen(
                    focusSlug: q['focus'],
                    startRoute: q['route'] == '1',
                    toLat: double.tryParse(q['lat'] ?? ''),
                    toLng: double.tryParse(q['lng'] ?? ''),
                    toName: q['name'],
                  );
                },
                routes: [
                  GoRoute(
                    path: 'landmark/:id',
                    builder: (context, state) => LandmarkDetailScreen(
                      landmarkId: state.pathParameters['id']!,
                    ),
                  ),
                ],
              ),
            ],
          ),
          // Tab 4: Language
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.language,
                builder: (context, state) => const PhrasebookScreen(),
                routes: [
                  GoRoute(
                    path: 'phrase/:id',
                    builder: (context, state) => PhraseDetailScreen(
                      phraseId: state.pathParameters['id']!,
                    ),
                    routes: [
                      // Full screen, no bottom bar: uses the root navigator.
                      GoRoute(
                        path: 'show',
                        parentNavigatorKey: _rootNavigatorKey,
                        builder: (context, state) => PhraseShowModeScreen(
                          phraseId: state.pathParameters['id']!,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          // Tab 5: Events
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.events,
                builder: (context, state) => const EventsCalendarScreen(),
                routes: [
                  GoRoute(
                    path: ':id',
                    builder: (context, state) =>
                        EventDetailScreen(eventId: state.pathParameters['id']!),
                  ),
                ],
              ),
            ],
          ),
          // Tab 6: Account
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.profile,
                builder: (context, state) => const ProfileScreen(),
                routes: [
                  // My Journey is opened from the Account page.
                  GoRoute(
                    path: 'journey',
                    builder: (context, state) => const PlacesPassedScreen(),
                    routes: [
                      GoRoute(
                        path: 'route/:id',
                        builder: (context, state) => RouteDetailScreen(
                          routeId: state.pathParameters['id']!,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ],
      ),

      // ---------------- Full-screen pages (any tab) ----------------
      GoRoute(
        path: AppRoutes.chat,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const ChatbotScreen(),
      ),
      GoRoute(
        path: '/scan',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => ScanCameraScreen(
          initialMode: ScanMode.fromName(state.uri.queryParameters['mode']),
        ),
        routes: [
          GoRoute(
            path: 'result',
            parentNavigatorKey: _rootNavigatorKey,
            builder: (context, state) =>
                ScanResultScreen(outcome: state.extra as ScanOutcome?),
          ),
        ],
      ),
    ],
  );
});

/// Decides where the user is allowed to go. Returns `null` to stay put, or a
/// path to send the user somewhere else.
///
/// Order of checks: splash → login/guest → tabs.
String? _redirect(AppSession session, GoRouterState state) {
  final path = state.matchedLocation;
  final atSplash = path == AppRoutes.splash;
  final atLogin = path.startsWith(AppRoutes.login);
  final atTerms = path == AppRoutes.terms;

  // 1. Always start with your logo screen.
  if (!session.splashDone) return atSplash ? null : AppRoutes.splash;

  // 2. Then Log in / Guest / Sign in until the user gets in.
  if (!session.canEnterApp)
    return (atLogin || atTerms) ? null : AppRoutes.login;

  // 3. Once inside, never show splash or login again.
  if (atSplash || atLogin) return AppRoutes.home;

  // 4. Safety net: guests can only view. The buttons already show a
  //    "Log in to unlock" prompt; this catches any other way in.
  if (session.isGuest && _guestBlocked.any(path.startsWith)) return AppRoutes.home;
  return null;
}

/// Pages that create or change data (or use AI quota), so guests can't open them.
/// (My Journey's route pages live under [AppRoutes.placesPassed] too.)
const _guestBlocked = ['/scan', AppRoutes.chat, AppRoutes.placesPassed];
