import '../../../widgets/page_header.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';

import '../../../app/routes.dart';
import '../../../core/utils/formatters.dart';
import '../controllers/route_navigator.dart';
import '../../../data/iloilo_places.dart';
import '../../../data/offline_map_service.dart';

const mapHeaderBg = Color(0xFFF8E8F4);
const mapMagenta = Color(0xFFD1189B);
const mapTitle = Color(0xFFA63F8C);
const mapLegendText = Color(0xFF6B1F58);
const mapDropdownBg = Color(0xFFD9AED0);
const mapMenuBg = Color(0xFF5E2A52);
const mapRouteBlue = Color(0xFF1A73E8);

class MapHeader extends StatelessWidget {
  const MapHeader({super.key, required this.onScan});
  final VoidCallback onScan;

  @override
  Widget build(BuildContext context) => PageHeader(
        title: 'TARA MAPS',
        background: mapHeaderBg,
        accent: mapMagenta,
        titleColor: mapTitle,
        trailing: Tooltip(
          message: 'Scan Landmark',
          child: InkWell(
            onTap: onScan,
            customBorder: const CircleBorder(),
            child: Container(
              width: 44,
              height: 44,
              decoration: const BoxDecoration(color: mapTitle, shape: BoxShape.circle),
              child: const Icon(Icons.photo_camera_outlined, color: Colors.white),
            ),
          ),
        ),
      );
}

class MapLegend extends StatelessWidget {
  const MapLegend({super.key});
  Widget _item(PlaceCategory c) => SizedBox(
    width: 96,
    child: Row(
      children: [
        Icon(Icons.location_on_outlined, size: 16, color: c.color),
        const SizedBox(width: 4),
        Text(
          c.label,
          style: const TextStyle(fontSize: 10, color: mapLegendText),
        ),
      ],
    ),
  );
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Legend:',
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            color: mapLegendText,
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            _item(PlaceCategory.restaurant),
            _item(PlaceCategory.museum),
            _item(PlaceCategory.other),
          ],
        ),
        const SizedBox(height: 6),
        Row(children: [_item(PlaceCategory.church), _item(PlaceCategory.mall)]),
      ],
    );
  }
}

class PlaceFilterDropdown extends StatelessWidget {
  const PlaceFilterDropdown({
    super.key,
    required this.value,
    required this.onChanged,
  });

  /// null = all places.
  final PlaceCategory? value;
  final ValueChanged<PlaceCategory?> onChanged;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(
      color: Colors.white,
      fontSize: 11,
      fontWeight: FontWeight.w800,
    );
    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: mapDropdownBg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<PlaceCategory?>(
          value: value,
          isDense: true,
          hint: const Text('Select Place', style: style),
          icon: const Icon(Icons.keyboard_arrow_down, color: Colors.white),
          dropdownColor: mapMenuBg,
          borderRadius: BorderRadius.circular(8),
          style: style,
          selectedItemBuilder: (_) => [
            const Text('All places', style: style),
            for (final c in PlaceCategory.values) Text(c.label, style: style),
          ],
          items: [
            const DropdownMenuItem<PlaceCategory?>(
              value: null,
              child: Text('All places'),
            ),
            for (final c in PlaceCategory.values)
              DropdownMenuItem<PlaceCategory?>(value: c, child: Text(c.label)),
          ],
          onChanged: onChanged,
        ),
      ),
    );
  }
}

Marker placeMarker(Place p, VoidCallback onTap) => Marker(
  point: p.position,
  width: 44,
  height: 48,
  alignment: Alignment.topCenter, // pin tip sits on the coordinate
  child: GestureDetector(
    onTap: onTap,
    child: Icon(Icons.location_on_outlined, size: 44, color: p.category.color),
  ),
);

void showPlaceDetailsSheet(
  BuildContext context,
  Place p, {
  required VoidCallback onDirections,
}) {
  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) {
      final media = MediaQuery.of(sheetContext);
      const placeholder = ColoredBox(color: Color(0xFFEEEEEE));
      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: media.size.height * 0.8),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + media.padding.bottom),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (p.imageUrl != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: CachedNetworkImage(
                      imageUrl: p.imageUrl!,
                      fit: BoxFit.cover,
                      placeholder: (_, __) => placeholder,
                      errorWidget: (_, __, ___) => const ColoredBox(
                        color: Color(0xFFEEEEEE),
                        child: Center(
                          child: Icon(Icons.image_not_supported_outlined),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              Row(
                children: [
                  Icon(Icons.location_on, size: 18, color: p.category.color),
                  const SizedBox(width: 4),
                  Text(
                    p.category.label,
                    style: const TextStyle(color: mapLegendText),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                p.name,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (p.description.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(p.description, style: const TextStyle(height: 1.4)),
              ],
              if (p.history.isNotEmpty) ...[
                const SizedBox(height: 14),
                const Text(
                  'History',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: mapTitle,
                  ),
                ),
                const SizedBox(height: 4),
                Text(p.history, style: const TextStyle(height: 1.4)),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: mapRouteBlue,
                      ),
                      onPressed: () {
                        Navigator.pop(sheetContext);
                        onDirections();
                      },
                      icon: const Icon(Icons.directions),
                      label: const Text('Directions'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        Navigator.pop(sheetContext);
                        if (p.fromDining) {
                          context.go(
                            AppRoutes.restaurant(p.slug),
                          ); // S11 (Dining tab)
                        } else {
                          context.push(AppRoutes.landmark(p.slug)); // S15
                        } // S15
                      },
                      child: const Text('Full details'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Recenter + start/stop route recording buttons.
class MapOverlayControls extends StatelessWidget {
  const MapOverlayControls({
    super.key,
    required this.tracking,
    required this.onRecenter,
    required this.onToggleRecording,
  });
  final bool tracking;
  final VoidCallback onRecenter;
  final VoidCallback onToggleRecording;
  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FloatingActionButton.small(
          heroTag: 'recenter',
          backgroundColor: Colors.white,
          onPressed: onRecenter,
          child: const Icon(Icons.my_location, color: mapMagenta),
        ),
        const SizedBox(height: 8),
        FloatingActionButton.small(
          heroTag: 'record',
          backgroundColor: tracking ? mapMagenta : Colors.white,
          onPressed: onToggleRecording,
          child: Icon(
            tracking ? Icons.stop : Icons.fiber_manual_record,
            color: tracking ? Colors.white : mapMagenta,
          ),
        ),
      ],
    );
  }
}

class OfflineDownloadBanner extends StatelessWidget {
  const OfflineDownloadBanner({super.key, required this.service});
  final OfflineMapService service;
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<double?>(
      valueListenable: service.progress,
      builder: (_, v, __) {
        if (v == null) return const SizedBox.shrink();
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Saving Iloilo map for offline use… ${v.toStringAsFixed(0)}%',
                  style: const TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 6),
                LinearProgressIndicator(value: v / 100, color: mapMagenta),
              ],
            ),
          ),
        );
      },
    );
  }
}

class RouteInfoCard extends StatelessWidget {
  const RouteInfoCard({
    super.key,
    required this.navigator,
    required this.onClose,
    required this.onOpenExternal,
  });

  final RouteNavigator navigator;
  final VoidCallback onClose;
  final VoidCallback onOpenExternal;

  static String _duration(double seconds) {
    final mins = (seconds / 60).round();
    if (mins < 1) return '< 1 min';
    if (mins >= 60) return '${mins ~/ 60} h ${mins % 60} min';
    return '$mins min';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: navigator,
      builder: (context, _) {
        final n = navigator;
        if (!n.active) return const SizedBox.shrink();

        final String status;
        if (n.waitingForLocation) {
          status = 'Waiting for your location…';
        } else if (n.meters == null) {
          status = 'Finding the best route…';
        } else {
          final how = n.mode == TravelMode.walk ? 'walking' : 'driving';
          status =
              '${formatDistance(n.meters!)} • ${_duration(n.seconds ?? 0)} $how';
        }

        return Card(
          elevation: 6,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        n.targetName ?? 'Destination',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: onClose,
                      icon: const Icon(Icons.close, size: 20),
                      tooltip: 'Stop directions',
                    ),
                  ],
                ),
                Text(
                  status,
                  style: const TextStyle(
                    color: mapRouteBlue,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                if (n.estimated)
                  const Padding(
                    padding: EdgeInsets.only(top: 2),
                    child: Text(
                      'Offline: straight-line estimate, not road directions.',
                      style: TextStyle(fontSize: 10, color: Colors.grey),
                    ),
                  ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SegmentedButton<TravelMode>(
                      showSelectedIcon: false,
                      style: const ButtonStyle(
                        visualDensity: VisualDensity.compact,
                      ),
                      segments: const [
                        ButtonSegment(
                          value: TravelMode.drive,
                          icon: Icon(Icons.directions_car, size: 16),
                          label: Text('Drive'),
                        ),
                        ButtonSegment(
                          value: TravelMode.walk,
                          icon: Icon(Icons.directions_walk, size: 16),
                          label: Text('Walk'),
                        ),
                      ],
                      selected: {n.mode},
                      onSelectionChanged: (s) => n.setMode(s.first),
                    ),
                    TextButton.icon(
                      onPressed: onOpenExternal,
                      icon: const Icon(Icons.open_in_new, size: 16),
                      label: const Text('Google Maps'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

const double kBubbleWidth = 240;
const double kBubbleHeight = 160;
const double kPinHeight = 48;

Marker placeBubbleMarker(
  Place p, {
  required VoidCallback onDirections,
  required VoidCallback onDetails,
}) {
  const bg = Color(0xFFEBD6E6);
  return Marker(
    point: p.position,
    width: kBubbleWidth,
    height: kBubbleHeight + kPinHeight,
    alignment: Alignment.topCenter,
    child: Column(
      children: [
        SizedBox(
          height: kBubbleHeight - 10,
          child: GestureDetector(
            onTap: () {},
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(12),
                boxShadow: const [
                  BoxShadow(color: Colors.black26, blurRadius: 6),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.location_on_outlined,
                        size: 14,
                        color: p.category.color,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        p.category.label,
                        style: const TextStyle(
                          fontSize: 9,
                          color: mapLegendText,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    p.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Expanded(
                    child: Text(
                      p.description,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 10, height: 1.3),
                    ),
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 28,
                    child: Row(
                      children: [
                        Expanded(
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: mapTitle,
                              padding: EdgeInsets.zero,
                              textStyle: const TextStyle(fontSize: 10),
                              shape: const StadiumBorder(),
                            ),
                            onPressed: onDirections,
                            child: const Text('Directions'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: mapTitle,
                              side: const BorderSide(color: mapTitle),
                              padding: EdgeInsets.zero,
                              textStyle: const TextStyle(fontSize: 10),
                              shape: const StadiumBorder(),
                            ),
                            onPressed: onDetails,
                            child: const Text('Full details'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        CustomPaint(size: const Size(18, 10), painter: _BubbleTail(bg)),
        const SizedBox(height: kPinHeight),
      ],
    ),
  );
}

class _BubbleTail extends CustomPainter {
  const _BubbleTail(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size s) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(s.width, 0)
      ..lineTo(s.width / 2, s.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_BubbleTail old) => old.color != color;
}
