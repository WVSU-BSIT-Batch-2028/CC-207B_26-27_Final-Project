import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/favorites.dart';
import '../../../app/marked_events.dart';
import '../../events/controllers/events_controller.dart';
import '../../../widgets/components.dart' show Collection;
import '../../../data/content.dart';
import '../../../data/content_repository.dart';
import '../../../data/remote/supabase_service.dart';
import '../../../widgets/icons.dart';
import '../../../data/account_content.dart';
import '../../../app/theme.dart';
import '../widgets/account_widgets.dart';

/// Account main page: profile, account features, settings and Log Out.
///
/// Favorites shows the landmarks the user hearted (shared with Home and the Landmarks page).
/// Events and Foods reuse the existing [Collection] carousel (same cards, same touchdown effect,
/// same arrow). Their content is placeholder for now.
class AccountScreen extends ConsumerWidget {
  const AccountScreen({
    super.key,
    required this.onBack,
    required this.onNavigate,
    required this.onOpenItem,
    required this.onLogOut,
    required this.onDeleteAccount,
    required this.onLoginRequired,
    required this.onOpenJourney,
  });

  final VoidCallback onBack;
  final ValueChanged<AccountRoute> onNavigate;
  final ValueChanged<ContentItem> onOpenItem;
  final VoidCallback onLogOut;
  final VoidCallback onDeleteAccount;

  /// A guest chose Log in from the "Log in to unlock" prompt.
  final VoidCallback onLoginRequired;

  /// Opens the My Journey page (routes recorded on the Map + places passed).
  final VoidCallback onOpenJourney;


  Future<void> _deleteFlow(BuildContext context) async {
    final confirmed = await showDeleteAccountDialog(context);
    // TODO(backend): call the real delete-account API here before leaving.
    if (confirmed) onDeleteAccount();
  }

  Future<void> _askLogin(BuildContext context, String feature) async {
    final login = await showLoginRequiredDialog(context, feature: feature);
    if (login) onLoginRequired();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scope = AccountScope.of(context);
    final user = scope.user;
    final guest = scope.isGuest;
    final favoriteIds = ref.watch(favoritesProvider);
    final allEvents = ref.watch(eventsFeedProvider).value;
    final markedEvents = [
      for (final id in ref.watch(markedEventsProvider))
        if (allEvents?.byId(id) case final e?) eventToItem(e),
    ];
    return AccountScaffold(
      route: AccountRoute.account,
      onBack: onBack,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ProfileCard(
            user: user,
            guest: guest,
            // Guests can't edit their profile, only pick one of the six avatars.
            onEdit: () => onNavigate(guest ? AccountRoute.changeAvatar : AccountRoute.editProfile),
          ),
          const SizedBox(height: 30),
          const SectionTitle('Account Features', big: true),
          const SizedBox(height: 18),

          // Favorites: the landmarks the user hearted, newest first.
          ListenableBuilder(
            listenable: ContentRepository.instance,
            builder: (context, _) {
              final all = ContentRepository.instance.landmarks;
              final items = [
                for (final id in favoriteIds) ...all.where((l) => l.id == id),
              ];
              if (items.isEmpty) return _EmptyFavorites(guest: guest);
              return Collection(
                title: 'Favorites',
                items: items,
                onOpen: onOpenItem,
              );
            },
          ),
          const SizedBox(height: 14),

          // My Journey: the recorded routes and the places you passed.
          // (Landmarks Passed no longer exists as a separate feature.)
          PressTile(
            leadingSvg: Ic.route,
            title: 'My Journey',
            description: 'See the places you have explored.',
            disabled: guest,
            onLockedTap: () => _askLogin(context, 'My Journey'),
            onTap: onOpenJourney,
          ),
          const SizedBox(height: 28),

          // Events the user bookmarked (newest first); tapping opens the event.
          if (markedEvents.isEmpty)
            _EmptyMarkedEvents(guest: guest)
          else
            Collection(title: 'Events You Have Marked', items: markedEvents, onOpen: onOpenItem),
          const SizedBox(height: 14),
          // Foods Archive: the dishes the user saved (same favorites table), newest first.
          ListenableBuilder(
            listenable: ContentRepository.instance,
            builder: (context, _) {
              final all = ContentRepository.instance.foods;
              final items = [
                for (final id in favoriteIds) ...all.where((f) => f.id == id),
              ];
              if (items.isEmpty) {
                return _EmptyCollection(
                  title: 'Foods Archive',
                  message: guest
                      ? 'Log in to save dishes here.'
                      : 'No saved dishes yet. Tap the heart on a dish to keep it here.',
                );
              }
              return Collection(title: 'Foods Archive', items: items, onOpen: onOpenItem);
            },
          ),
          const SizedBox(height: 30),

          const SectionTitle('Account Settings', big: true),
          const SizedBox(height: 18),
          for (final group in kSettingsGroups) ...[
            SectionTitle(group.title),
            const SizedBox(height: 10),
            for (final entry in group.entries) ...[
              PressTile(
                leadingSvg: AcIc.byKey(entry.icon),
                title: entry.label,
                tone: entry.action == SettingsAction.deleteAccount ? TileTone.red : TileTone.purple,
                onTap: () {
                  if (entry.sitePath != null) {
                    openInfoSite(entry.sitePath!);
                  } else if (entry.route != null) {
                    onNavigate(entry.route!);
                  } else if (entry.action == SettingsAction.deleteAccount) {
                    _deleteFlow(context);
                  }
                },
              ),
              const SizedBox(height: 10),
            ],
            const SizedBox(height: 14),
          ],

          // Log Out sits at the very bottom.
          const SizedBox(height: 6),
          TintButton(
            label: 'Log Out',
            tint: TintColor.red,
            leadingBuilder: (c) => Icn(AcIc.logout, size: 20, color: c),
            onPressed: onLogOut,
          ),
        ],
      ),
    );
  }
}

/// Shown in place of the Favorites carousel until something is hearted.
class _EmptyFavorites extends StatelessWidget {
  const _EmptyFavorites({required this.guest});
  final bool guest;

  @override
  Widget build(BuildContext context) => _EmptyCollection(
        title: 'Favorites',
        message: guest
            ? 'Log in to save your favorite landmarks here.'
            : 'No favorites yet. Tap Add to Favorites on a landmark to save it here.',
      );
}

/// Shown in place of "Events You Have Marked" until an event is bookmarked.
class _EmptyMarkedEvents extends StatelessWidget {
  const _EmptyMarkedEvents({required this.guest});
  final bool guest;

  @override
  Widget build(BuildContext context) => _EmptyCollection(
        title: 'Events You Have Marked',
        message: guest
            ? 'Log in to mark events and keep them here.'
            : 'No marked events yet. Tap the bookmark on an event to keep it here.',
      );
}

/// Section title + a bordered note, used when a collection has no cards.
class _EmptyCollection extends StatelessWidget {
  const _EmptyCollection({required this.title, required this.message});
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: jost(size: 22.4, weight: FontWeight.w600, color: AppColors.pur)),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: rgba(205, 123, 180, .55), width: 1.5),
          ),
          child: Text(message, style: jost(size: 14.4, height: 1.5, color: AppColors.soft)),
        ),
      ],
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.user, required this.guest, required this.onEdit});
  final AccountUser user;
  final bool guest;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: rgba(205, 123, 180, .55), width: 1.5),
        boxShadow: [BoxShadow(color: rgba(165, 70, 136, .13), blurRadius: 18, offset: const Offset(0, 6))],
      ),
      child: Row(
        children: [
          ProfileAvatar(name: user.avatar, photoUrl: user.photoUrl),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.fullName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: jost(size: 21, weight: FontWeight.w700, height: 1.2, color: AppColors.deep),
                ),
                const SizedBox(height: 2),
                // The email the account was registered with (guests have none).
                if (SupabaseService.currentUser?.email case final email? when !guest)
                  Text(
                    email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: jost(size: 13.6, weight: FontWeight.w700, color: AppColors.soft),
                  ),
                Text(
                  guest ? kGuestAccountLabel : 'Member since ${user.memberSince}',
                  style: jost(size: 13.6, color: AppColors.soft),
                ),
                const SizedBox(height: 12),
                TintButton(
                  label: guest ? 'Change Avatar' : 'Edit Profile',
                  tint: TintColor.purple,
                  fit: true,
                  leadingBuilder: (c) => Icn(AcIc.edit, size: 18, color: c),
                  onPressed: onEdit,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}