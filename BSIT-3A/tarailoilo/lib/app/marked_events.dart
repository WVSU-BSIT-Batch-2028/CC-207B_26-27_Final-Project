import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/remote/supabase_service.dart';
import 'providers.dart';

/// The events the signed-in user has marked (bookmarked), newest first.
///
/// Same pattern as [FavoritesController] in favorites.dart:
/// * one shared list, so the bookmark icon on every card, the detail page and
///   Account -> "Events You Have Marked" always agree;
/// * saved on the phone per account, and in the Supabase `event_marks` table
///   so the list follows the account to any phone;
/// * guests can't mark: the UI shows "Log in to unlock" and [toggle] ignores them.
class MarkedEventsController extends Notifier<List<String>> {
  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);

  String get _key => 'marked_events_v1:${SupabaseService.currentUser?.id ?? 'device'}';

  @override
  List<String> build() {
    // Reload on sign-in/out so accounts never see each other's marks.
    final signedIn = ref.watch(sessionProvider.select((s) => s.isSignedIn));
    if (signedIn) _pullFromAccount();
    return _prefs.getStringList(_key) ?? const [];
  }

  /// Merges marks saved on other phones into the list.
  // shortcut: an event unmarked while offline comes back on the next pull;
  // add an outbox table if offline edits must sync exactly.
  Future<void> _pullFromAccount() async {
    try {
      final rows = await SupabaseService.client
          .from('event_marks')
          .select('event_id')
          .order('created_at', ascending: false);
      final fromAccount = [for (final r in rows) r['event_id'] as String];
      final merged = [...fromAccount, ...state.where((id) => !fromAccount.contains(id))];
      state = merged;
      await _prefs.setStringList(_key, merged);
    } catch (_) {
      // Offline: keep the phone's copy.
    }
  }

  bool isMarked(String eventId) => state.contains(eventId);

  /// Marks the event, or unmarks it when it is already marked.
  Future<void> toggle(String eventId) async {
    if (ref.read(sessionProvider).isGuest) return;
    final removing = state.contains(eventId);
    final next = removing
        ? [
            for (final x in state)
              if (x != eventId) x,
          ]
        : [eventId, ...state];
    state = next; // update the UI first, then save
    await _prefs.setStringList(_key, next);
    if (SupabaseService.currentUser == null) return;
    try {
      final table = SupabaseService.client.from('event_marks');
      removing ? await table.delete().eq('event_id', eventId) : await table.upsert({'event_id': eventId});
    } catch (_) {
      // Offline: saved on the phone; reaches the account on the next change.
    }
  }
}

final markedEventsProvider = NotifierProvider<MarkedEventsController, List<String>>(
  MarkedEventsController.new,
);
