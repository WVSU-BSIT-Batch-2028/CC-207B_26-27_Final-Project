import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/content.dart' show ContentItem, ContentType;
import '../../../data/local/events_cache.dart';
import '../../../data/remote/events_service.dart';
import '../../../models/app_event.dart';
import '../data/staple_events.dart';

/// What the Events screens display.
class EventsFeed {
  const EventsFeed({
    required this.events,
    this.offlineNotice,
  });

  /// Staple events + Supabase events, sorted by start date.
  final List<AppEvent> events;

  /// Set when the online events could not be refreshed, e.g.
  /// "Offline: showing events saved on Nov 24, 9:00 AM".
  final String? offlineNotice;

  /// Finds one event by ID (for the detail screen).
  AppEvent? byId(String id) {
    for (final e in events) {
      if (e.id == id) return e;
    }
    return null;
  }
}

final eventsServiceProvider = Provider<EventsService>((ref) => EventsService());

final eventsCacheProvider = Provider<EventsCache>(
  (ref) => EventsCache(ref.watch(sharedPreferencesProvider)),
);

/// Loads the events feed.
///
/// 1. Staple festivals/holidays are always available (offline-first).
/// 2. Try Supabase; on success, save the result to the offline cache.
/// 3. If Supabase fails (offline, timeout, not configured), fall back to
///    the cache and tell the user with [EventsFeed.offlineNotice].
///
/// Pull-to-refresh calls `ref.refresh(eventsFeedProvider.future)`.
final eventsFeedProvider = FutureProvider<EventsFeed>((ref) async {
  final service = ref.read(eventsServiceProvider);
  final cache = ref.read(eventsCacheProvider);
  final now = DateTime.now();
  final staple = StapleEvents.forUpcomingYears(now);

  List<AppEvent> online;
  String? notice;
  try {
    online = await service.fetchEvents(since: pastWindowStart(now));
    await cache.save(online);
  } catch (_) {
    online = cache.load() ?? const [];
    final savedAt = cache.savedAt;
    notice = savedAt == null
        ? 'Could not load the latest events. Showing yearly Iloilo events only.'
        : 'Offline: showing events saved on ${_shortDate(savedAt)}.';
  }

  final all = [...staple, ...online]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  return EventsFeed(events: all, offlineNotice: notice);
});

String _shortDate(DateTime d) {
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final minute = d.minute.toString().padLeft(2, '0');
  return '${months[d.month - 1]} ${d.day}, $hour:$minute ${d.hour < 12 ? 'AM' : 'PM'}';
}

/// Search text + category filter applied to a list of events.
///
/// Kept as a plain function so it is easy to unit test and to explain.
List<AppEvent> filterEvents(
  List<AppEvent> events, {
  String query = '',
  EventCategory? category,
}) {
  final q = query.trim().toLowerCase();
  return events.where((e) {
    if (category != null && e.category != category) return false;
    if (q.isEmpty) return true;
    return e.title.toLowerCase().contains(q) ||
        (e.venue?.toLowerCase().contains(q) ?? false) ||
        (e.description?.toLowerCase().contains(q) ?? false);
  }).toList();
}

/// Oldest date the Past Events section reaches back to: January 1 of this
/// year, except in January–March, when it goes back 3 months into last year
/// (January → October 1). From April, last year's events are no longer shown.
DateTime pastWindowStart(DateTime now) =>
    now.month <= 3 ? DateTime(now.year, now.month - 3, 1) : DateTime(now.year, 1, 1);

/// The months shown in the Past Events dropdown, newest first
/// (this month back to [pastWindowStart]). Each value is the 1st of the month.
List<DateTime> pastMonths(DateTime now) {
  final first = pastWindowStart(now);
  return [
    for (var m = DateTime(now.year, now.month, 1);
        !m.isBefore(first);
        m = DateTime(m.year, m.month - 1, 1))
      m,
  ];
}

/// Events split into the three Events-tab sections.
class EventSections {
  const EventSections(this.ongoing, this.upcoming, this.past);

  final List<AppEvent> ongoing;

  /// Soonest first.
  final List<AppEvent> upcoming;

  /// Ended within the past window, newest first.
  final List<AppEvent> past;
}

/// Sorts events into Ongoing / Upcoming / Past.
///
/// A yearly (staple) event appears in Upcoming only when it is at most
/// 3 months away, so a festival that just happened shows in Past instead of
/// its next-year copy showing in Upcoming.
EventSections splitEvents(List<AppEvent> events, DateTime now) {
  final stapleLimit = DateTime(now.year, now.month + 3, now.day);
  final yearLimit = now.add(const Duration(days: 365));
  final windowStart = pastWindowStart(now);
  return EventSections(
    events.where((e) => e.isOngoing(now)).toList(),
    events
        .where((e) =>
            e.isUpcoming(now) &&
            e.startsAt.isBefore(e.source == EventSource.staple ? stapleLimit : yearLimit))
        .toList(),
    events.where((e) => e.endsAt.isBefore(now) && !e.endsAt.isBefore(windowStart)).toList()
      ..sort((a, b) => b.startsAt.compareTo(a.startsAt)),
  );
}

/// Converts an event into the card model used by the Home and Account
/// designs (ESCALADA's [ContentItem]): the Facebook post photo if there is
/// one (cached by the card's image loader), else the category photo.
ContentItem eventToItem(AppEvent e) => ContentItem(
      id: e.id,
      type: ContentType.event,
      image: e.imageUrl ?? e.photoPath,
      name: e.title,
      short: e.description ?? '',
      date: formatDateRange(e.startsAt, e.endsAt),
      location: e.venue,
    );

/// Up to [limit] other events in the same category, upcoming first
/// (the "Similar Events" section of S21).
List<AppEvent> similarEvents(List<AppEvent> all, AppEvent event, DateTime now, {int limit = 3}) {
  return all
      .where((e) =>
          e.id != event.id &&
          e.title != event.title && // skip next year's copy of the same staple event
          e.category == event.category &&
          !e.endsAt.isBefore(now))
      .take(limit)
      .toList();
}
