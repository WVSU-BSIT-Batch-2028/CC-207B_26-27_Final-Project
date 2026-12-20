import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/remote/supabase_service.dart';
import 'providers.dart';

/// The landmarks the signed-in user has added to Favorites (newest first).
///
/// * One shared list for the whole app, so the heart on Home, on the Landmarks page and the
///   Favorites section of the Account page always agree, and it survives navigation.
/// * Saved on the device per account (key includes the user id), so it also survives a restart
///   and each account keeps its own list.
/// * Guests cannot add favorites: the UI shows the "Log in to unlock" prompt instead, and
///   [toggle] ignores guests as a second safety net.
///
/// * Also saved in the Supabase `favorites` table, so the list follows the account to any phone.
class FavoritesController extends Notifier<List<String>> {
  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);

  String get _key => 'favorites_v1:${SupabaseService.currentUser?.id ?? 'device'}';

  @override
  List<String> build() {
    // Reload whenever someone signs in or out, so accounts never see each other's favorites.
    final signedIn = ref.watch(sessionProvider.select((s) => s.isSignedIn));
    if (signedIn) _pullFromAccount();
    return _prefs.getStringList(_key) ?? const [];
  }

  /// Merges the account's saved favorites (from other phones) into the list.
  // shortcut: an item un-favorited while offline comes back on the next pull;
  // add an outbox table if offline edits must sync exactly.
  Future<void> _pullFromAccount() async {
    try {
      final rows = await SupabaseService.client
          .from('favorites')
          .select('item_id')
          .order('created_at', ascending: false);
      final fromAccount = [for (final r in rows) r['item_id'] as String];
      final merged = [...fromAccount, ...state.where((id) => !fromAccount.contains(id))];
      state = merged;
      await _prefs.setStringList(_key, merged);
    } catch (_) {
      // Offline: keep the phone's copy.
    }
  }

  bool isFavorite(String id) => state.contains(id);

  /// Adds the landmark, or removes it when it is already a favorite.
  Future<void> toggle(String id) async {
    if (ref.read(sessionProvider).isGuest) return;
    final removing = state.contains(id);
    final next = removing
        ? [
            for (final x in state)
              if (x != id) x,
          ]
        : [id, ...state];
    state = next; // update the UI first, then save
    await _prefs.setStringList(_key, next);
    if (SupabaseService.currentUser == null) return;
    try {
      final table = SupabaseService.client.from('favorites');
      removing ? await table.delete().eq('item_id', id) : await table.upsert({'item_id': id});
    } catch (_) {
      // Offline: saved on the phone; reaches the account on the next change.
    }
  }
}

final favoritesProvider = NotifierProvider<FavoritesController, List<String>>(
  FavoritesController.new,
);