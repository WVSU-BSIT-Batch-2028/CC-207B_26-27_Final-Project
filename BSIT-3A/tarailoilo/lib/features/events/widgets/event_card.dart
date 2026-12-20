import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/marked_events.dart';
import '../../../core/utils/formatters.dart';
import '../../../models/app_event.dart';
import '../../../widgets/favorite_button.dart' show requireAccount;
import 'events_theme.dart';

/// Bookmark toggle for an event ("Events You Have Marked" in Account).
/// Guests get the "Log in to unlock" prompt instead.
class MarkEventButton extends ConsumerWidget {
  const MarkEventButton({super.key, required this.eventId, this.compact = false});

  final String eventId;

  /// Small icon for cards; otherwise an icon with a "Mark" / "Marked" label.
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final marked = ref.watch(markedEventsProvider).contains(eventId);
    void toggle() => requireAccount(
          context,
          'Marking events',
          () => ref.read(markedEventsProvider.notifier).toggle(eventId),
        );
    final icon = Icon(marked ? Icons.bookmark : Icons.bookmark_border, color: EventsColors.orange);
    if (compact) {
      return IconButton(
        tooltip: marked ? 'Unmark event' : 'Mark event',
        padding: const EdgeInsets.only(left: 6),
        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
        onPressed: toggle,
        icon: icon,
      );
    }
    return OutlinedButton.icon(
      onPressed: toggle,
      icon: icon,
      label: Text(marked ? 'Marked' : 'Mark'),
    );
  }
}

/// An event's picture, trying in order:
/// 1. the Facebook post photo ([imageUrl]); downloaded once, then kept on
///    the phone by cached_network_image, so it also shows offline;
/// 2. the local photo [photo] (the event's own, see [AppEvent.photoPath]);
/// 3. a colored tile with the category icon.
class EventImagePlaceholder extends StatelessWidget {
  const EventImagePlaceholder({
    super.key,
    required this.category,
    required this.photo,
    this.imageUrl,
    this.size = 110,
    this.iconSize = 44,
  });

  final EventCategory category;

  /// Path inside assets/contentImg/, e.g. `events/dinagyang.jpg`.
  final String photo;
  final String? imageUrl;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    // Icon tile; [missing] adds "No photo available" (left off while loading).
    Widget tile({required bool missing}) => Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: EventsColors.orange.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(category.icon, size: iconSize, color: EventsColors.orange),
              // Small tiles (Similar Events) only have room for the icon.
              if (missing && size >= 80) ...[
                const SizedBox(height: 4),
                const Text(
                  'No photo available',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11, color: EventsColors.orange, fontWeight: FontWeight.w600),
                ),
              ],
            ],
          ),
        );
    final categoryPhoto = Image.asset(
      'assets/contentImg/$photo',
      width: size,
      height: size,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => tile(missing: true),
    );
    final url = imageUrl;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: url == null
          ? categoryPhoto
          : CachedNetworkImage(
              imageUrl: url,
              // Facebook links change daily; cache by the photo itself, not the
              // query string, so a renewed link doesn't download it again.
              cacheKey: Uri.parse(url).replace(query: '').toString(),
              width: size,
              height: size,
              fit: BoxFit.cover,
              placeholder: (_, _) => tile(missing: false),
              errorWidget: (_, _, _) => categoryPhoto,
            ),
    );
  }
}

/// Small badge shown on events that an admin approved (spec S20).
class VerifiedBadge extends StatelessWidget {
  const VerifiedBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.deepPurple.shade50,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        'Verified Event',
        style: TextStyle(fontSize: 10, color: Colors.deepPurple.shade700, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// One event row in the Figma style: image on the left, then title, dates,
/// time, venue and "Details.....".
class EventCard extends StatelessWidget {
  const EventCard({super.key, required this.event, required this.onTap});

  final AppEvent event;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final body = textTheme.bodySmall?.copyWith(color: EventsColors.cardTitle);

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: EventsColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              EventImagePlaceholder(category: event.category, photo: event.photoPath, imageUrl: event.imageUrl),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      event.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleSmall?.copyWith(
                        color: EventsColors.cardTitle,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(formatDateRange(event.startsAt, event.endsAt), style: body),
                    Text(
                      event.allDay
                          ? (event.datesApproximate ? 'All day · subject to official schedule' : 'All day')
                          : formatTimeRange(event.startsAt, event.endsAt),
                      style: body,
                    ),
                    Text(event.venue ?? 'TBA', maxLines: 1, overflow: TextOverflow.ellipsis, style: body),
                    if (event.aiFound) ...[
                      const SizedBox(height: 4),
                      const VerifiedBadge(),
                    ],
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Text('Details.....', style: body),
                        const Spacer(),
                        MarkEventButton(eventId: event.id, compact: true),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
