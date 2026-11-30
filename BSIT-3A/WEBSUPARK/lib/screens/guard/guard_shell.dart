import 'package:flutter/material.dart';
import 'package:websupark/routes/app_routes.dart';
import 'package:websupark/screens/guard/guard_routes.dart';
import 'package:websupark/screens/guard/utils/guard_sign_out.dart';
import 'package:websupark/screens/guard/widgets/guard_page.dart';
import 'package:websupark/services/app_services.dart';
import 'package:websupark/theme/app_colors.dart';
import 'package:websupark/widgets/websupark_logo.dart';

/// Width from which the bottom bar becomes a sidebar.
const double _sidebarBreakpoint = 720;

const Color _sidebarColor = Color(0xFF173F5B);
const Color _selectedSidebarColor = Color(0xFF285C7D);
const Color _pageColor = Color(0xFFF4F6FA);

/// One entry of the navigation (sidebar or bottom bar).
class _Dest {
  const _Dest(
    this.route,
    this.label,
    this.shortLabel,
    this.icon,
    this.selectedIcon,
  );

  final String route;
  final String label;
  final String shortLabel;
  final IconData icon;
  final IconData selectedIcon;
}

/// The three main pages of the guard interface.
final List<_Dest> _destinations = [
  _Dest(
    AppRoutes.guardConsole,
    'Patrol Console',
    'Patrol',
    Icons.shield_outlined,
    Icons.shield,
  ),
  _Dest(
    AppRoutes.guardScan,
    'Scan Vehicle Pass',
    'Scan',
    Icons.center_focus_strong_outlined,
    Icons.center_focus_strong,
  ),
  _Dest(
    guardRecentChecksRoute,
    'Recent Checks',
    'Checks',
    Icons.history,
    Icons.history,
  ),
];

/// Which navigation item is highlighted for a page. Vehicle Record, Verify
/// Parking, Report Violation and Report Submitted are steps of a scan, so
/// they keep "Scan" highlighted. Pages without a name (Check Details,
/// Incident Details) return null and keep the current highlight.
String? _highlightFor(String? name) {
  if (name == AppRoutes.guardConsole) return AppRoutes.guardConsole;
  if (name == guardRecentChecksRoute) return guardRecentChecksRoute;
  if (name == AppRoutes.guardScan ||
      name == AppRoutes.guardVehicleRecord ||
      name == AppRoutes.guardVerifyParking ||
      name == AppRoutes.guardReportViolation ||
      name == AppRoutes.guardReportSubmitted) {
    return AppRoutes.guardScan;
  }
  return null;
}

/// Main frame of the guard interface.
///
/// The navigation (sidebar on wide screens, bottom bar on narrow screens)
/// belongs to THIS widget, and every guard screen opens inside the Navigator
/// below it. That is why the navigation never moves or reloads when you go
/// from one screen to another: only the content area changes.
class GuardShell extends StatefulWidget {
  const GuardShell({super.key});

  @override
  State<GuardShell> createState() => _GuardShellState();
}

class _GuardShellState extends State<GuardShell> {
  final GlobalKey<NavigatorState> _navKey = GlobalKey<NavigatorState>();

  /// Route name of the highlighted navigation item.
  final ValueNotifier<String> _current = ValueNotifier<String>(
    AppRoutes.guardConsole,
  );

  /// Name of the page that is on top right now (null for pages that were
  /// pushed without a name, like Recent Checks).
  String? _topName = AppRoutes.guardConsole;

  late final _GuardNavObserver _observer = _GuardNavObserver(_onRoute);

  /// The Navigator is built once and kept, so resizing the window does not
  /// restart it.
  late final Widget _navigator = Navigator(
    key: _navKey,
    initialRoute: AppRoutes.guardConsole,
    // Only the Patrol page at the start. (Without this, Flutter would split a
    // route name like '/guard/console' and stack extra pages.)
    onGenerateInitialRoutes: (_, _) => [
      _generate(RouteSettings(name: AppRoutes.guardConsole)),
    ],
    onGenerateRoute: _generate,
    observers: [_observer],
  );

  @override
  void dispose() {
    _current.dispose();
    super.dispose();
  }

  Route<dynamic> _generate(RouteSettings settings) {
    final builder =
        guardPageRoutes[settings.name] ??
        guardPageRoutes[AppRoutes.guardConsole]!;
    final maxWidth = settings.name == AppRoutes.guardConsole ? 1000.0 : 720.0;
    return MaterialPageRoute<void>(
      settings: settings,
      builder: (context) =>
          GuardPage(maxWidth: maxWidth, child: builder(context)),
    );
  }

  /// Called by the observer whenever a page becomes the top page.
  void _onRoute(Route<dynamic>? route) {
    if (route == null) return;
    _topName = route.settings.name;

    final highlight = _highlightFor(_topName);
    if (highlight != null) {
      // After the frame, because this can run while Flutter is building.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _current.value = highlight;
      });
    }
  }

  /// A sidebar / bottom bar button was tapped.
  void _go(_Dest dest) {
    final nav = _navKey.currentState;
    if (nav == null) return;

    // Patrol is the first page of the stack: go back to it.
    if (dest.route == AppRoutes.guardConsole) {
      nav.popUntil((route) => route.isFirst);
      return;
    }

    // Already on that page.
    if (_topName == dest.route) return;

    nav.pushNamedAndRemoveUntil(dest.route, (route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= _sidebarBreakpoint;
        final extended = wide;

        if (wide) {
          return Scaffold(
            backgroundColor: _pageColor,
            body: SafeArea(
              child: Row(
                children: [
                  ValueListenableBuilder<String>(
                    valueListenable: _current,
                    builder: (context, selected, _) => _Sidebar(
                      extended: extended,
                      selected: selected,
                      onSelect: _go,
                      onSignOut: () => confirmGuardSignOut(context),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      children: [
                        _buildWideHeader(),
                        Expanded(
                          child: ColoredBox(
                            color: _pageColor,
                            child: _navigator,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        return Scaffold(
          backgroundColor: _pageColor,
          body: Column(
            children: [
              Expanded(
                child: MediaQuery.removePadding(
                  context: context,
                  removeBottom: true,
                  child: _navigator,
                ),
              ),
              ValueListenableBuilder<String>(
                valueListenable: _current,
                builder: (context, selected, _) =>
                    _BottomBar(selected: selected, onSelect: _go),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildWideHeader() {
    final fullName = AppServices.auth.currentUser?.fullName.trim();
    final name = fullName == null || fullName.isEmpty
        ? 'Security Guard'
        : fullName;

    return Container(
      height: 72,
      padding: const EdgeInsets.symmetric(horizontal: 32),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Color(0xFFE8ECF1))),
      ),
      child: Row(
        children: [
          const Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Security Guard Dashboard',
                  style: TextStyle(
                    color: _sidebarColor,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  'Welcome to your campus security portal.',
                  style: TextStyle(color: Color(0xFF89939E), fontSize: 11),
                ),
              ],
            ),
          ),
          const Icon(
            Icons.account_circle_outlined,
            color: Color(0xFF397D9B),
            size: 28,
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 180,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF263746),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Text(
                  'Security Guard Account',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Color(0xFF89939E), fontSize: 10),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Tells the shell which page is on top.
class _GuardNavObserver extends NavigatorObserver {
  _GuardNavObserver(this.onRoute);

  final void Function(Route<dynamic>? route) onRoute;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      onRoute(route);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      onRoute(previousRoute);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      onRoute(newRoute);
}

// ---------------------------------------------------------------------------
// Sidebar (tablet / laptop)
// ---------------------------------------------------------------------------

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.extended,
    required this.selected,
    required this.onSelect,
    required this.onSignOut,
  });

  final bool extended;
  final String selected;
  final ValueChanged<_Dest> onSelect;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 240,
      color: _sidebarColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 16, 28),
            child: _Brand(extended: extended),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              'MENU',
              style: TextStyle(
                color: Colors.white60,
                fontSize: 10,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.2,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              children: [
                for (final d in _destinations)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: _SideButton(
                      icon: d.route == selected ? d.selectedIcon : d.icon,
                      label: extended ? d.label : d.shortLabel,
                      tooltip: d.label,
                      extended: extended,
                      selected: d.route == selected,
                      onTap: () => onSelect(d),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 12, 10, 20),
            child: _SideButton(
              icon: Icons.logout_rounded,
              label: 'Log Out',
              tooltip: 'Log Out',
              extended: extended,
              onTap: onSignOut,
            ),
          ),
        ],
      ),
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand({required this.extended});

  final bool extended;

  @override
  Widget build(BuildContext context) {
    const logo = WebsuParkLogo(size: 44);

    if (!extended) return Center(child: logo);

    return Row(
      children: [
        logo,
        const SizedBox(width: 12),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'WebsuPark',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.3,
                ),
              ),
              Text(
                'Parking Management',
                style: TextStyle(color: Colors.white70, fontSize: 10),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SideButton extends StatelessWidget {
  const _SideButton({
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.extended,
    required this.onTap,
    this.selected = false,
  });

  final IconData icon;
  final String label;
  final String tooltip;
  final bool extended;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : Colors.white70;

    final text = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: extended ? TextAlign.start : TextAlign.center,
      style: TextStyle(
        fontSize: extended ? 14 : 10.5,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        color: fg,
      ),
    );

    return Tooltip(
      message: tooltip,
      child: Material(
        color: selected ? _selectedSidebarColor : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: extended ? 14 : 4,
              vertical: extended ? 13 : 10,
            ),
            child: extended
                ? Row(
                    children: [
                      Icon(icon, size: 22, color: fg),
                      const SizedBox(width: 12),
                      Expanded(child: text),
                    ],
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 22, color: fg),
                      const SizedBox(height: 4),
                      text,
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Bottom bar (phone)
// ---------------------------------------------------------------------------

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.selected, required this.onSelect});

  final String selected;
  final ValueChanged<_Dest> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
          child: Row(
            children: [
              for (final d in _destinations)
                Expanded(
                  child: _BarItem(
                    dest: d,
                    selected: d.route == selected,
                    onTap: () => onSelect(d),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BarItem extends StatelessWidget {
  const _BarItem({
    required this.dest,
    required this.selected,
    required this.onTap,
  });

  final _Dest dest;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.action : AppColors.textMuted;

    return Tooltip(
      message: dest.label,
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 44,
              height: 28,
              decoration: BoxDecoration(
                color: selected
                    ? AppColors.action.withValues(alpha: 0.12)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                selected ? dest.selectedIcon : dest.icon,
                size: 21,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  dest.shortLabel,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: color,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
