import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/favorites.dart';
import '../app/providers.dart';
import '../app/theme.dart';
import '../data/content.dart';
import '../features/auth/controllers/terms_acceptance.dart';
import '../features/profile/widgets/account_widgets.dart' show showLoginRequiredDialog;
import 'icons.dart';

/* ------------------------------------------------------------------- Icons */

String _heart({required bool filled}) =>
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="${filled ? '#000' : 'none'}" '
    'stroke="#000" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
    '<path d="M12 20.5s-7.5-4.6-7.5-10.4A4.3 4.3 0 0 1 12 7.6a4.3 4.3 0 0 1 7.5 2.5c0 5.8-7.5 10.4-7.5 10.4z"/></svg>';

final String _heartOutline = _heart(filled: false);
final String _heartFilled = _heart(filled: true);

/* ------------------------------------------------------------ Guest prompt */

/// Shows "Log in to unlock" and, if the guest chooses Log in, sends them back to the
/// Welcome screen (same behaviour as the TARA Lens prompt on Home).
Future<void> askGuestToLogIn(BuildContext context, WidgetRef ref, {String feature = 'Favorites'}) async {
  final login = await showLoginRequiredDialog(context, feature: feature);
  if (login && context.mounted) {
    termsAcceptance.setAccepted(false);
    ref.read(sessionProvider.notifier).signOut();
  }
}

/// Runs [action] for logged-in users. Guests get the "Log in to unlock"
/// prompt instead (guests may only view, never create or change data).
/// Works from any widget: it reads the session from the nearest ProviderScope.
Future<void> requireAccount(BuildContext context, String feature, VoidCallback action) async {
  final container = ProviderScope.containerOf(context, listen: false);
  if (!container.read(sessionProvider).isGuest) return action();
  final login = await showLoginRequiredDialog(context, feature: feature);
  if (login && context.mounted) {
    termsAcceptance.setAccepted(false);
    container.read(sessionProvider.notifier).signOut();
  }
}

/* ------------------------------------------------------------------ Button */

/// "Add to Favorites" button shown directly under a landmark photo.
/// Glass pink by default; solid purple with a filled heart once added. Tapping again removes it.
/// Guests get the "Log in to unlock" prompt and nothing is saved.
class FavoriteButton extends ConsumerStatefulWidget {
  const FavoriteButton({super.key, required this.item});
  final ContentItem item;

  @override
  ConsumerState<FavoriteButton> createState() => _FavoriteButtonState();
}

class _FavoriteButtonState extends ConsumerState<FavoriteButton> {
  bool _down = false;

  Future<void> _tap() async {
    if (ref.read(sessionProvider).isGuest) {
      await askGuestToLogIn(context, ref);
      return;
    }
    await ref.read(favoritesProvider.notifier).toggle(widget.item.id);
  }

  @override
  Widget build(BuildContext context) {
    final fav = ref.watch(favoritesProvider.select((ids) => ids.contains(widget.item.id)));
    final solid = fav || _down;
    final textColor = solid ? Colors.white : const Color(0xFF7D2F66);

    return Semantics(
      button: true,
      toggled: fav,
      label: fav ? 'Remove ${widget.item.name} from Favorites' : 'Add ${widget.item.name} to Favorites',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _down = true),
        onTapUp: (_) => setState(() => _down = false),
        onTapCancel: () => setState(() => _down = false),
        onTap: _tap,
        child: AnimatedScale(
          scale: _down ? 0.95 : 1,
          duration: const Duration(milliseconds: 140),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 350),
            curve: Curves.ease,
            constraints: const BoxConstraints(minHeight: 44), // easy to tap on a phone
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: solid
                    ? [rgba(165, 70, 136, 1), rgba(165, 70, 136, .9)]
                    : [rgba(205, 123, 180, .28), rgba(205, 123, 180, .14)],
              ),
              border: Border.all(
                color: solid ? AppColors.pur : rgba(205, 123, 180, .55),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: rgba(165, 70, 136, solid ? .35 : .12),
                  blurRadius: solid ? 12 : 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            // FittedBox keeps the label on one line on narrow cards.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 350),
                    switchInCurve: Curves.easeOutBack,
                    transitionBuilder: (child, anim) => ScaleTransition(
                      scale: anim,
                      child: FadeTransition(opacity: anim, child: child),
                    ),
                    child: Icn(
                      fav ? _heartFilled : _heartOutline,
                      key: ValueKey(fav),
                      size: 20,
                      color: textColor,
                    ),
                  ),
                  const SizedBox(width: 8),
                  AnimatedDefaultTextStyle(
                    duration: const Duration(milliseconds: 350),
                    style: jost(size: 13.6, weight: FontWeight.w600, color: textColor),
                    child: Text(fav ? 'Added to Favorites' : 'Add to Favorites'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/* ------------------------------------------------------------------- Badge */

/// Heart that pops in on the upper part of the photo once the landmark is a favorite.
/// Place it in a Stack over the photo (it ignores touches).
class FavoriteBadge extends ConsumerWidget {
  const FavoriteBadge({super.key, required this.item});
  final ContentItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fav = ref.watch(favoritesProvider.select((ids) => ids.contains(item.id)));
    return IgnorePointer(
      child: AnimatedScale(
        scale: fav ? 1 : 0.4,
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutBack,
        child: AnimatedOpacity(
          opacity: fav ? 1 : 0,
          duration: const Duration(milliseconds: 250),
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
              boxShadow: [BoxShadow(color: rgba(0, 0, 0, .22), blurRadius: 8, offset: const Offset(0, 2))],
            ),
            child: Center(child: Icn(_heartFilled, size: 19, color: AppColors.bright)),
          ),
        ),
      ),
    );
  }
}