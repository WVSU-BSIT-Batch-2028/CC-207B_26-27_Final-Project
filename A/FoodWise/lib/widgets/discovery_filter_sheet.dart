import 'package:flutter/material.dart';

import 'foodwise_icons.dart';

import '../foodwise_theme.dart';
import '../models/discovery_filter.dart';
import '../models/food.dart';
import '../screens/dietary_settings_screen.dart';

class DiscoveryFilterSheet extends StatefulWidget {
  const DiscoveryFilterSheet({
    super.key,
    required this.initial,
    required this.foods,
    required this.savedIds,
    required this.query,
    this.categoryNames,
  });
  final DiscoveryFilter initial;
  final List<Food> foods;
  final Set<String> savedIds;
  final String query;
  final List<String>? categoryNames;
  @override
  State<DiscoveryFilterSheet> createState() => _DiscoveryFilterSheetState();
}

class _DiscoveryFilterSheetState extends State<DiscoveryFilterSheet> {
  late double? _price = widget.initial.maxPrice;
  late String? _category = widget.initial.category;
  late bool _available = widget.initial.availableOnly;
  late bool _saved = widget.initial.savedOnly;
  late MealSort _sort = widget.initial.sort;
  DiscoveryFilter get _value => DiscoveryFilter(
    maxPrice: _price,
    category: _category,
    availableOnly: _available,
    savedOnly: _saved,
    sort: _sort,
  );
  @override
  Widget build(BuildContext context) {
    final categories =
        (widget.categoryNames ??
                widget.foods.map((f) => f.categoryName).toList())
            .where((c) => c.trim().isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    final count = _value
        .apply(widget.foods, query: widget.query, savedIds: widget.savedIds)
        .length;
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .88,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 8, 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Make it your own',
                      style: FoodWiseTypography.sectionTitle,
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      _price = null;
                      _category = null;
                      _available = false;
                      _saved = false;
                      _sort = MealSort.name;
                    }),
                    child: const Text('Reset'),
                  ),
                  IconButton(
                    tooltip: 'Close filters',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  const Text('Sort by', style: FoodWiseTypography.sectionTitle),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<MealSort>(
                    key: ValueKey(_sort),
                    initialValue: _sort,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Meal order'),
                    items: const [
                      DropdownMenuItem(
                        value: MealSort.name,
                        child: Text('Name: A to Z'),
                      ),
                      DropdownMenuItem(
                        value: MealSort.priceLow,
                        child: Text('Price: low to high'),
                      ),
                      DropdownMenuItem(
                        value: MealSort.priceHigh,
                        child: Text('Price: high to low'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _sort = v);
                    },
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    'Price per meal',
                    style: FoodWiseTypography.sectionTitle,
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final price in <double?>[null, 50, 100, 150, 200])
                        ChoiceChip(
                          label: Text(
                            price == null
                                ? 'Any price'
                                : 'Up to ₱${price.toInt()}',
                          ),
                          selected: _price == price,
                          onSelected: (_) => setState(() => _price = price),
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Available listings only'),
                    value: _available,
                    onChanged: (v) => setState(() => _available = v),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('My saved meals'),
                    value: _saved,
                    onChanged: (v) => setState(() => _saved = v),
                  ),
                  const Divider(height: 32),
                  const Text(
                    'Food categories',
                    style: FoodWiseTypography.sectionTitle,
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('All categories'),
                        selected: _category == null,
                        onSelected: (_) => setState(() => _category = null),
                      ),
                      for (final category in categories)
                        ChoiceChip(
                          label: Text(category),
                          selected: _category == category,
                          onSelected: (_) =>
                              setState(() => _category = category),
                        ),
                    ],
                  ),
                  const Divider(height: 32),
                  const Text(
                    'Dietary preferences',
                    style: FoodWiseTypography.sectionTitle,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Browse all listings here. Your saved dietary settings guide AI recommendations and meal planning.',
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const DietarySettingsScreen(),
                        ),
                      ),
                      icon: const Icon(FoodWiseIcons.filter),
                      label: const Text('Manage dietary preferences'),
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: FoodWiseColors.border)),
              ),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(context, _value),
                  child: Text('Show $count ${count == 1 ? 'meal' : 'meals'}'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
