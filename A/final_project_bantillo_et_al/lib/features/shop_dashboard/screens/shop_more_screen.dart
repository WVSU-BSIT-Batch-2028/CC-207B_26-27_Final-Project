// "More" tab of the staff shell:
//   * who is signed in (name, email, role)
//   * Reports
//   * Shop settings (owner edits, staff view)
//   * Staff accounts (owner only; staff see a message there)
//   * Sign out, through the existing SessionController (not modified)
//
// Figma "More": white page; an account card (initials, name, email,
// "Staff account" pill), a "Manage your studio" card of list tiles (pink
// icon squares, subtitle, chevron) and a pink "Sign out of workspace"
// button that still asks first (H3, H5). Navigation is unchanged.
//
// OWNER: Member 3.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:orange150_rental/core/widgets/confirm_dialog.dart';
import 'package:orange150_rental/core/router/route_names.dart';
import 'package:orange150_rental/core/services/session_controller.dart';
import 'package:orange150_rental/core/theme/app_colors.dart';
import 'package:orange150_rental/core/widgets/brand_app_bar.dart';
import 'package:orange150_rental/features/routes/shop_dashboard_routes.dart';
import 'package:orange150_rental/shared/models/app_user.dart';

/// The staff "More" screen.
class ShopMoreScreen extends StatelessWidget {
  /// Creates the More screen.
  const ShopMoreScreen({super.key});

  /// Asks for confirmation, signs out, then shows Browse. Sign out FIRST:
  /// while still signed in as staff, the auth guard sends any customer page
  /// back to the Dashboard.
  Future<void> _signOut(BuildContext context) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Sign out?',
      message: 'You will need to sign in again to use the staff screens.',
      cancelLabel: 'Stay signed in',
      confirmLabel: 'Sign out',
    );
    if (confirmed != true || !context.mounted) return;

    // Grab the router now; this screen is gone after signing out.
    final router = GoRouter.of(context);
    await SessionController.instance.signOut();
    router.go(RoutePaths.browse);
  }

  @override
  Widget build(BuildContext context) {
    final user = SessionController.instance.user;
    final name = (user?.fullName ?? '').trim();
    final role = user?.role == UserRole.owner ? 'Owner' : 'Staff';
    final initials = name.isEmpty
        ? '?'
        : name
              .split(RegExp(r'\s+'))
              .take(2)
              .map((w) => w[0].toUpperCase())
              .join();

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: const BrandAppBar(
        title: 'More',
        backgroundColor: AppColors.maroonDeep, // as on the Dashboard
        showLogo: false, // no hanger mark on staff headers
        titleSpacing: 40, // same title position as the Dashboard
      ),
      // Figma "More": account card, "Manage your studio" list, then a
      // pink "Sign out of workspace" button on the right.
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 32, 24, 32),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Who is signed in.
                  _card(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 26,
                          backgroundColor: AppColors.tintPink,
                          foregroundColor: AppColors.maroon,
                          child: Text(
                            initials,
                            style: const TextStyle(fontSize: 16),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name.isEmpty ? 'Signed in' : name,
                                style: const TextStyle(
                                  color: AppColors.inkDark,
                                  fontSize: 15,
                                ),
                              ),
                              if (user?.email != null)
                                Text(
                                  user!.email!,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 12,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.chipBlush,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '$role account',
                            style: const TextStyle(
                              color: AppColors.maroon,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Padding(
                    padding: EdgeInsets.only(left: 2, bottom: 10),
                    child: Text(
                      'MANAGE YOUR STUDIO',
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                  // Shop tools, as list tiles.
                  _card(
                    child: Column(
                      children: [
                        _tile(
                          Icons.bar_chart,
                          'Reports',
                          'Rentals, top items and revenue',
                          () => context.goNamed(RouteNames.reports),
                        ),
                        const Divider(height: 1, color: AppColors.rowDivider),
                        _tile(
                          Icons.settings_outlined,
                          'Shop settings',
                          'Contact numbers, hours, payment window, late fee',
                          () => context.goNamed(ShopMoreRoutes.settingsName),
                        ),
                        const Divider(height: 1, color: AppColors.rowDivider),
                        _tile(
                          Icons.badge_outlined,
                          'Staff accounts',
                          'Add or remove staff (owner only)',
                          () => context.goNamed(ShopMoreRoutes.staffName),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  // Sign out: asks first (H5).
                  Align(
                    alignment: Alignment.centerRight,
                    child: SizedBox(
                      width: 230,
                      child: OutlinedButton.icon(
                        onPressed: () => _signOut(context),
                        icon: const Icon(Icons.logout, size: 18),
                        label: const Text('Sign out of workspace'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.maroon,
                          backgroundColor: const Color(0xFFFCE8E8),
                          side: const BorderSide(color: AppColors.maroon),
                          minimumSize: const Size.fromHeight(48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// White card with the soft border used across the staff design.
  Widget _card({required Widget child, EdgeInsets? padding}) => Container(
    padding: padding,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: AppColors.cardBorder),
    ),
    child: child,
  );

  /// A list tile with a pink icon square, subtitle and chevron.
  Widget _tile(
    IconData icon,
    String title,
    String subtitle,
    VoidCallback onTap,
  ) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
    leading: Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: AppColors.tintPink,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(icon, color: AppColors.maroon, size: 20),
    ),
    title: Text(
      title,
      style: const TextStyle(color: AppColors.inkDark, fontSize: 14),
    ),
    subtitle: Text(
      subtitle,
      style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
    ),
    trailing: const Icon(Icons.chevron_right, color: AppColors.textMuted),
    onTap: onTap,
  );
}
