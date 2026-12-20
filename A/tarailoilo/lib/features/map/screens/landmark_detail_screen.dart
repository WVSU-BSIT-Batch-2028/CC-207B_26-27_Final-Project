import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/routes.dart';
import '../../../app/theme.dart';
import '../../../data/content.dart';
import '../../../data/content_repository.dart';
import '../../../data/iloilo_places.dart';
import '../../../data/places_repository.dart';
import '../../../widgets/components.dart' show Reveal;
import '../../../widgets/detail_parts.dart';
import '../../../widgets/element_design.dart' show GlassButton, GlassColor;
import '../../../widgets/favorite_button.dart';
import '../../../widgets/icons.dart';

/// Landmark page in the full TARA ILOILO design: pink header (back, TARA ILOILO, name,
/// Locate in Maps), main photo with the Add to Favorites heart, history, and Keep discovering.
/// Data comes from the same repositories as before; nothing about loading or offline changed.
class LandmarkDetailScreen extends StatefulWidget {
  const LandmarkDetailScreen({super.key, required this.landmarkId});

  final String landmarkId;

  @override
  State<LandmarkDetailScreen> createState() => _LandmarkDetailScreenState();
}

class _LandmarkDetailScreenState extends State<LandmarkDetailScreen> {
  final _places = PlacesRepository.instance;
  final _content = ContentRepository.instance;
  final _scroll = ScrollController();

  late final Future<void> _load = _places.loadCached().then((_) {
    if (_places.bySlug(widget.landmarkId) == null) _places.refresh();
  });

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _back() => context.canPop() ? context.pop() : context.go(AppRoutes.map);

  /// Other landmarks, the ones in the same category first.
  List<ContentItem> _related(ContentItem item) {
    final others = [
      for (final l in _content.landmarks)
        if (l.id != item.id) l,
    ];
    return [
      ...others.where((l) => l.category == item.category),
      ...others.where((l) => l.category != item.category),
    ].take(3).toList();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _load,
      builder: (context, _) => ListenableBuilder(
        listenable: _content, // also rebuilds when the places list changes
        builder: (context, __) {
          final place = _places.bySlug(widget.landmarkId);
          ContentItem? item;
          for (final l in _content.landmarks) {
            if (l.id == widget.landmarkId) {
              item = l;
              break;
            }
          }
          if (place == null || item == null) {
            return _Missing(loading: _places.syncing, onBack: _back);
          }
          return _page(context, place, item);
        },
      ),
    );
  }

  Widget _page(BuildContext context, Place place, ContentItem item) {
    // The description is shown when there is no history text yet.
    final paragraphs = item.history.isNotEmpty
        ? item.history
        : (item.short.isNotEmpty ? [item.short] : const <String>[]);
    final first = paragraphs.isNotEmpty ? paragraphs.first : '';
    final rest = paragraphs.length > 1 ? paragraphs.sublist(1) : const <String>[];
    final related = _related(item);

    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          Column(
            children: [
              DetailHeader(
                item: item,
                onBack: _back,
                onLocate: () => context.go(AppRoutes.mapFocus(place.slug)),
              ),
              Expanded(
                child: SingleChildScrollView(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 30),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // photo + heart badge once it is a favorite
                      Stack(
                        children: [
                          MainImage(item: item),
                          Positioned(top: 10, right: 10, child: FavoriteBadge(item: item)),
                        ],
                      ),
                      const SizedBox(height: 12),
                      FavoriteButton(item: item),
                      if (first.isNotEmpty)
                        (item.title != null && item.title!.isNotEmpty)
                            ? HistoricalDescription(title: item.title, paragraph: first)
                            : Reveal(
                                child: Padding(
                                  padding: const EdgeInsets.only(top: 22),
                                  child: Text(
                                    first,
                                    style: jost(size: 16, height: 1.75, color: AppColors.ink),
                                  ),
                                ),
                              ),
                      for (var k = 0; k < rest.length; k++)
                        PhotoSection(
                          photo: item.gallery.length > k + 1 ? item.gallery[k + 1] : null,
                          paragraph: rest[k],
                        ),
                      Padding(
                        padding: const EdgeInsets.only(top: 24),
                        child: Center(
                          child: GlassButton(
                            label: 'Directions',
                            color: GlassColor.deep,
                            fit: true,
                            leadingBuilder: (c) => Icn(Ic.route, size: 18, color: c),
                            onPressed: () => context.go(AppRoutes.mapFocus(place.slug, route: true)),
                          ),
                        ),
                      ),
                      KeepDiscovering(
                        item: item,
                        related: related,
                        onOpen: (it) => context.push(AppRoutes.forItem(it)),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Shown while the landmark is loading, or when the id doesn't exist.
class _Missing extends StatelessWidget {
  const _Missing({required this.loading, required this.onBack});
  final bool loading;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: Colors.white,
      body: Padding(
        padding: EdgeInsets.fromLTRB(16, 16 + top, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            RoundBackButton(onTap: onBack),
            Expanded(
              child: Center(
                child: loading
                    ? const CircularProgressIndicator(color: AppColors.pur)
                    : Text('Landmark not found.', style: jost(size: 15.2, color: AppColors.soft)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}