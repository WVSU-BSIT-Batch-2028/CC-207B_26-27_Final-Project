import 'package:flutter/material.dart';
import 'package:websupark/routes/app_routes.dart';
import 'package:websupark/screens/head_security/h1_central_overview_screen.dart';
import 'package:websupark/screens/head_security/h2_vehicle_database_screen.dart';
import 'package:websupark/screens/head_security/h3_parking_monitoring_screen.dart';
import 'package:websupark/screens/head_security/h4_violation_management_screen.dart';
import 'package:websupark/screens/head_security/h5_yellow_pass_screen.dart';
import 'package:websupark/screens/head_security/h6_outside_vehicles_screen.dart';
import 'package:websupark/screens/head_security/head_navigation.dart';
import 'package:websupark/screens/head_security/head_notifications.dart';
import 'package:websupark/services/app_services.dart';
import 'package:websupark/theme/app_colors.dart';

/// Path of the logo file (declared under `assets:` in pubspec.yaml).
const String kLogoAsset = 'assets/images/websupark_logo.png';

/// Frame of the head-security interface: a dark sidebar on the left
/// and the selected page on the right (desktop layout).
class HeadShell extends StatefulWidget {
  const HeadShell({super.key, this.initialIndex = 0});

  /// Which sidebar item opens first (0 = Central Overview ... 5 = Outside Vehicles).
  final int initialIndex;

  @override
  State<HeadShell> createState() => _HeadShellState();
}

class _HeadShellState extends State<HeadShell> {
  // The sidebar item currently selected.
  late int _index = widget.initialIndex;

  // One page per sidebar item, in the same order as the destinations below.
  final List<Widget> _pages = const [
    CentralOverviewScreen(),
    VehicleDatabaseScreen(),
    ParkingMonitoringScreen(),
    ViolationManagementScreen(),
    YellowPassScreen(),
    OutsideVehiclesScreen(),
  ];

  @override
  void initState() {
    super.initState();
    HeadNotifications.instance.start(); // live notifications for all pages
    HeadNavigator.requests.addListener(_onNavigationRequest);
  }

  @override
  void dispose() {
    HeadNavigator.requests.removeListener(_onNavigationRequest);
    super.dispose();
  }

  /// Any page (or notification) can ask the shell to switch pages.
  void _onNavigationRequest() {
    final request = HeadNavigator.requests.value;
    if (request == null || request.page == _index) return;
    setState(() => _index = request.page);
  }

  // Icon with an optional red badge (used for open violations).
  Widget _icon(IconData icon, {int badge = 0}) =>
      badge > 0 ? Badge(label: Text('$badge'), child: Icon(icon)) : Icon(icon);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 900;
          final shortScreen = constraints.maxHeight < 650;

          return ListenableBuilder(
            listenable: HeadNotifications.instance,
            builder: (context, _) {
              final openCount = HeadNotifications.instance.openViolationCount;

              return Row(
                children: [
                  NavigationRail(
                    extended: !compact,
                    minExtendedWidth: 260,
                    minWidth: compact ? 56 : 72,
                    backgroundColor: AppColors.sidebar,
                    indicatorColor: AppColors.action,
                    indicatorShape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    selectedIndex: _index,
                    onDestinationSelected: (i) => setState(() => _index = i),
                    selectedIconTheme: const IconThemeData(color: Colors.white),
                    unselectedIconTheme: const IconThemeData(
                      color: Colors.white70,
                    ),
                    selectedLabelTextStyle: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                    unselectedLabelTextStyle: const TextStyle(
                      color: Colors.white70,
                    ),
                    leading: compact
                        ? Padding(
                            padding: const EdgeInsets.fromLTRB(8, 24, 8, 16),
                            child: Image.asset(kLogoAsset, width: 40),
                          )
                        : shortScreen
                        ? null
                        : const _SidebarHeader(),
                    trailing: compact
                        ? const _LogoutIconButton()
                        : _SidebarUser(dense: shortScreen),
                    trailingAtBottom: true,
                    destinations: [
                      NavigationRailDestination(
                        icon: _icon(Icons.dashboard_outlined),
                        label: const Text('Central Overview'),
                      ),
                      NavigationRailDestination(
                        icon: _icon(Icons.directions_car_outlined),
                        label: const Text('Vehicle Lists'),
                      ),
                      NavigationRailDestination(
                        icon: _icon(Icons.map_outlined),
                        label: const Text('Parking Monitoring'),
                      ),
                      NavigationRailDestination(
                        icon: _icon(
                          Icons.warning_amber_outlined,
                          badge: openCount,
                        ),
                        label: const Text('Violation Management'),
                      ),
                      NavigationRailDestination(
                        icon: _icon(Icons.schedule),
                        label: const Text('Yellow Pass Monitoring'),
                      ),
                      NavigationRailDestination(
                        icon: _icon(Icons.local_shipping_outlined),
                        label: const Text('Outside Vehicles'),
                      ),
                    ],
                  ),
                  Expanded(
                    child: IndexedStack(index: _index, children: _pages),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

/// Shows the logout confirmation screen. Only if the officer confirms:
/// stop the live listeners, sign out, go to the login page and show a
/// short "signed out" message there.
Future<void> confirmAndLogout(BuildContext context) async {
  // Take these BEFORE the awaits, because this widget leaves the screen.
  final navigator = Navigator.of(context);
  final messenger = ScaffoldMessenger.of(context);

  final confirmed = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _LogoutConfirmDialog(),
  );
  if (confirmed != true) return;

  HeadNotifications.instance.stop();
  await AppServices.auth.signOut();
  navigator.pushNamedAndRemoveUntil(AppRoutes.login, (_) => false);
  messenger.showSnackBar(
    const SnackBar(content: Text('You have been signed out.')),
  );
}

class _LogoutConfirmDialog extends StatelessWidget {
  const _LogoutConfirmDialog();

  @override
  Widget build(BuildContext context) {
    final fullName = AppServices.auth.currentUser?.fullName;
    final name = (fullName == null || fullName.isEmpty) ? 'Alfaro' : fullName;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: AppColors.danger.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.logout,
                  size: 30,
                  color: AppColors.danger,
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Log out of WEBSUPARK?',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              Text(
                'You are signed in as $name. You will need to sign in again '
                'to open the Command Center.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13.5,
                  color: AppColors.textMuted,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Stay signed in'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.danger,
                      ),
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Log out'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SidebarHeader extends StatelessWidget {
  const _SidebarHeader();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 260,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Logo first, then the WEBSUPARK name.
            Row(
              children: [
                Image.asset(kLogoAsset, height: 38),
                const SizedBox(width: 10),
                const Text(
                  'WEBSUPARK',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            const Text(
              'OPERATIONS',
              style: TextStyle(
                color: Colors.white54,
                fontSize: 10.5,
                letterSpacing: 0.8,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SidebarUser extends StatelessWidget {
  const _SidebarUser({this.dense = false});

  final bool dense;

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return 'HS';
    final first = parts.first[0];
    final second = parts.length > 1 ? parts.last[0] : '';
    return (first + second).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final fullName = AppServices.auth.currentUser?.fullName;
    final name = (fullName == null || fullName.isEmpty) ? 'Alfaro' : fullName;

    return SizedBox(
      width: 260,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, dense ? 12 : 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: AppColors.action,
                  child: Text(
                    _initials(name),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const Text(
                        'Chief Security Officer',
                        style: TextStyle(color: Colors.white54, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Logout button below "Chief Security Officer".
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => confirmAndLogout(context),
                icon: const Icon(Icons.logout, size: 18),
                label: const Text('Log out'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white30),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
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

/// Icon-only logout for the narrow sidebar.
class _LogoutIconButton extends StatelessWidget {
  const _LogoutIconButton();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: IconButton(
        tooltip: 'Log out',
        color: Colors.white70,
        icon: const Icon(Icons.logout),
        onPressed: () => confirmAndLogout(context),
      ),
    );
  }
}
