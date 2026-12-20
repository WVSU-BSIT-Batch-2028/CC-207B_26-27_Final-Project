import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/providers.dart';
import '../../../app/routes.dart';
import '../../../widgets/components.dart' show FloatingTata;
import '../../../widgets/pages.dart' show Home;
import '../../auth/controllers/terms_acceptance.dart';
import '../../profile/widgets/account_widgets.dart'
    show showLoginRequiredDialog;
import '../../../widgets/favorite_button.dart' show requireAccount;
import '../../../models/app_event.dart';
import '../../events/controllers/events_controller.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});
  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _scroll = ScrollController();
  final _askKey = GlobalKey();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// A guest tapped TARA Lens: offer to log in (goes back to the Welcome screen).
  Future<void> _askLogin(String feature) async {
    final login = await showLoginRequiredDialog(context, feature: feature);
    if (login && mounted) {
      termsAcceptance.setAccepted(false);
      ref.read(sessionProvider.notifier).signOut();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isGuest = ref.watch(sessionProvider.select((s) => s.isGuest));
    void openChat() => requireAccount(context, 'Ask TATA', () => context.push(AppRoutes.chat));

    // Home previews 2 ongoing, 2 upcoming and 2 past events from the Events feed.
    final events = ref.watch(eventsFeedProvider).value?.events ?? const <AppEvent>[];
    final sections = splitEvents(events, DateTime.now());
    final eventGroups = {
      'Ongoing Events': sections.ongoing.take(2).map(eventToItem).toList(),
      'Upcoming Events': sections.upcoming.take(2).map(eventToItem).toList(),
      'Past Events': sections.past.take(2).map(eventToItem).toList(),
    };
    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          Positioned.fill(
            child: Home(
              scroll: _scroll,
              askKey: _askKey,
              onOpen: (it) => context.push(AppRoutes.forItem(it)),
              onSeeAll: () => context.go(AppRoutes.events),
              onAsk: openChat,
              onLens: () => context.push(AppRoutes.scan(mode: 'landmark')),
              lensLocked: isGuest,
              onLensLocked: () => _askLogin('TARA Lens'),
              onPhrasebook: () => context.go(AppRoutes.language),
              eventGroups: eventGroups,
            ),
          ),
          FloatingTata(
            targetKey: _askKey,
            scroll: _scroll,
            enabled: true,
            onTap: openChat,
          ),
        ],
      ),
    );
  }
}