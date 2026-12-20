// Global go_router redirect: decides who may open which route.
//
// Rules:
// 1. Until the saved session is loaded, everything waits on Splash.
// 2. Splash -> `from` (if any, and only if it suits the role, see
//    destinationFor) or the role's home:
//      guest / customer -> Browse, staff / owner -> Dashboard.
// 3. Guests opening a sign-in route (reserve, my bookings, confirmation,
//    any /shop route) go to Login?from=<where they were going>, and are
//    returned there after signing in.
// 4. Customers cannot open /shop routes; they are sent to Browse.
// 5. Signed-in users who open Login/Register are sent on (afterSignIn):
//    staff / owner -> Dashboard (`from` ignored, single login),
//    customer -> `from` (same role check as rule 2) or Browse.
// 6. Staff and owners stay on the staff screens (/shop: Dashboard,
//    Calendar, Bookings, Inventory, More, Reports, checklists). Opening
//    any customer page (Browse, Assistant, Profile, My Bookings, Reserve)
//    sends them to the Dashboard.
// Browse, item details, Assistant and the Profile tab stay open to guests
// and customers (the Profile tab shows a sign-in prompt for guests).
//
// OWNER: team lead. Change only via a reviewed PR.

import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import 'package:orange150_rental/core/router/route_names.dart';
import 'package:orange150_rental/core/services/session_controller.dart';
import 'package:orange150_rental/shared/models/app_user.dart';

/// Redirect logic plugged into GoRouter.redirect.
abstract final class AuthGuard {
  /// Landing route for a user (or guest when [user] is null).
  static String homeFor(AppUser? user) => (user?.role.isStaff ?? false)
      ? RoutePaths.staffHome
      : RoutePaths.customerHome;

  /// Where to send [user] after sign-in or start-up. [from] is used only
  /// when it suits the role: staff/owners return only to /shop pages
  /// (otherwise their Dashboard), customers never to /shop pages.
  static String destinationFor(AppUser? user, String? from) {
    final safe = safeFrom(from);
    if (safe == null) return homeFor(user);
    final isStaffPath = _isUnder(Uri.parse(safe).path, RoutePaths.shopPrefix);
    final isStaff = user?.role.isStaff ?? false;
    return isStaff == isStaffPath ? safe : homeFor(user);
  }

  /// Where to send [user] right after signing in on the single Login
  /// screen. Staff and owners always land on the Dashboard: `from` links
  /// and pending favorite saves (`?fav=`) are customer actions, so they
  /// are ignored. Customers return to `from` (which carries any pending
  /// favorite) or go to Browse, as before.
  static String afterSignIn(AppUser? user, String? from) =>
      (user?.role.isStaff ?? false)
      ? RoutePaths.staffHome
      : destinationFor(user, from);

  /// Returns [from] only if it is an in-app path (prevents open redirects).
  static String? safeFrom(String? from) {
    if (from == null || from.isEmpty) return null;
    if (!from.startsWith('/') || from.startsWith('//')) return null;
    if (from.startsWith(RoutePaths.login) ||
        from.startsWith(RoutePaths.register) ||
        from.startsWith(RoutePaths.splash)) {
      return null;
    }
    return from;
  }

  /// The GoRouter redirect callback. Returns null to allow navigation.
  static String? redirect(BuildContext context, GoRouterState state) {
    final session = SessionController.instance;
    final path = state.matchedLocation;
    final here = state.uri.toString();
    final from = safeFrom(state.uri.queryParameters['from']);

    // 1. Wait for the saved session before deciding anything.
    if (!session.isReady) {
      if (path == RoutePaths.splash) return null;
      return _withFrom(RoutePaths.splash, here);
    }

    // 2. Splash forwards to the right place once ready.
    if (path == RoutePaths.splash) {
      return destinationFor(session.user, from);
    }

    // 5. Already signed in: skip Login/Register. Single login: this is
    //    also what moves a user on right after signing in, so it uses
    //    afterSignIn (staff -> Dashboard, ignoring `from`). If the role
    //    could not be loaded, user is null and they stay on Login.
    final isAuthPage = path == RoutePaths.login || path == RoutePaths.register;
    if (isAuthPage) {
      return session.isSignedIn ? afterSignIn(session.user, from) : null;
    }

    final needsStaff = _isUnder(path, RoutePaths.shopPrefix);
    // The My Bookings tab itself shows guests a sign-in prompt inside the
    // shell (bottom bar kept), like Profile; its booking pages still
    // need sign-in.
    final needsSignIn =
        needsStaff ||
        (path != RoutePaths.myBookings &&
            RoutePaths.signInRequiredPrefixes.any((p) => _isUnder(path, p)));

    // 3. Guests must sign in first.
    if (needsSignIn && !session.isSignedIn) {
      return _withFrom(RoutePaths.login, here);
    }

    // 4. Customers cannot open staff routes.
    if (needsStaff && !session.isStaff) return RoutePaths.customerHome;

    // 6. Staff and owners only use the staff screens.
    if (session.isStaff && !needsStaff) return RoutePaths.staffHome;

    return null;
  }

  /// True if [path] equals [prefix] or is nested under it.
  static bool _isUnder(String path, String prefix) =>
      path == prefix || path.startsWith('$prefix/');

  /// Builds e.g. /login?from=%2Fmy-bookings
  static String _withFrom(String target, String from) =>
      Uri(path: target, queryParameters: {'from': from}).toString();
}
