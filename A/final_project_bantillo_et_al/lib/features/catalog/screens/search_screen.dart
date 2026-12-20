// Search screen, opened by tapping the Browse search bar.
//
// Figma "after clicking search bar" (empty field): a back arrow, the search
// field with a red border and a red search button, "Recent Searches" chips
// (kept on the device) and a "Search suggestions" grid of items.
// Figma "for searching" (while typing): a list of suggestions taken from
// item names and types that contain the text.
// Submitting (keyboard, red button, a chip or a suggestion) saves the text
// to Recent Searches and opens the results (/browse/search/results?q=).
//
// OWNER: Member 1.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:orange150_rental/core/router/route_names.dart';
import 'package:orange150_rental/core/theme/customer_colors.dart';
import 'package:orange150_rental/features/routes/catalog_routes.dart';
import 'package:orange150_rental/features/catalog/models/item_filter.dart';
import 'package:orange150_rental/features/catalog/services/catalog_service.dart';
import 'package:orange150_rental/features/catalog/services/recent_searches.dart';
import 'package:orange150_rental/shared/models/item.dart';

/// The search input screen.
class SearchScreen extends StatefulWidget {
  /// Creates the screen, optionally with [initialQuery] in the field.
  const SearchScreen({super.key, this.initialQuery = ''});

  /// Text placed in the field when the screen opens.
  final String initialQuery;

  /// Up to this many suggestion rows while typing.
  static const int maxSuggestions = 8;

  /// Suggestions for [text]: distinct item names, then type labels, that
  /// contain it (case-insensitive). Empty for blank text.
  static List<String> suggestionsFor(String text, List<Item> items) {
    final q = text.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final seen = <String>{};
    final out = <String>[];
    void add(String s) {
      if (s.toLowerCase().contains(q) && seen.add(s.toLowerCase())) out.add(s);
    }

    for (final item in items) {
      add(item.name);
    }
    for (final type in ItemType.tabs) {
      add(type.tabLabel);
    }
    return out.take(maxSuggestions).toList();
  }

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

/// State for [SearchScreen]: the search text and suggestions.
class _SearchScreenState extends State<SearchScreen> {
  late final TextEditingController _text = TextEditingController(
    text: widget.initialQuery,
  );
  final CatalogService _service = CatalogService();

  List<String> _recent = const [];
  List<Item> _items = const [];

  @override
  void initState() {
    super.initState();
    RecentSearches.load().then((list) {
      if (mounted) setState(() => _recent = list);
    }, onError: (_) {});
    // Items for the suggestion grid and the typing suggestions.
    _service.searchItems(const ItemFilter()).then((items) {
      if (mounted) setState(() => _items = items);
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  /// Saves [query] and opens its results.
  Future<void> _submit(String query) async {
    final q = query.trim();
    if (q.isEmpty) return;
    _text.text = q;
    final router = GoRouter.of(context);
    try {
      final list = await RecentSearches.add(q);
      if (mounted) setState(() => _recent = list);
    } catch (_) {
      // Not saving a recent search never blocks the search itself.
    }
    router.push(CatalogPaths.results(q));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 14, 8),
              child: Row(
                children: [
                  const BackButton(),
                  Expanded(
                    child: SearchInputBox(
                      controller: _text,
                      autofocus: widget.initialQuery.isEmpty,
                      onChanged: (_) => setState(() {}),
                      onSubmitted: _submit,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(child: _text.text.trim().isEmpty ? _idle() : _typing()),
          ],
        ),
      ),
    );
  }

  /// Recent searches and the suggestion grid (empty field).
  Widget _idle() {
    final grid = _items.take(9).toList();
    return ListView(
      children: [
        if (_recent.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(18, 4, 18, 8),
            child: Text(
              'Recent Searches',
              // Darker than the design's #8FAAA7 so it passes WCAG AA.
              style: TextStyle(color: Color(0xFF5E7573), fontSize: 12),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(15, 0, 15, 16),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final q in _recent)
                  ActionChip(
                    label: Text(q),
                    onPressed: () => _submit(q),
                    backgroundColor: const Color(0x4AA59E9F),
                    side: BorderSide.none,
                    labelStyle: const TextStyle(
                      color: Colors.black,
                      fontSize: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
              ],
            ),
          ),
        ],
        const ColoredBox(
          color: CustomerColors.page,
          child: SizedBox(height: 9, width: double.infinity),
        ),
        if (grid.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 10, 20, 10),
            child: Text(
              'Search suggestions',
              style: TextStyle(
                color: Colors.black,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 6,
              mainAxisSpacing: 10,
              childAspectRatio: 118 / 140,
            ),
            itemCount: grid.length,
            itemBuilder: (context, i) => _SuggestionCard(item: grid[i]),
          ),
        ],
      ],
    );
  }

  /// Suggestion rows while typing.
  Widget _typing() {
    final rows = SearchScreen.suggestionsFor(_text.text, _items);
    return ListView(
      children: [
        const Divider(height: 1, color: Color(0xFFD9D9D9)),
        for (final s in rows) ...[
          ListTile(
            dense: true,
            title: Text(
              s,
              style: const TextStyle(color: Colors.black, fontSize: 14),
            ),
            onTap: () => _submit(s),
          ),
          const Divider(height: 1, color: Color(0xFFD9D9D9)),
        ],
        // Always offer the exact text too.
        ListTile(
          dense: true,
          leading: const Icon(Icons.search, size: 20),
          title: Text(
            'Search for "${_text.text.trim()}"',
            style: const TextStyle(color: Colors.black, fontSize: 14),
          ),
          onTap: () => _submit(_text.text),
        ),
      ],
    );
  }
}

/// White search box with the red border and the red search button.
class SearchInputBox extends StatelessWidget {
  /// Creates the box.
  const SearchInputBox({
    super.key,
    required this.controller,
    required this.onSubmitted,
    this.onChanged,
    this.autofocus = false,
  });

  /// The field text.
  final TextEditingController controller;

  /// Keyboard search or the red button.
  final ValueChanged<String> onSubmitted;

  /// Every change of the text.
  final ValueChanged<String>? onChanged;

  /// Opens the keyboard at once.
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    const red = Color(0xFFC10303);
    return Container(
      height: 44,
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: red),
        borderRadius: BorderRadius.circular(7),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A000000),
            blurRadius: 3,
            offset: Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              label: 'Search gowns and suits',
              textField: true,
              child: TextField(
                controller: controller,
                autofocus: autofocus,
                textInputAction: TextInputAction.search,
                onChanged: onChanged,
                onSubmitted: onSubmitted,
                style: const TextStyle(fontSize: 14, color: Colors.black),
                decoration: const InputDecoration(
                  hintText: 'Search items…',
                  hintStyle: TextStyle(color: Color(0xFF5E7573), fontSize: 14),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                  contentPadding: EdgeInsets.symmetric(horizontal: 16),
                ),
              ),
            ),
          ),
          Material(
            color: CustomerColors.brand,
            child: InkWell(
              onTap: () => onSubmitted(controller.text),
              child: const SizedBox(
                width: 50,
                height: double.infinity,
                child: Icon(
                  Icons.search,
                  color: Colors.white,
                  semanticLabel: 'Search',
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A small card in the "Search suggestions" grid (photo and name).
class _SuggestionCard extends StatelessWidget {
  const _SuggestionCard({required this.item});

  final Item item;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFFE8E3E4), width: 0.8),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.pushNamed(
          RouteNames.itemDetails,
          pathParameters: {'itemId': item.id},
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: item.photoUrls.isEmpty
                  ? const ColoredBox(
                      color: Color(0xFFEEEEEE),
                      child: Icon(Icons.checkroom),
                    )
                  : Image.network(
                      item.photoUrls.first,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const ColoredBox(
                        color: Color(0xFFEEEEEE),
                        child: Icon(Icons.checkroom),
                      ),
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
              child: Text(
                item.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF191718),
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
