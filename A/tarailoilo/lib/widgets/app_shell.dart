import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../app/providers.dart' show PrefKeys;
import '../app/routes.dart';
import '../features/map/controllers/places_tracker.dart';
import '../features/profile/widgets/account_widgets.dart' show showNotificationAskDialog;
import 'components.dart' show BottomNav, FloatingTata;
import 'favorite_button.dart' show requireAccount;

/// The frame around the 6 tabs: the current page, the bottom navigation and
/// TATA, the floating chatbot, which appears on every page inside the tabs.
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.navigationShell, required this.location});
  final StatefulNavigationShell navigationShell;

  /// Current path, e.g. `/events/123`. Used to place TATA per page.
  final String location;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  static const _ids = ['home', 'dining', 'map', 'language', 'events', 'account'];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _askNotificationsOnce());
  }

  /// First time in the app (after login or guest): ask before turning
  /// notifications on. The answer is saved, so it is asked only once.
  Future<void> _askNotificationsOnce() async {
    final opening = ModalRoute.of(context)?.animation;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(PrefKeys.notificationsAsked) ?? false) return;
    // Saved first so a rebuilt shell can't open a second copy.
    await prefs.setBool(PrefKeys.notificationsAsked, true);
    // Wait for the tabs' page to finish opening: a dialog opened while the
    // login pages are still being swapped out breaks the router on close.
    while (mounted && opening != null && !opening.isCompleted) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    if (!mounted) return;
    final yes = await showNotificationAskDialog(context);
    final on = yes && await PlacesTracker.instance.requestNotificationPermission();
    await prefs.setBool(PrefKeys.notificationsOn, on);
  }

  void _onSelect(String id) {
    final i = _ids.indexOf(id);
    widget.navigationShell.goBranch(i, initialLocation: i == widget.navigationShell.currentIndex);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Column(
        children: [
          // Pages end where the nav starts, so the nav never covers content on
          // any phone. The phone's own bottom bar is handled by the nav, so it
          // is removed from the pages' padding.
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeBottom: true,
              child: Stack(
                children: [
                  Positioned.fill(child: widget.navigationShell),
                  // Home has its own TATA that appears when its Ask TATA button
                  // scrolls away, so the shell skips the Home page itself.
                  if (widget.location != AppRoutes.home)
                    FloatingTata(
                      key: ValueKey(widget.location), // slides in again on each page
                      enabled: true,
                      onTap: () => requireAccount(context, 'Ask TATA', () => context.push(AppRoutes.chat)),
                    ),
                ],
              ),
            ),
          ),
          Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: BottomNav(
                active: _ids[widget.navigationShell.currentIndex],
                onSelect: _onSelect,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
