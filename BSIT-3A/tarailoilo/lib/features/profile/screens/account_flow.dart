import 'package:flutter/material.dart';
import '../../../data/content.dart';
import '../../../data/account_content.dart';
import '../widgets/account_widgets.dart' show AccountScope;
import '../../../widgets/anim.dart';
import 'account_pages.dart';
import 'account_screen.dart';
import '../../auth/screens/auth_screens.dart' show InfoScreen;
import '../../auth/controllers/auth_service.dart' as auth;
import 'help_screens.dart';

/// Everything inside the Account section, with its own small back stack so every
/// back button returns to the right page:
///
///   Account -> Help and Support -> Report a Problem / Report Incorrect Information / Troubleshooting
///   Account -> Notification Settings / Feedback / FAQ / TARA Guide / About Us / Edit Profile
///   Account -> My Journey (a separate router page, so Back returns to Account)
///
/// [AccountFlow] handles the system/Android back button itself: it steps back inside the section
/// first and only leaves it (via [onExit]) from the Account page.
class AccountFlow extends StatefulWidget {
  const AccountFlow({
    super.key,
    required this.accountType,
    required this.onExit,
    required this.onOpenItem,
    required this.onNavigate,
    required this.onLogOut,
    required this.onDeleteAccount,
    required this.onLoginRequired,
    required this.onOpenJourney,
  });

  /// Guest accounts get limited permissions (see kGuestBlockedRoutes).
  final AccountType accountType;

  /// Back from the Account page itself (returns to Home).
  final VoidCallback onExit;

  /// A Favorites / Foods card was tapped.
  final ValueChanged<ContentItem> onOpenItem;

  /// An FAQ navigation card was tapped.
  final ValueChanged<AppDestination> onNavigate;

  /// Both lead to the existing Welcome screen (Log in / Log in as Guest / Sign in here).
  final VoidCallback onLogOut;
  final VoidCallback onDeleteAccount;

  /// A guest tapped a locked feature and chose Log in (goes to the Welcome screen).
  final VoidCallback onLoginRequired;

  /// My Journey tile on the Account page.
  final VoidCallback onOpenJourney;


  @override
  State<AccountFlow> createState() => AccountFlowState();
}

class AccountFlowState extends State<AccountFlow> {
  List<AccountRoute> _stack = [AccountRoute.account];

  // Guests have no profile of their own. Signed-in users start blank and are
  // filled in from Supabase `profiles` by [_loadProfile].
  late AccountUser _user = widget.accountType == AccountType.guest
      ? kPlaceholderGuest
      : const AccountUser(firstName: '', fullName: '', avatar: '', memberSince: 0);

  @override
  void initState() {
    super.initState();
    if (widget.accountType == AccountType.registered) _loadProfile();
  }

  Future<void> _loadProfile() async {
    try {
      final p = await auth.loadProfile();
      if (p != null && mounted) setState(() => _user = AccountUser.fromProfile(p));
    } catch (_) {
      // Offline or server error: keep what is shown; the page still works.
    }
  }

  /// Goes back one page inside the Account section.
  /// Returns false when already on the Account page (the caller then leaves the section).
  bool back() {
    if (_stack.length <= 1) return false;
    setState(() => _stack = _stack.sublist(0, _stack.length - 1));
    return true;
  }

  void _back() {
    if (!back()) widget.onExit();
  }

  void _push(AccountRoute r) {
    // A guest can never reach a restricted page, whatever button or shortcut asked for it.
    if (!canOpenRoute(widget.accountType, r)) return;
    setState(() => _stack = [..._stack, r]);
  }

  @override
  Widget build(BuildContext context) {
    final route = _stack.last;
    return PopScope(
      // Step back inside the Account section first; leave it only from the Account page.
      canPop: _stack.length <= 1,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) back();
      },
      child: AccountScope(
        user: _user,
        type: widget.accountType,
        child: KeyedSubtree(
          key: ValueKey(route),
          child: FadeIn(child: _screen(route)),
        ),
      ),
    );
  }

  Widget _screen(AccountRoute route) {
    switch (route) {
      case AccountRoute.account:
        return AccountScreen(
          onBack: widget.onExit,
          onNavigate: _push,
          onOpenItem: widget.onOpenItem,
          onLogOut: widget.onLogOut,
          onDeleteAccount: widget.onDeleteAccount,
          onLoginRequired: widget.onLoginRequired,
          onOpenJourney: widget.onOpenJourney,
        );
      case AccountRoute.editProfile:
        // The existing Information screen, without Terms and with Save instead of Continue.
        return InfoScreen(
          editMode: true,
          onBack: _back,
          onComplete: () {
            _loadProfile(); // show the new name/avatar on the Account page
            _back();
          },
        );
      case AccountRoute.notifications:
        return NotificationSettingsScreen(onBack: _back);
      case AccountRoute.faq:
        return FaqScreen(onBack: _back, onNavigate: widget.onNavigate, onLoginRequired: widget.onLoginRequired);
      case AccountRoute.aboutUs:
        return AboutUsScreen(onBack: _back);
      case AccountRoute.help:
        return HelpSupportScreen(onBack: _back);
      case AccountRoute.changeAvatar:
        return ChangeAvatarScreen(
          initial: _user.avatar,
          onBack: _back,
          onSave: (a) {
            setState(() => _user = _user.copyWith(avatar: a));
            _back();
          },
        );
    }
  }
}