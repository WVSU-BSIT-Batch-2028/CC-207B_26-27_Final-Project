// Browse tab (the customer home), Figma "browse":
//   * no app bar: a red header holds the white search bar and the text
//     tabs All / Gowns / Dress / Suit / Kids / Adults (one chosen at a time;
//     Gowns = gowns and long gowns, Dress = dresses, Suit = suits and
//     bearer outfits)
//   * tapping the search bar opens the Search screen (/browse/search);
//     searching and the filters live there and on its results
//   * a product grid on a light grey page (2 columns on phones, 3 from
//     700 px, 4 from 1000 px), a heart on every card
//   * cards show "Few dates left" (item_busy_days, migration 0010)
//   * skeleton cards while loading; ErrorView with Retry; EmptyView;
//     pull to refresh
//
// A Favorites heart (with the saved count) sits beside the search bar.
// Favorites are also reached from Profile and the item page ("Add to
// Favorites").
//
// OWNER: Member 1.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:orange150_rental/core/router/route_names.dart';
import 'package:orange150_rental/core/theme/customer_colors.dart';
import 'package:orange150_rental/core/utils/error_messages.dart';
import 'package:orange150_rental/core/widgets/empty_view.dart';
import 'package:orange150_rental/core/widgets/error_view.dart';
import 'package:orange150_rental/features/routes/catalog_routes.dart';
import 'package:orange150_rental/features/catalog/models/catalog_rules.dart';
import 'package:orange150_rental/features/catalog/models/item_filter.dart';
import 'package:orange150_rental/features/catalog/services/catalog_service.dart';
import 'package:orange150_rental/features/catalog/widgets/category_row.dart';
import 'package:orange150_rental/features/catalog/widgets/favorites_shortcut.dart';
import 'package:orange150_rental/features/catalog/widgets/product_card.dart';
import 'package:orange150_rental/features/catalog/widgets/product_grid_skeleton.dart';
import 'package:orange150_rental/shared/models/item.dart';

/// Items plus the busy-day counts used for the tags.
class _BrowseData {
  const _BrowseData(this.items, this.busyDays);

  final List<Item> items;
  final Map<String, int> busyDays;
}

/// The Browse screen.
class BrowseScreen extends StatefulWidget {
  /// Creates the screen.
  const BrowseScreen({super.key});

  @override
  State<BrowseScreen> createState() => _BrowseScreenState();
}

/// State for [BrowseScreen]: the chosen category tab and its item load.
class _BrowseScreenState extends State<BrowseScreen> {
  final CatalogService _service = CatalogService();

  /// The chosen tab; null = All.
  BrowseCategory? _category;
  late Future<_BrowseData> _future = _load();

  /// Side padding of the page (design: 20 px).
  static const double _side = 20;

  /// Loads the items of the chosen tab and the busy counts.
  Future<_BrowseData> _load() async {
    final filter = _category?.filter ?? const ItemFilter();
    final results = await Future.wait<Object>([
      _service.searchItems(filter),
      _service.busyDays(),
    ]);
    return _BrowseData(
      results[0] as List<Item>,
      results[1] as Map<String, int>,
    );
  }

  /// Switches the category tab and reloads the items.
  void _select(BrowseCategory? category) => setState(() {
    _category = category;
    _future = _load();
  });

  /// Pull to refresh.
  Future<void> _refresh() async {
    setState(() => _future = _load());
    try {
      await _future;
    } catch (_) {
      // ErrorView shows it.
    }
  }

  /// Opens [item]'s details screen.
  void _openItem(Item item) => context.pushNamed(
    RouteNames.itemDetails,
    pathParameters: {'itemId': item.id},
  );

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: CustomerColors.page,
        body: Column(
          children: [
            ColoredBox(
              color: CustomerColors.header,
              child: SafeArea(
                bottom: false,
                child: Column(
                  children: [
                    _searchBar(),
                    CategoryRow(selected: _category, onSelected: _select),
                  ],
                ),
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _refresh,
                child: CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    FutureBuilder<_BrowseData>(
                      future: _future,
                      builder: (context, snapshot) => _resultBody(
                        snapshot,
                        snapshot.connectionState != ConnectionState.done,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The white search bar (tapping it opens the Search screen) and the
  /// Favorites heart beside it.
  Widget _searchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(17, 12, 5, 4),
      child: Row(
        children: [
          Expanded(child: _searchButton()),
          const FavoritesShortcut(color: Colors.white),
        ],
      ),
    );
  }

  /// The white search bar itself.
  Widget _searchButton() {
    return Semantics(
      button: true,
      label: 'Search gowns and suits',
      excludeSemantics: true,
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(7),
        elevation: 2,
        shadowColor: const Color(0x33000000),
        child: InkWell(
          onTap: () => context.push(CatalogPaths.search),
          borderRadius: BorderRadius.circular(7),
          child: const SizedBox(
            height: 44,
            child: Row(
              children: [
                SizedBox(width: 16),
                Icon(Icons.search, size: 20, color: Color(0xFF5E7573)),
                SizedBox(width: 12),
                Text(
                  'Search items…',
                  style: TextStyle(color: Color(0xFF5E7573), fontSize: 14),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The grid area: skeletons while loading, then error, empty or items.
  Widget _resultBody(AsyncSnapshot<_BrowseData> snapshot, bool loading) {
    if (loading) {
      return const SliverPadding(
        padding: EdgeInsets.fromLTRB(_side, 20, _side, 24),
        sliver: ProductGridSkeleton(),
      );
    }
    if (snapshot.hasError) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: ErrorView(
          message: friendlyErrorMessage(
            snapshot.error!,
            fallback: 'Unable to load items. Please try again.',
          ),
          onRetry: _refresh,
        ),
      );
    }
    final data = snapshot.requireData;
    if (data.items.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: EmptyView(
          icon: Icons.search_off,
          message: _category == null
              ? 'No gowns or suits are available right now.'
              : 'Nothing in ${_category!.label} right now.',
          actionLabel: _category == null ? null : 'Show all',
          onAction: _category == null ? null : () => _select(null),
        ),
      );
    }
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(_side, 20, _side, 24),
      // SliverLayoutBuilder gives the grid width for the column count.
      sliver: SliverLayoutBuilder(
        builder: (context, constraints) => SliverGrid.builder(
          gridDelegate: productGridDelegate(constraints.crossAxisExtent),
          itemCount: data.items.length,
          itemBuilder: (context, index) {
            final item = data.items[index];
            return ProductCard(
              item: item,
              onTap: () => _openItem(item),
              tag: AvailabilityRules.tagFor(
                searchedByDate: false,
                busyDays: data.busyDays[item.id] ?? 0,
              ),
            );
          },
        ),
      ),
    );
  }
}
