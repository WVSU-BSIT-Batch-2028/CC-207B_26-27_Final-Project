// Routes owned by the my_bookings feature (My Bookings tab, customer shell).
// Guests on /my-bookings see a sign-in prompt inside the tab (bottom bar
// kept, like Profile); booking details need sign-in (auth_guard.dart).
//
// /my-bookings?tab=to-pay opens a given order tab (customer redesign);
// keys: to-pay, to-pick-up, rented, completed, cancelled.
//
// OWNER: Member 2.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:orange150_rental/core/router/route_names.dart';
import 'package:orange150_rental/core/services/session_controller.dart';
import 'package:orange150_rental/core/theme/customer_colors.dart';
import 'package:orange150_rental/core/widgets/brand_app_bar.dart';
import 'package:orange150_rental/core/widgets/sign_in_prompt.dart';
import 'package:orange150_rental/features/my_bookings/screens/customer_booking_details_screen.dart';
import 'package:orange150_rental/features/my_bookings/screens/my_bookings_screen.dart';
import 'package:orange150_rental/shared/models/customer_booking_tab.dart';

/// /my-bookings and /my-bookings/:bookingId
final List<RouteBase> myBookingsRoutes = [
  GoRoute(
    path: RoutePaths.myBookings,
    name: RouteNames.myBookings,
    builder: (context, state) => ListenableBuilder(
      listenable: SessionController.instance,
      builder: (context, _) {
        final user = SessionController.instance.user;
        if (!SessionController.instance.isSignedIn || user == null) {
          return const _GuestBookings();
        }
        // Keyed by user so signing in (or switching accounts) loads afresh.
        return MyBookingsScreen(
          key: ValueKey(user.id),
          initialTab: CustomerBookingTab.fromKey(
            state.uri.queryParameters['tab'],
          ),
        );
      },
    ),
    routes: [
      GoRoute(
        path: RoutePaths.customerBookingDetails,
        name: RouteNames.customerBookingDetails,
        builder: (context, state) => CustomerBookingDetailsScreen(
          bookingId: state.pathParameters['bookingId']!,
        ),
      ),
    ],
  ),
];

/// My Bookings for guests: the red header and a sign-in prompt.
class _GuestBookings extends StatelessWidget {
  const _GuestBookings();

  @override
  Widget build(BuildContext context) => const Scaffold(
    appBar: BrandAppBar(
      backgroundColor: CustomerColors.header,
      showLogo: false,
      titleTextStyle: CustomerColors.headerTitle,
      title: 'My Bookings',
    ),
    body: SignInPrompt(
      message: 'Sign in to see your bookings and payments.',
      from: RoutePaths.myBookings,
    ),
  );
}
