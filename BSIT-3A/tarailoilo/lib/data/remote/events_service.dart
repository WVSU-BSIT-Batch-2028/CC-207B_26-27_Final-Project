import '../../core/constants.dart';
import '../../core/errors.dart';
import '../../models/app_event.dart';
import 'supabase_service.dart';

/// Reads approved events from the Supabase `events` table.
///
/// RLS lets everyone (guests too) read rows where `is_deleted = false`.
class EventsService {
  /// Events that end on or after [since] (the start of the Past Events
  /// window), so the calendar and Past Events can show recent past events.
  Future<List<AppEvent>> fetchEvents({required DateTime since}) async {
    if (!SupabaseService.isReady) {
      throw const AppException('Online events are not configured (.env missing).');
    }
    final rows = await SupabaseService.client
        .from('events')
        .select()
        .eq('is_deleted', false)
        .gte('ends_at', since.toUtc().toIso8601String())
        .order('starts_at')
        .timeout(AppConstants.networkTimeout);

    return rows.map(AppEvent.fromJson).toList();
  }
}
