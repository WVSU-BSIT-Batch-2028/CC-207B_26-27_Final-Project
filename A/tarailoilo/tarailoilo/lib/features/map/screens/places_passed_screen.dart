import '../../../widgets/page_header.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/routes.dart';
import '../../../core/utils/formatters.dart' show formatDistance;
import '../../../data/iloilo_places.dart';
import '../../../data/journey_store.dart';
import '../controllers/places_tracker.dart';
import '../widgets/explore_map_widgets.dart'
    show mapHeaderBg, mapMagenta, mapTitle, mapLegendText;

// ── small helpers shared with the route detail screen ───────────────
const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String journeyDateLabel(DateTime d) {
  final t = d.toLocal();
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final m = t.minute.toString().padLeft(2, '0');
  final ampm = t.hour < 12 ? 'AM' : 'PM';
  return '${_months[t.month - 1]} ${t.day}, ${t.year} · $h:$m $ampm';
}

String journeyDurationLabel(Duration d) {
  final mins = d.inMinutes;
  if (mins < 1) return '< 1 min';
  if (mins >= 60) return '${mins ~/ 60} h ${mins % 60} min';
  return '$mins min';
}

/// Pink header used by both journey screens (matches the map header).
/// Back returns to the previous page (the Account page, or My Journey).
class JourneyHeader extends StatelessWidget {
  const JourneyHeader({super.key, required this.title});
  final String title;

  @override
  Widget build(BuildContext context) => PageHeader(
        title: title,
        background: mapHeaderBg,
        accent: mapMagenta,
        titleColor: mapTitle,
        onBack: () => context.canPop() ? context.pop() : context.go(AppRoutes.profile),
      );
}

class _PlaceStat {
  _PlaceStat(this.last);
  JourneyPlace last;
  int count = 0;
}

/// S16 "My Journey": the routes you traveled and the places you passed.
class PlacesPassedScreen extends StatefulWidget {
  const PlacesPassedScreen({super.key});

  @override
  State<PlacesPassedScreen> createState() => _PlacesPassedScreenState();
}

class _PlacesPassedScreenState extends State<PlacesPassedScreen> {
  final _store = JourneyStore.instance;

  @override
  void initState() {
    super.initState();
    _store.load();
  }

  Future<void> _confirmDelete(Journey j) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this route?'),
        content: const Text('It will be removed from your account.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) _store.remove(j.id);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Column(
        children: [
          const JourneyHeader(title: 'MY JOURNEY'),
          Expanded(
            child: ListenableBuilder(
              listenable: _store,
              builder: (context, _) {
                final journeys = _store.journeys;
                if (journeys.isEmpty) return _empty(context);
                return _content(context, journeys);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _empty(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.route, size: 56, color: mapMagenta),
            const SizedBox(height: 12),
            const Text(
              'No journeys yet',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            const Text(
              'Open the Map and start moving. Your route and the places you pass are saved here.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: mapMagenta),
              onPressed: () => context.go(AppRoutes.map),
              child: const Text('Open map'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _content(BuildContext context, List<Journey> journeys) {
    final stats = <String, _PlaceStat>{};
    var totalMeters = 0.0;
    for (final j in journeys) {
      totalMeters += j.distanceMeters;
      for (final p in j.places) {
        final s = stats.putIfAbsent(p.slug, () => _PlaceStat(p));
        s.count++;
        if (p.at.isAfter(s.last.at)) s.last = p;
      }
    }
    final places = stats.values.toList()
      ..sort((a, b) => b.last.at.compareTo(a.last.at));
    final activeId = PlacesTracker.instance.journey?.id;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _chip(Icons.route, '${journeys.length} routes'),
            _chip(Icons.place_outlined, '${places.length} places'),
            _chip(Icons.straighten, formatDistance(totalMeters)),
          ],
        ),
        const SizedBox(height: 20),
        const Text(
          'Places you passed',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: mapTitle,
          ),
        ),
        const SizedBox(height: 6),
        if (places.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('No landmarks or restaurants passed yet.'),
          )
        else
          for (final s in places)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.location_on, color: s.last.category.color),
              title: Text(
                s.last.name,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                'Passed ${s.count}× · last ${journeyDateLabel(s.last.at)}',
                style: const TextStyle(color: mapLegendText, fontSize: 12),
              ),
              trailing: const Icon(Icons.chevron_right, color: mapMagenta),
              onTap: () => context.go(AppRoutes.mapFocus(s.last.slug)),
            ),
        const SizedBox(height: 20),
        const Text(
          'Your routes',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: mapTitle,
          ),
        ),
        const SizedBox(height: 8),
        for (final j in journeys)
          Card(
            elevation: 0,
            margin: const EdgeInsets.only(bottom: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: Color(0xFFE9C9DD)),
            ),
            child: ListTile(
              leading: const CircleAvatar(
                backgroundColor: mapHeaderBg,
                child: Icon(Icons.route, color: mapMagenta),
              ),
              title: Text(
                journeyDateLabel(j.startedAt),
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
              subtitle: Text(
                '${formatDistance(j.distanceMeters)} · ${journeyDurationLabel(j.duration)}'
                ' · ${j.places.length} places'
                '${j.id == activeId ? ' · recording…' : ''}',
                style: const TextStyle(fontSize: 12),
              ),
              trailing: j.id == activeId
                  ? const Icon(
                      Icons.fiber_manual_record,
                      color: mapMagenta,
                      size: 16,
                    )
                  : IconButton(
                      tooltip: 'Delete',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => _confirmDelete(j),
                    ),
              onTap: () => context.push(AppRoutes.route(j.id)),
            ),
          ),
      ],
    );
  }

  Widget _chip(IconData icon, String label) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      color: mapHeaderBg,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: mapMagenta),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );
}
