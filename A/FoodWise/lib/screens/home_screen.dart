import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';

import '../widgets/foodwise_icons.dart';

import '../utils/app_feedback.dart';
import '../widgets/feedback_banner.dart';
import '../foodwise_theme.dart';
import '../models/food.dart';
import '../models/discovery_filter.dart';
import '../widgets/discovery_filter_sheet.dart';
import '../widgets/provider_meals.dart';
import 'meal_planner_screen.dart';
import '../services/student_food_controller.dart';
import '../widgets/food_browse_widgets.dart';
import '../models/food_category.dart';
import '../services/sanity_category_service.dart';

class HomeScreen extends StatefulWidget {
  final StudentFoodController controller;
  final Future<Map<String, dynamic>?> profileFuture;
  const HomeScreen({
    super.key,
    required this.controller,
    required this.profileFuture,
  });
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _search = TextEditingController();
  String? _category;
  String _query = '';
  double? _maxPrice;
  bool _savedOnly = false;
  MealSort _sort = MealSort.name;
  bool _byProvider = true;
  bool _availableOnly = false;
  late Future<List<FoodCategory>> _categoriesFuture;

  @override
  void initState() {
    super.initState();
    _categoriesFuture = SanityCategoryService.fetchCategories();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _refreshCatalog() async {
    final categories = SanityCategoryService.fetchCategories();
    setState(() => _categoriesFuture = categories);
    await Future.wait([
      widget.controller.refresh(),
      // The FutureBuilder presents category failures with a retry action.
      categories.then<void>((_) {}, onError: (Object _, StackTrace _) {}),
    ]);
  }

  void _clearFilters() {
    _search.clear();
    setState(() {
      _category = null;
      _query = '';
      _maxPrice = null;
      _savedOnly = false;
      _sort = MealSort.name;
      _availableOnly = false;
    });
  }

  DiscoveryFilter get _filters => DiscoveryFilter(
    maxPrice: _maxPrice,
    category: _category,
    availableOnly: _availableOnly,
    savedOnly: _savedOnly,
    sort: _sort,
  );

  Future<void> _showFilters(List<Food> foods) async {
    List<FoodCategory> categories;
    try {
      categories = await _categoriesFuture;
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not load categories. Refresh and try again.'),
        ),
      );
      return;
    }
    if (!mounted) return;
    final result = await showModalBottomSheet<DiscoveryFilter>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      constraints: const BoxConstraints(maxWidth: 640),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => DiscoveryFilterSheet(
        initial: _filters,
        foods: foods,
        categoryNames: categories.map((category) => category.name).toList(),
        query: _query,
        savedIds: foods
            .where(widget.controller.isFavorite)
            .map((f) => f.documentId)
            .toSet(),
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      _maxPrice = result.maxPrice;
      _category = result.category;
      _availableOnly = result.availableOnly;
      _savedOnly = result.savedOnly;
      _sort = result.sort;
    });
  }

  @override
  Widget build(BuildContext context) => FoodWisePage(
    child: ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) => FutureBuilder<List<Food>>(
        future: widget.controller.foodFuture,
        builder: (context, snapshot) {
          final foods = snapshot.data ?? <Food>[];
          final categories =
              foods
                  .map((f) => f.categoryName)
                  .where((c) => c.trim().isNotEmpty)
                  .toSet()
                  .toList()
                ..sort();
          final active = _category;
          final filtered = _filters.apply(
            foods,
            query: _query,
            savedIds: foods
                .where(widget.controller.isFavorite)
                .map((f) => f.documentId)
                .toSet(),
          );
          final budgetPicks =
              foods.where((f) => f.isAvailable && f.price <= 100).toList()
                ..sort((a, b) => a.price.compareTo(b.price));
          final browsing =
              _query.trim().isEmpty &&
              active == null &&
              _maxPrice == null &&
              !_savedOnly &&
              !_availableOnly;
          return RefreshIndicator(
            color: FoodWiseColors.orange,
            onRefresh: _refreshCatalog,
            child: ListView(
              key: const PageStorageKey('foodwise-home'),
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFFFE5CF), Color(0xFFFFF4E9)],
                    ),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _WelcomeBanner(profileFuture: widget.profileFuture),
                      const SizedBox(height: 18),
                      FoodSearchField(
                        controller: _search,
                        hint: 'Meals, cuisines, or food providers',
                        onChanged: (value) => setState(() => _query = value),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ActionChip(
                      avatar: const Icon(FoodWiseIcons.filter, size: 18),
                      label: Text(
                        _filters.count == 0
                            ? 'Filters'
                            : 'Filters (${_filters.count})',
                      ),
                      onPressed: () => _showFilters(foods),
                    ),
                    PopupMenuButton<MealSort>(
                      tooltip: 'Sort meals',
                      initialValue: _sort,
                      onSelected: (value) => setState(() => _sort = value),
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: MealSort.name,
                          child: Text('Name: A to Z'),
                        ),
                        PopupMenuItem(
                          value: MealSort.priceLow,
                          child: Text('Price: low to high'),
                        ),
                        PopupMenuItem(
                          value: MealSort.priceHigh,
                          child: Text('Price: high to low'),
                        ),
                      ],
                      child: Chip(
                        avatar: const Icon(FoodWiseIcons.sort, size: 18),
                        label: Text(switch (_sort) {
                          MealSort.name => 'Sort: A–Z',
                          MealSort.priceLow => 'Price: low first',
                          MealSort.priceHigh => 'Price: high first',
                        }),
                      ),
                    ),
                    FilterChip(
                      label: Text(
                        _maxPrice == null
                            ? '₱100 or less'
                            : 'Up to ₱${_maxPrice!.toInt()}',
                      ),
                      avatar: const Icon(Icons.payments_outlined, size: 18),
                      selected: _maxPrice != null,
                      onSelected: (value) =>
                          setState(() => _maxPrice = value ? 100 : null),
                    ),
                    FilterChip(
                      label: const Text('Available now'),
                      avatar: const Icon(Icons.check_circle_outline, size: 18),
                      selected: _availableOnly,
                      onSelected: (value) =>
                          setState(() => _availableOnly = value),
                    ),
                    if (!browsing || _sort != MealSort.name)
                      TextButton(
                        onPressed: _clearFilters,
                        child: const Text('Reset'),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                if (widget.controller.favoritesFailed)
                  FeedbackBanner(
                    feedback: const FeedbackData(
                      title: 'Favorites could not sync',
                      message: 'You can still browse meals. Retry to restore your saved meals.',
                      type: FeedbackType.warning,
                      actionLabel: 'Retry',
                    ),
                    onAction: widget.controller.loadFavorites,
                  ),
                if (snapshot.connectionState == ConnectionState.waiting) ...[
                  const LinearProgressIndicator(color: FoodWiseColors.orange),
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: Text('Loading meals…')),
                  ),
                ] else if (snapshot.hasError) ...[
                  FeedbackBanner(
                    feedback: FeedbackData(
                      title: 'Meals could not load',
                      message: AppFeedback.fromError(
                        snapshot.error!,
                        fallback: 'Check your connection and try again.',
                      ).message,
                      type: FeedbackType.error,
                      actionLabel: 'Try again',
                    ),
                    onAction: _refreshCatalog,
                  ),
                ] else if (foods.isEmpty) ...[
                  BrowseState(
                    icon: Icons.restaurant_rounded,
                    title: 'No meals available yet',
                    message: 'Check back later for new campus meals.',
                    actionLabel: 'Refresh',
                    onAction: widget.controller.refresh,
                  ),
                ] else ...[
                  const Text(
                    'What sounds good?',
                    style: TextStyle(
                      fontSize: 19,
                      color: FoodWiseColors.charcoal,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  FutureBuilder<List<FoodCategory>>(
                    future: _categoriesFuture,
                    builder: (context, categorySnapshot) {
                      final sanityCategories =
                          categorySnapshot.data ?? const <FoodCategory>[];
                      final visibleCategories = categorySnapshot.hasData
                          ? sanityCategories.map((c) => c.name).toSet().toList()
                          : categories;
                      if (categorySnapshot.hasError) {
                        return TextButton.icon(
                          onPressed: () => setState(() {
                            _categoriesFuture =
                                SanityCategoryService.fetchCategories();
                          }),
                          icon: const Icon(Icons.refresh),
                          label: const Text('Could not load categories. Retry'),
                        );
                      }

                      return ScrollConfiguration(
                        behavior: ScrollConfiguration.of(context).copyWith(
                          dragDevices: {
                            ...ScrollConfiguration.of(context).dragDevices,
                            PointerDeviceKind.mouse,
                          },
                        ),
                        child: SingleChildScrollView(
                        key: const PageStorageKey('home-category-strip'),
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                          _categoryTile(
                            'All meals',
                            active == null,
                            () => setState(() => _category = null),
                          ),
                          for (final category in visibleCategories)
                            _categoryTile(
                              category,
                              active == category,
                              () => setState(() => _category = category),
                              imageUrl: _categoryImageUrl(
                                sanityCategories,
                                category,
                              ),
                            ),
                          ],
                        ),
                        ),
                      );
                    },
                  ),
                  if (browsing) ...[
                    const SizedBox(height: 24),
                    _plannerBanner(),
                    if (budgetPicks.isNotEmpty) ...[
                      const SizedBox(height: 24),
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Good food, small budget',
                              style: FoodWiseTypography.sectionTitle,
                            ),
                          ),
                          TextButton(
                            onPressed: () => setState(() => _maxPrice = 100),
                            child: const Text('See all'),
                          ),
                        ],
                      ),
                      const Text(
                        'Available meals for ₱100 or less',
                        style: FoodWiseTypography.caption,
                      ),
                      const SizedBox(height: 12),
                      
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final scale =
                              MediaQuery.textScalerOf(context).scale(14) / 14;

                          return ScrollConfiguration(
                            behavior: ScrollConfiguration.of(context).copyWith(
                              dragDevices: {
                                ...ScrollConfiguration.of(context).dragDevices,
                                PointerDeviceKind.mouse,
                              },
                            ),
                            child: SizedBox(
                              height: 300 + (scale > 1 ? (scale - 1) * 150 : 0),
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: budgetPicks.take(8).length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(width: 12),
                                itemBuilder: (context, index) => SizedBox(
                                  width: constraints.maxWidth < 280
                                      ? constraints.maxWidth
                                      : 248,
                                  child: FoodCard(
                                    food: budgetPicks[index],
                                    controller: widget.controller,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                  const SizedBox(height: 22),
                  const Text(
                    'Explore your campus',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: FoodWiseColors.charcoal,
                    ),
                  ),
                  Text(
                    '${filtered.length} ${filtered.length == 1 ? 'meal' : 'meals'} found',
                    style: const TextStyle(color: FoodWiseColors.muted),
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(
                          value: true,
                          icon: Icon(FoodWiseIcons.provider),
                          label: Text('Providers'),
                        ),
                        ButtonSegment(
                          value: false,
                          icon: Icon(Icons.grid_view_rounded),
                          label: Text('Meals'),
                        ),
                      ],
                      selected: {_byProvider},
                      onSelectionChanged: (value) =>
                          setState(() => _byProvider = value.single),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (filtered.isEmpty)
                    BrowseState(
                      icon: Icons.search_off_rounded,
                      title: 'No matching meals',
                      message: 'Try another search or category.',
                      actionLabel: 'Clear filters',
                      onAction: _clearFilters,
                    )
                  else if (_byProvider)
                    ProviderMeals(
                      foods: filtered,
                      controller: widget.controller,
                    )
                  else
                    FoodGrid(foods: filtered, controller: widget.controller),
                ],
              ],
            ),
          );
        },
      ),
    ),
  );

  String? _categoryImageUrl(
    List<FoodCategory> sanityCategories,
    String categoryName,
  ) {
    final target = categoryName.trim().toLowerCase();

    for (final category in sanityCategories) {
      if (category.name.trim().toLowerCase() == target) {
        final url = category.imageUrl?.trim();
        if (url != null && url.isNotEmpty) return url;
      }
    }

    return null;
  }

  IconData _categoryIcon(String category) => FoodWiseIcons.category(category);

  Widget _categoryTile(
    String label,
    bool selected,
    VoidCallback select, {
    String? imageUrl,
  }) => Padding(
    padding: const EdgeInsets.only(right: 12),
    child: SizedBox(
      width: 96,
      child: Semantics(
        selected: selected,
        button: true,
        child: Material(
          color: selected ? FoodWiseColors.lightOrange : Colors.white,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            onTap: select,
            borderRadius: BorderRadius.circular(18),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
              child: Column(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: FoodWiseColors.paleOrange,
                      border: Border.all(
                        color: selected
                            ? FoodWiseColors.deepOrange
                            : FoodWiseColors.border,
                        width: selected ? 2 : 1,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: imageUrl != null
                        ? FoodImage(
                            url: imageUrl,
                            fallbackIcon: _categoryIcon(label),
                          )
                        : Icon(
                            _categoryIcon(label),
                            color: FoodWiseColors.deepOrange,
                            size: 30,
                          ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _plannerBanner() => Container(
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(
      color: FoodWiseColors.charcoal,
      borderRadius: BorderRadius.circular(22),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(
              Icons.account_balance_wallet_outlined,
              color: FoodWiseColors.orange,
            ),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Make your budget go further',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const Text(
          'Two meals. One budget. A plan that fits you.',
          style: TextStyle(color: Colors.white, height: 1.5),
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const MealPlannerScreen()),
          ),
          icon: const Icon(Icons.arrow_forward_rounded),
          label: const Text('Plan my meals'),
        ),
      ],
    ),
  );
}

class _WelcomeBanner extends StatelessWidget {
  final Future<Map<String, dynamic>?> profileFuture;
  const _WelcomeBanner({required this.profileFuture});
  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>?>(
    future: profileFuture,
    builder: (context, snapshot) {
      final name = (snapshot.data?['full_name']?.toString() ?? '').trim();
      final firstName = name.isEmpty
          ? 'there'
          : name.split(RegExp(r'\s+')).first;
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(
                  Icons.school_outlined,
                  size: 18,
                  color: FoodWiseColors.deepOrange,
                ),
                SizedBox(width: 6),
                Text(
                  'Your campus food guide',
                  style: FoodWiseTypography.caption,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text('Hungry, $firstName?', style: FoodWiseTypography.pageTitle),
            const SizedBox(height: 4),
            const Text(
              'Find your next favorite meal.',
              style: FoodWiseTypography.body,
            ),
          ],
        ),
      );
    },
  );
}