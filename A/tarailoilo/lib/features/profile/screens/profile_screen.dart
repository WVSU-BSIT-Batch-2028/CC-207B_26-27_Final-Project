import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/providers.dart';
import '../../../app/routes.dart';
import '../../../data/account_content.dart';
import '../../auth/controllers/auth_service.dart' as auth;
import '../../auth/controllers/terms_acceptance.dart';
import 'account_flow.dart';

/// S8 Account (route `/account`, the last tab of the bottom navigation).
///
/// Hosts the whole Account section ([AccountFlow]): profile card, Favorites,
/// **My Journey**, Events/Foods collections, settings, help and Log Out.
/// Account sub-pages (Edit Profile, Feedback, FAQ, ...) keep their own small
/// back stack inside [AccountFlow]; My Journey is a normal router page
/// (`/account/journey`) so its Back button returns here.
///
/// The profile is loaded from Supabase `profiles` inside [AccountFlow].
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  /// FAQ navigation cards. Guests are blocked from restricted destinations.
  void _go(BuildContext context, AccountType type, AppDestination d) {
    if (!canOpenDestination(type, d)) return;
    switch (d) {
      case AppDestination.chat:
        context.push(AppRoutes.chat);
      case AppDestination.events:
        context.go(AppRoutes.events);
      case AppDestination.home:
        context.go(AppRoutes.home);
      case AppDestination.lens:
        context.push(AppRoutes.scan(mode: 'landmark'));
      case AppDestination.journey:
        context.push(AppRoutes.placesPassed);
      case AppDestination.phrasebook:
        context.go(AppRoutes.language);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final controller = ref.read(sessionProvider.notifier);
    final type = session.isGuest ? AccountType.guest : AccountType.registered;

    // Log Out, Delete Account and "Log in" (from a locked feature) all end the
    // session; the router then sends the user back to the Welcome screen.
    void leave() {
      termsAcceptance.setAccepted(false);
      controller.signOut();
    }

    return AccountFlow(
      accountType: type,
      onExit: () =>
          context.canPop() ? context.pop() : context.go(AppRoutes.home),
      onOpenItem: (it) => context.push(AppRoutes.forItem(it)),
      onNavigate: (d) => _go(context, type, d),
      onLogOut: leave,
      onDeleteAccount: () async {
        try {
          await auth.deleteAccount(); // server deletes the user and their data
          leave();
        } catch (err) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$err')));
          }
        }
      },
      onLoginRequired: leave,
      onOpenJourney: () => context.push(AppRoutes.placesPassed),
    );
  }
}
