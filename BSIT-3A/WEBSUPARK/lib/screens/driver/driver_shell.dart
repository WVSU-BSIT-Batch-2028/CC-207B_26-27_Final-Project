
import 'package:flutter/material.dart';
import 'package:websupark/repositories/auth_repository.dart';
import 'package:websupark/routes/app_routes.dart';
import 'package:websupark/screens/driver/driver_alerts_screen.dart';
import 'package:websupark/screens/driver/driver_assignment_screen.dart';
import 'package:websupark/screens/driver/driver_common.dart';
import 'package:websupark/screens/driver/driver_home_screen.dart';
import 'package:websupark/screens/driver/driver_vehicle_screen.dart';
import 'package:websupark/screens/driver/driver_violations_screen.dart';
import 'package:websupark/services/app_services.dart';
import 'package:websupark/theme/app_colors.dart';
import 'package:websupark/widgets/websupark_logo.dart';

/// Frame of the driver interface: five pages with navigation.
/// Phone: bottom navigation bar. Tablet or desktop: side navigation menu.
class DriverShell extends StatefulWidget {
  const DriverShell({super.key, this.initialIndex = 0});

  final int initialIndex;

  @override
  State<DriverShell> createState() => _DriverShellState();
}

class _Tab {
  const _Tab(this.icon, this.label);

  final IconData icon;
  final String label;
}

const List<_Tab> _tabs = [
  _Tab(Icons.home_outlined, 'Home'),
  _Tab(Icons.local_parking, 'Assignment'),
  _Tab(Icons.notifications_none, 'Alerts'),
  _Tab(Icons.warning_amber_outlined, 'Violations'),
  _Tab(Icons.directions_car_outlined, 'Vehicle'),
];

class _DriverShellState extends State<DriverShell> {
  late int _index = widget.initialIndex;
  final GlobalKey _pagesKey = GlobalKey();

  bool _loggingOut = false;

  final List<Widget> _pages = const [
    DriverHomeScreen(),
    DriverAssignmentScreen(),
    DriverAlertsScreen(),
    DriverViolationsScreen(),
    DriverVehicleScreen(),
  ];

  Widget _buildPages() {
    return DriverTextScale(
      key: _pagesKey,
      child: IndexedStack(index: _index, children: _pages),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= driverWideBreakpoint) {
          return _buildWide(constraints);
        }
        return _buildPhone();
      },
    );
  }

  Future<void> _logout() async {
    if (_loggingOut) return;

    final shouldLogout = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _DriverLogoutConfirmDialog(),
    );

    if (shouldLogout != true || !mounted) return;

    setState(() => _loggingOut = true);

    try {
      await AppServices.auth.signOut();

      if (!mounted) return;

      Navigator.pushNamedAndRemoveUntil(
        context,
        AppRoutes.login,
        (_) => false,
      );
    } on AuthException catch (e) {
      if (!mounted) return;

      setState(() => _loggingOut = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } catch (_) {
      if (!mounted) return;

      setState(() => _loggingOut = false);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to log out. Please try again.'),
        ),
      );
    }
  }

  Widget _buildPhone() {
    return ColoredBox(
      color: AppColors.border,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Scaffold(
            body: SafeArea(child: _buildPages()),
            bottomNavigationBar: NavigationBar(
              selectedIndex: _index,
              onDestinationSelected: (i) => setState(() => _index = i),
              destinations: [
                for (final tab in _tabs)
                  NavigationDestination(
                    icon: Icon(tab.icon),
                    label: tab.label,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Wide layout: branded sidebar, top header, and main content.
  Widget _buildWide(BoxConstraints constraints) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      body: SafeArea(
        child: Row(
          children: [
            // LEFT SIDEBAR
            Container(
              width: 240,
              color: const Color(0xFF173F5B),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Brand
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 16, 28),
                    child: Row(
                      children: [
                        const WebsuParkLogo(size: 44),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'WebsuPark',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 0.3,
                                ),
                              ),
                              SizedBox(height: 3),
                              Text(
                                'Parking Management',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 10,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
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

                  // Navigation
                  for (int i = 0; i < _tabs.length; i++)
                    _buildDesktopNavItem(i),

                  const Spacer(),

                  // Logout at the bottom of the sidebar.
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 12, 10, 20),
                    child: Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(9),
                      child: InkWell(
                        onTap: _loggingOut ? null : _logout,
                        borderRadius: BorderRadius.circular(9),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              if (_loggingOut)
                                const SizedBox(
                                  width: 21,
                                  height: 21,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white70,
                                  ),
                                )
                              else
                                const Icon(
                                  Icons.logout_rounded,
                                  color: Colors.white70,
                                  size: 21,
                                ),
                              const SizedBox(width: 13),
                              Text(
                                _loggingOut ? 'Logging out...' : 'Log Out',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // RIGHT CONTENT
            Expanded(
              child: Column(
                children: [
                  // TOP HEADER
                  Container(
                    height: 72,
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      border: Border(
                        bottom: BorderSide(color: Color(0xFFE8ECF1)),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Driver Dashboard',
                                style: TextStyle(
                                  color: Color(0xFF173F5B),
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              SizedBox(height: 3),
                              Text(
                                'Welcome to your parking management portal.',
                                style: TextStyle(
                                  color: Color(0xFF89939E),
                                  fontSize: 11,
                                ),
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
                        const Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Driver',
                              style: TextStyle(
                                color: Color(0xFF263746),
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              'Driver Account',
                              style: TextStyle(
                                color: Color(0xFF89939E),
                                fontSize: 10,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // ACTIVE PAGE
                  Expanded(
                    child: ColoredBox(
                      color: const Color(0xFFF4F6FA),
                      child: _buildPages(),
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

  // Sidebar navigation item.
  Widget _buildDesktopNavItem(int index) {
    final tab = _tabs[index];
    final selected = _index == index;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      child: Material(
        color: selected
            ? const Color(0xFF285C7D)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          borderRadius: BorderRadius.circular(9),
          onTap: () => setState(() => _index = index),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            child: Row(
              children: [
                Icon(
                  tab.icon,
                  color: selected ? Colors.white : Colors.white70,
                  size: 21,
                ),
                const SizedBox(width: 13),
                Text(
                  tab.label,
                  style: TextStyle(
                    color: selected ? Colors.white : Colors.white70,
                    fontSize: 13,
                    fontWeight:
                        selected ? FontWeight.w600 : FontWeight.normal,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DriverLogoutConfirmDialog extends StatelessWidget {
  const _DriverLogoutConfirmDialog();

  @override
  Widget build(BuildContext context) {
    final fullName = AppServices.auth.currentUser?.fullName;
    final name = (fullName == null || fullName.isEmpty) ? 'Driver' : fullName;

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
                'to open the Driver Portal.',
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
