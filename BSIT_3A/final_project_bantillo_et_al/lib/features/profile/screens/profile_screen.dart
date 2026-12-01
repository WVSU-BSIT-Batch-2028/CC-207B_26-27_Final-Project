// Profile tab as a "Me" page (customer redesign, Phase 1):
//   * a maroon header with the customer's name and mobile
//   * "My bookings" shortcut icons for the 5 order tabs, with counts;
//     each opens /my-bookings?tab=...
//   * list tiles: Favorites (customer redesign 2), Measurements, Contact
//     details, Rental terms, Privacy and data (its own page), and Sign out
//     (asks first, shown in red)
// Guests see the sign-in prompt (single login: no separate "Staff sign
// in" link; staff and customers use the same Sign in).
//
// UI audit changes kept: friendly errors (#12), sign-out confirmation
// (#17), shared Formatters (#23).
//
// OWNER: Member 2.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:orange150_rental/core/widgets/confirm_dialog.dart';
import 'package:orange150_rental/core/config/rental_terms.dart';
import 'package:orange150_rental/core/router/route_names.dart';
import 'package:orange150_rental/core/services/session_controller.dart';
import 'package:orange150_rental/core/theme/app_colors.dart';
import 'package:orange150_rental/core/utils/error_messages.dart';
import 'package:orange150_rental/core/widgets/brand_app_bar.dart';
import 'package:orange150_rental/core/widgets/error_view.dart';
import 'package:orange150_rental/core/widgets/loading_view.dart';
import 'package:orange150_rental/core/widgets/sign_in_prompt.dart';
import 'package:orange150_rental/features/profile/models/profile_data.dart';
import 'package:orange150_rental/features/routes/profile_routes.dart';
import 'package:orange150_rental/features/profile/services/profile_service.dart';
import 'package:orange150_rental/features/profile/widgets/profile_contact_editor.dart';
import 'package:orange150_rental/features/profile/widgets/profile_measurements_editor.dart';
import 'package:orange150_rental/shared/models/customer_booking_tab.dart';
import 'package:orange150_rental/core/theme/customer_colors.dart';

/// The Me page.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

/// State for [ProfileScreen]: loads the profile and booking counts per user.
class _ProfileScreenState extends State<ProfileScreen> {
  final ProfileService _service = ProfileService();
  Future<ProfileData>? _profileFuture;
  Future<Map<CustomerBookingTab, int>>? _countsFuture;
  String? _loadedForUserId;
  bool _busy = false;

  /// Starts loading [userId]'s profile and booking counts.
  void _loadForUser(String userId) {
    _loadedForUserId = userId;
    _profileFuture = _service.getProfileData();
    _countsFuture = _service.bookingCounts();
  }

  /// Reloads for the signed-in user (pull to refresh).
  void _refresh() {
    final userId = SessionController.instance.user?.id;
    if (userId == null) return;
    setState(() => _loadForUser(userId));
  }

  /// Shows [message] in a snack bar if still on screen.
  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// Opens the contact editor and saves the changes.
  Future<void> _editContact(ProfileData profile) async {
    final update = await showProfileContactEditor(
      context,
      fullName: profile.fullName,
      phone: profile.phone,
      address: profile.address,
    );
    if (update == null || !mounted) return;

    setState(() => _busy = true);
    try {
      await _service.updateContact(
        fullName: update.fullName,
        phone: update.phone,
        address: update.address,
      );
      await SessionController.instance.reload();
      if (!mounted) return;
      _refresh();
      _showMessage('Contact details updated.');
    } catch (error) {
      _showMessage(
        friendlyErrorMessage(
          error,
          fallback: 'Could not update contact details. Please try again.',
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Opens the measurements editor and saves the changes.
  Future<void> _editMeasurements(ProfileData profile) async {
    final updated = await showProfileMeasurementsEditor(
      context,
      initial: profile.measurements,
    );
    if (updated == null || !mounted) return;

    setState(() => _busy = true);
    try {
      await _service.saveMeasurements(updated);
      if (!mounted) return;
      _refresh();
      _showMessage('Measurements saved.');
    } catch (error) {
      _showMessage(
        friendlyErrorMessage(
          error,
          fallback: 'Could not save measurements. Please try again.',
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Shows the rental terms in a dialog.
  void _showTerms() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rental terms'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < RentalTerms.items.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text('${i + 1}. ${RentalTerms.items[i]}'),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  /// UI audit #17: asks before signing out (a destructive action).
  Future<void> _signOut() async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Sign out?',
      message:
          'You will need to sign in again to reserve or see your bookings.',
      cancelLabel: 'Stay signed in',
      confirmLabel: 'Sign out',
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      await SessionController.instance.signOut();
    } catch (error) {
      _showMessage(
        friendlyErrorMessage(
          error,
          fallback: 'Could not sign out. Please try again.',
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionController.instance;
    final theme = Theme.of(context);
    return Scaffold(
      // Figma "Customer Profile": white page, outlined cards.
      backgroundColor: Colors.white,
      // Customer redesign 2: shared header with the Orange 150 mark (H4).
      appBar: BrandAppBar(
        backgroundColor: CustomerColors.header,
        showLogo: false,
        titleTextStyle: CustomerColors.headerTitle,
        title: 'My Profile',
        actions: [
          if (session.isSignedIn)
            IconButton(
              tooltip: 'Refresh profile',
              onPressed: _busy ? null : _refresh,
              icon: const Icon(Icons.refresh),
            ),
        ],
      ),
      body: ListenableBuilder(
        listenable: session,
        builder: (context, _) {
          if (!session.isSignedIn) {
            _loadedForUserId = null;
            return const SignInPrompt(
              message:
                  'Sign in to see your bookings, measurements, contact '
                  'details and privacy settings.',
              from: RoutePaths.profile,
              // Single login: no "Staff sign in" link; staff use the same
              // Sign in button and are sent to the Dashboard by role.
            );
          }
          final userId = session.user!.id;
          if (_loadedForUserId != userId) _loadForUser(userId);
          return FutureBuilder<ProfileData>(
            future: _profileFuture!,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const LoadingView(message: 'Loading your profile...');
              }
              if (snapshot.hasError) {
                return ErrorView(
                  message: friendlyErrorMessage(
                    snapshot.error!,
                    fallback: 'Could not load your profile. Please try again.',
                  ),
                  onRetry: _refresh,
                );
              }
              return _content(snapshot.requireData, theme);
            },
          );
        },
      ),
    );
  }

  /// The profile page for a loaded profile.
  Widget _content(ProfileData profile, ThemeData theme) {
    final name = profile.fullName.trim();
    final phone = profile.phone?.trim() ?? '';
    const gap = EdgeInsets.fromLTRB(12, 10, 12, 0);

    return RefreshIndicator(
      onRefresh: () async => _refresh(),
      child: ListView(
        children: [
          if (_busy) const LinearProgressIndicator(),
          // Header card: initials, name (serif, Figma) and mobile.
          _OutlinedCard(
            margin: gap,
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                ExcludeSemantics(
                  child: CircleAvatar(
                    radius: 30,
                    backgroundColor: AppColors.maroon,
                    foregroundColor: Colors.white,
                    child: Text(
                      _initials(name),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name.isEmpty ? 'Add your name' : name,
                        style: const TextStyle(
                          fontFamily: 'serif',
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          color: Colors.black,
                        ),
                      ),
                      Text(
                        phone.isEmpty ? 'No mobile number yet' : phone,
                        style: const TextStyle(
                          color: CustomerColors.textMuted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Booking shortcuts with counts.
          _OutlinedCard(
            margin: gap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          'My Bookings',
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.black87,
                      ),
                      onPressed: () => context.goNamed(RouteNames.myBookings),
                      child: const Text('View All ›'),
                    ),
                  ],
                ),
                _bookingCounts(theme),
              ],
            ),
          ),

          _OutlinedCard(
            margin: gap,
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                // Customer redesign 2: saved items, one tap away (H6, H7).
                // By path only (catalog feature); it opens in the Browse tab.
                _tile(
                  Icons.favorite_border,
                  'Favorites',
                  'Gowns and suits you saved',
                  () => context.go(RoutePaths.favoritesFull),
                ),
                const Divider(height: 1, color: _divider),
                _tile(
                  Icons.straighten,
                  'Measurements',
                  profile.measurements?.hasValues == true
                      ? 'Saved'
                      : 'Not saved yet',
                  () => _editMeasurements(profile),
                ),
                const Divider(height: 1, color: _divider),
                _tile(
                  Icons.contact_phone_outlined,
                  'Contact details',
                  // Mobile and address (Phase 2), or a prompt to add them.
                  _contactSummary(phone, profile.address),
                  () => _editContact(profile),
                ),
                const Divider(height: 1, color: _divider),
                _tile(
                  Icons.assignment_outlined,
                  'Rental terms',
                  'What you agree to when you reserve',
                  _showTerms,
                ),
                const Divider(height: 1, color: _divider),
                _tile(
                  Icons.privacy_tip_outlined,
                  'Privacy and data',
                  'Consent and data deletion',
                  () => context.pushNamed(ProfileRoutes.privacyName),
                ),
              ],
            ),
          ),

          // Help Desk (Figma "Customer Help").
          _OutlinedCard(
            margin: gap,
            padding: EdgeInsets.zero,
            child: _tile(
              Icons.help_outline,
              'Help & Support',
              'How renting works, FAQs and shop contact',
              () => context.pushNamed(ProfileRoutes.helpName),
            ),
          ),

          // Figma: a small pink "Sign Out" button on the right.
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 16, 12, 0),
            child: Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: _busy ? null : _signOut,
                style: OutlinedButton.styleFrom(
                  backgroundColor: const Color(0xFFFBE3E5),
                  foregroundColor: AppColors.maroon,
                  side: const BorderSide(color: AppColors.maroon, width: 0.8),
                  minimumSize: const Size(120, 44),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                icon: const Icon(Icons.logout),
                label: const Text('Sign Out'),
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  /// The booking count per tab, shown on the My Bookings card.
  Widget _bookingCounts(ThemeData theme) {
    return FutureBuilder<Map<CustomerBookingTab, int>>(
      future: _countsFuture,
      builder: (context, snapshot) {
        final counts = snapshot.data ?? const {};
        return Row(
          children: [
            for (final tab in CustomerBookingTab.values)
              Expanded(child: _shortcut(tab, counts[tab] ?? 0, theme)),
          ],
        );
      },
    );
  }

  /// "09171234567 · Jaro, Iloilo City", or a prompt when both are empty.
  static String _contactSummary(String phone, String? address) {
    final parts = [
      if (phone.isNotEmpty) phone,
      if ((address ?? '').trim().isNotEmpty) address!.trim(),
    ];
    return parts.isEmpty
        ? 'Add your mobile number and address'
        : parts.join(' · ');
  }

  static const Map<CustomerBookingTab, IconData> _tabIcons = {
    CustomerBookingTab.toPay: Icons.account_balance_wallet_outlined,
    CustomerBookingTab.toPickUp: Icons.inventory_2_outlined,
    CustomerBookingTab.rented: Icons.checkroom_outlined,
    CustomerBookingTab.completed: Icons.check_circle_outline,
    CustomerBookingTab.cancelled: Icons.cancel_outlined,
  };

  /// One shortcut icon with its count badge.
  Widget _shortcut(CustomerBookingTab tab, int count, ThemeData theme) {
    return Semantics(
      button: true,
      label: '${tab.label}: $count',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => context.go('${RoutePaths.myBookings}?tab=${tab.key}'),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            children: [
              Badge(
                isLabelVisible: count > 0,
                label: Text('$count'),
                backgroundColor: AppColors.deepRed,
                child: Icon(_tabIcons[tab], color: AppColors.maroon, size: 28),
              ),
              const SizedBox(height: 6),
              Text(
                tab.label,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// One menu row with an icon, title and subtitle.
  Widget _tile(
    IconData icon,
    String title,
    String subtitle,
    VoidCallback onTap,
  ) => ListTile(
    leading: Icon(icon, color: AppColors.maroon),
    title: Text(title, style: const TextStyle(fontSize: 14)),
    subtitle: Text(
      subtitle,
      style: const TextStyle(color: CustomerColors.textMuted, fontSize: 12),
    ),
    trailing: const Icon(Icons.chevron_right),
    onTap: _busy ? null : onTap,
  );

  /// "Maggie Dee" -> "MD"; one word -> its first letter; nothing -> "?".
  static String _initials(String name) {
    final parts = name.split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    if (parts.isEmpty) return '?';
    final first = parts.first[0];
    final last = parts.length > 1 ? parts.last[0] : '';
    return (first + last).toUpperCase();
  }
}

/// Pink lines between the profile rows (Figma).
const Color _divider = Color(0xFFF2D9DC);

/// White card with a thin grey outline and rounded corners (Figma).
class _OutlinedCard extends StatelessWidget {
  const _OutlinedCard({
    required this.child,
    this.margin = EdgeInsets.zero,
    this.padding = const EdgeInsets.fromLTRB(16, 8, 8, 12),
  });

  final Widget child;
  final EdgeInsetsGeometry margin;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: CustomerColors.border),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}
