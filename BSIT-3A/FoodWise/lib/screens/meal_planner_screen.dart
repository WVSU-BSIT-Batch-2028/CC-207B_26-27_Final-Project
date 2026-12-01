import 'package:flutter/material.dart';

import '../foodwise_theme.dart';
import '../models/saved_meal_plan.dart';
import '../services/saved_plan_service.dart';
import '../widgets/meal_exclusion_panel.dart';
import '../widgets/food_browse_widgets.dart';
import 'saved_plans_screen.dart';
import '../services/meal_eligibility_service.dart';
import '../services/meal_planner_service.dart';
import '../services/meal_service.dart';

/// Plans two distinct listings under one spending budget. Input changes clear
/// the old result, so a plan never appears to match a different set of filters.
class MealPlannerScreen extends StatefulWidget {
  const MealPlannerScreen({
    super.key,
    this.loadMeals,
    this.initialPlan,
    this.savedPlanService,
  });
  final SavedPlanService? savedPlanService;
  final SavedMealPlan? initialPlan;
  final Future<List<FoodWiseMeal>> Function()? loadMeals;

  @override
  State<MealPlannerScreen> createState() => _MealPlannerScreenState();
}

class _MealPlannerScreenState extends State<MealPlannerScreen> {
  final _form = GlobalKey<FormState>();
  final _budget = TextEditingController(text: '150');
  final _request = TextEditingController();
  static const _slots = {
    'breakfast': 'Breakfast',
    'lunch': 'Lunch',
    'dinner': 'Dinner',
    'snack': 'Merienda',
  };
  String _first = 'lunch';
  String _second = 'snack';
  String? _firstCategory;
  String? _secondCategory;
  bool _requireSellerMealTimes = true;
  List<FoodWiseMeal> _meals = [];
  MealPlan? _plan;
  PlanPriority _priority = PlanPriority.lowestCost;
  Map<PlanPriority, MealPlan> _planOptions = {};
  static const _priorityLabels = {
    PlanPriority.lowestCost: 'Lowest cost',
    PlanPriority.moreVariety: 'More variety',
    PlanPriority.fewerStops: 'Fewer stops',
  };
  bool _busy = false;
  bool _saving = false;
  DateTime _planDate = DateTime.now();
  List<MealExclusion> _exclusions = [];
  bool _searched = false;
  String? _error;
  String? _notice;

  @override
  void initState() {
    super.initState();
    final saved = widget.initialPlan;
    if (saved != null) {
      _budget.text = (saved.budgetCentavos / 100).toStringAsFixed(2);
      _first = saved.meals[0].slot;
      _second = saved.meals[1].slot;
      _notice = 'Review these settings, then find a fresh combination. Saved prices are not reused.';
    }
  }

  Future<void> _savePlan() async {
    final plan = _plan;
    if (plan == null || _saving || _busy) return;
    final snapshot = SavedMealPlan.capture(plan, _planDate, _first, _second);
    setState(() => _saving = true);
    try {
      final service = widget.savedPlanService ?? SavedPlanService();
      final existing = await service.load();
      if (!mounted) return;
      var replace = false;
      if (existing.any((p) => p.day == snapshot.day)) {
        replace =
            await showDialog<bool>(
              context: context,
              builder: (context) => AlertDialog(
                title: Text('Replace plan for ${snapshot.day}?'),
                content: const Text(
                  'There is already a saved plan for this date. Replace it to avoid counting the same day twice.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Cancel'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Replace'),
                  ),
                ],
              ),
            ) ??
            false;
        if (!replace) return;
      }
      await service.save(snapshot, replace: replace);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Plan saved for ${snapshot.day} on this device.'),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not save. Check your sign-in and device storage, then retry.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _budget.dispose();
    _request.dispose();
    super.dispose();
  }

  void _invalidate() => setState(() {
    _plan = null;
    _exclusions = [];
    _searched = false;
    _notice = null;
    _error = null;
  });

  void _readRequest() {
    final text = _request.text.toLowerCase();
    final amount = FoodWiseMealService.extractBudget(text);
    const words = {
      'breakfast': r'breakfast|almusal',
      'lunch': r'lunch|tanghalian',
      'dinner': r'dinner|hapunan',
      'snack': r'snack|merienda|meryenda',
    };
    final positions = <String, int>{};
    for (final entry in words.entries) {
      final match = RegExp(r'\b(?:' + entry.value + r')\b').firstMatch(text);
      if (match != null) positions[entry.key] = match.start;
    }
    final detected = positions.keys.toList()
      ..sort((a, b) => positions[a]!.compareTo(positions[b]!));
    setState(() {
      if (amount != null) _budget.text = amount.toStringAsFixed(2);
      if (detected.isNotEmpty) _first = detected.first;
      if (detected.length > 1) _second = detected[1];
      _firstCategory = null;
      _secondCategory = null;
      _plan = null;
      _searched = false;
      _notice = 'Review the budget and meal slots below. This shortcut reads amounts and meal times only; saved dietary preferences still apply.';
    });
  }

  Future<void> _generate({int? swap}) async {
    if (_busy || _saving || !_form.currentState!.validate()) return;
    final previous = _plan;
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
      _plan = null;
      _exclusions = [];
      _planOptions = {};
    });
    try {
      // Always refresh preferences before planning or swapping. A failed read
      // blocks the operation instead of silently dropping saved restrictions.
      final report = widget.loadMeals == null
          ? await MealEligibilityService.loadReport().timeout(
              const Duration(seconds: 30),
            )
          : MealEligibilityReport(await widget.loadMeals!(), const []);
      final meals = report.meals;
      final exclusions = [...report.exclusions];
      final budget = double.parse(_budget.text.trim());
      for (final meal in meals) {
        final first = _firstCategory != null
            ? meal.category == _firstCategory
            : !_requireSellerMealTimes ||
                  MealPlannerService.fitsSlot(meal, _first);
        final second = _secondCategory != null
            ? meal.category == _secondCategory
            : !_requireSellerMealTimes ||
                  MealPlannerService.fitsSlot(meal, _second);
        if (meal.price > budget) {
          exclusions.add(
            MealExclusion(
              meal,
              'Over the combined budget of ₱${budget.toStringAsFixed(2)}.',
            ),
          );
        } else if (!first && !second) {
          exclusions.add(
            MealExclusion(
              meal,
              meal.mealType == null
                  ? 'Meal type is missing. Lunch and dinner need a listing marked as a main meal, or your explicit category choice.'
                  : 'Does not match the selected meal type, meal time, or category. Lunch and dinner default to main meals.',
            ),
          );
        }
      }
      final candidates = MealPlannerService.plan(
        eligibleMeals: meals,
        budget: double.parse(_budget.text.trim()),
        firstSlot: _first,
        secondSlot: _second,
        firstCategory: _firstCategory,
        secondCategory: _secondCategory,
        requireSellerMealTimes: _requireSellerMealTimes,
        fixedFirstId: swap == 1 ? previous?.first.id : null,
        fixedSecondId: swap == 0 ? previous?.second.id : null,
        priority: _priority,
      );
      final alternatives = candidates
          .where(
            (p) =>
                swap == null ||
                previous == null ||
                (swap == 0
                    ? p.first.id != previous.first.id
                    : p.second.id != previous.second.id),
          )
          .toList();
      final lowest = candidates.isEmpty && swap == null
          ? MealPlannerService.plan(
              eligibleMeals: meals,
              budget: 100000,
              firstSlot: _first,
              secondSlot: _second,
              firstCategory: _firstCategory,
              secondCategory: _secondCategory,
              requireSellerMealTimes: _requireSellerMealTimes,
              limit: 1,
            )
          : <MealPlan>[];
      final options = <PlanPriority, MealPlan>{};
      for (final priority in PlanPriority.values) {
        final ranked = priority == _priority
            ? candidates
            : MealPlannerService.plan(
                eligibleMeals: meals,
                budget: budget,
                firstSlot: _first,
                secondSlot: _second,
                firstCategory: _firstCategory,
                secondCategory: _secondCategory,
                requireSellerMealTimes: _requireSellerMealTimes,
                fixedFirstId: swap == 1 ? previous?.first.id : null,
                fixedSecondId: swap == 0 ? previous?.second.id : null,
                priority: priority,
              );
        final option = ranked
            .where(
              (p) =>
                  swap == null ||
                  previous == null ||
                  (swap == 0
                      ? p.first.id != previous.first.id
                      : p.second.id != previous.second.id),
            )
            .firstOrNull;
        if (option != null) options[priority] = option;
      }
      if (!mounted) return;
      setState(() {
        _meals = meals;
        _exclusions = exclusions;
        _searched = true;
        _planOptions = options;
        _plan = alternatives.isEmpty ? null : alternatives.first;
        if (lowest.isNotEmpty &&
            lowest.first.totalCentavos > MealPlannerService.centavos(budget)) {
          _notice =
              'The lowest eligible pair costs ₱${(lowest.first.totalCentavos / 100).toStringAsFixed(2)}, above your ₱${budget.toStringAsFixed(2)} combined budget.';
        }
        if (swap != null && alternatives.isEmpty && previous != null) {
          // Keep the old plan only if its current records still qualify.
          final stillValid = candidates.where(
            (p) =>
                p.first.id == previous.first.id &&
                p.second.id == previous.second.id,
          );
          if (stillValid.isNotEmpty) _plan = stillValid.first;
          _notice = 'No other combination fits these constraints. No restrictions were relaxed.';
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _error = 'Could not refresh listings and saved preferences. Check your connection, then try again.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _slotPicker(bool first) {
    final categories = _meals.map((m) => m.category).toSet().toList()..sort();
    final selected = first ? _firstCategory : _secondCategory;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<String>(
          key: ValueKey('${first}_${first ? _first : _second}'),
          initialValue: first ? _first : _second,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: first ? 'First meal' : 'Second meal',
          ),
          items: _slots.entries
              .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
              .toList(),
          onChanged: _busy
              ? null
              : (value) {
                  if (value == null) return;
                  setState(() {
                    if (first) {
                      _first = value;
                      _firstCategory = null;
                    } else {
                      _second = value;
                      _secondCategory = null;
                    }
                  });
                  _invalidate();
                },
        ),
        if (categories.isNotEmpty) ...[
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            key: ValueKey('category_${first}_$selected'),
            initialValue: categories.contains(selected) ? selected : null,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Food category'),
            items: [
              const DropdownMenuItem<String>(
                value: null,
                child: Text('Any category'),
              ),
              ...categories.map(
                (c) => DropdownMenuItem(value: c, child: Text(c)),
              ),
            ],
            onChanged: _busy
                ? null
                : (value) {
                    setState(() {
                      if (first) {
                        _firstCategory = value;
                      } else {
                        _secondCategory = value;
                      }
                    });
                    _invalidate();
                  },
          ),
        ],
      ],
    );
  }

  Widget _mealCard(FoodWiseMeal meal, int index) {
    final verified = meal.lastVerifiedAt?.toLocal();
    final slot = index == 0 ? _first : _second;
    final categoryOverride = index == 0 ? _firstCategory : _secondCategory;
    return Card(
      margin: const EdgeInsets.only(top: 12),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${index + 1} · ${_slots[slot]!}',
                    style: Theme.of(context).textTheme.labelLarge
                        ?.copyWith(color: FoodWiseColors.deepOrange),
                  ),
                ),
                Text(
                  '₱${meal.price.toStringAsFixed(2)}',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ],
            ),
            if (meal.imageUrl != null) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  height: 150,
                  width: double.infinity,
                  child: FoodImage(url: meal.imageUrl),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Text(meal.name, style: Theme.of(context).textTheme.titleLarge),
            Text(meal.business, style: FoodWiseTypography.caption),
            const SizedBox(height: 8),
            Text(
              meal.mealTypeLabel,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            Text(
              meal.portionDescription?.isNotEmpty == true
                  ? 'Portion: ${meal.portionDescription}'
                  : 'Portion details not provided',
              style: FoodWiseTypography.caption,
            ),
            Text(switch (meal.riceIncluded) {
              'yes' => 'Rice included in the listed price',
              'no' => 'Rice not included',
              _ => 'Rice inclusion not specified',
            }, style: FoodWiseTypography.caption),
            const SizedBox(height: 8),
            Text(
              categoryOverride != null
                  ? 'Your category choice: $categoryOverride'
                  : _requireSellerMealTimes
                  ? 'Listed for ${_slots[slot]!.toLowerCase()} · Within your budget'
                  : 'Assigned to ${_slots[slot]!.toLowerCase()} by your settings',
              style: FoodWiseTypography.caption,
            ),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: _busy || _saving
                    ? null
                    : () => _generate(swap: index),
                icon: const Icon(Icons.swap_horiz),
                label: const Text('Swap this meal'),
              ),
            ),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Why this meal?'),
              children: [
                Text(
                  'This listing passes your saved preference filters and fits the combined budget. ${categoryOverride != null
                      ? 'You selected its food category for this slot.'
                      : _requireSellerMealTimes
                      ? 'Its catalog meal-time information matches this slot.'
                      : 'Meal-time matching is turned off.'}',
                ),
                if (!_requireSellerMealTimes)
                  const Text(
                    'Meal slots are your plan, not confirmed seller serving times. Check availability with the seller.',
                  ),
                Text(
                  verified == null
                      ? 'Seller verification date not provided.'
                      : 'Seller last verified: ${verified.year}-${verified.month.toString().padLeft(2, '0')}-${verified.day.toString().padLeft(2, '0')}',
                ),
                const SizedBox(height: 8),
                const Text(
                  'Portion size and how filling this meal will be are not verified.',
                ),
                if (!meal.hasCompleteIngredientInfo)
                  const Text(
                    'Ingredient information is incomplete. Ask the seller before choosing.',
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _planExplanation(MealPlan plan) {
    final reason = switch (_priority) {
      PlanPriority.lowestCost =>
        'Lowest total price among pairs that match your settings.',
      PlanPriority.moreVariety =>
        plan.differentCategories
            ? 'Two different food categories, then the lowest price. Variety here means category variety, not a nutrition rating.'
            : 'No pair with two different known categories fits. Showing the lowest-cost matching pair.',
      PlanPriority.fewerStops =>
        plan.sameSeller
            ? 'Both meals are listed by ${plan.first.business}. Confirm serving times and pickup location with the seller.'
            : 'No pair from the same known seller fits. Showing the lowest-cost matching pair.',
    };
    final cheapest = _planOptions[PlanPriority.lowestCost];
    if (cheapest == null || _priority == PlanPriority.lowestCost) return reason;
    final difference = plan.totalCentavos - cheapest.totalCentavos;
    final samePair =
        plan.first.id == cheapest.first.id &&
        plan.second.id == cheapest.second.id;
    return '$reason ${samePair
        ? 'This is also the lowest-cost pair.'
        : difference == 0
        ? 'Same total as the lowest-cost option.'
        : '₱${(difference / 100).toStringAsFixed(2)} more than the lowest-cost option.'}';
  }

  @override
  Widget build(BuildContext context) {
    final plan = _plan;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Meal planner'),
        actions: [
          IconButton(
            tooltip: 'Saved plans',
            icon: const Icon(Icons.event_note),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const SavedPlansScreen()),
            ),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 840),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 40),
            children: [
              Text(
                'Two meals. One budget.',
                style: FoodWiseTypography.pageTitle,
              ),
              const SizedBox(height: 8),
              const Text(
                'Choose your meal times. We will find a pair that fits your budget and preferences.',
              ),
              const SizedBox(height: 16),
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Form(
                    key: _form,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Build your meal plan',
                          style: FoodWiseTypography.sectionTitle,
                        ),
                        const SizedBox(height: 20),
                        TextFormField(
                          controller: _budget,
                          enabled: !_busy,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Total budget for both meals',
                            helperText: 'We will keep the combined price within this amount.',
                            helperMaxLines: 3,
                            errorMaxLines: 3,
                            prefixText: '₱ ',
                          ),
                          onChanged: (_) => _invalidate(),
                          validator: (value) {
                            final text = (value ?? '').trim();
                            final amount = double.tryParse(text);
                            if (!RegExp(r'^\d+(?:\.\d{1,2})?$')
                                    .hasMatch(text) ||
                                amount == null ||
                                !amount.isFinite ||
                                amount < .01 ||
                                amount > 100000) {
                              return 'Enter ₱0.01–₱100,000 with at most two decimals.';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 16),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            if (constraints.maxWidth < 520 ||
                                MediaQuery.textScalerOf(context).scale(14) >
                                    20) {
                              return Column(
                                children: [
                                  _slotPicker(true),
                                  const SizedBox(height: 20),
                                  _slotPicker(false),
                                ],
                              );
                            }
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: _slotPicker(true)),
                                const SizedBox(width: 20),
                                Expanded(child: _slotPicker(false)),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 12),
                        ExpansionTile(
                          tilePadding: EdgeInsets.zero,
                          childrenPadding: const EdgeInsets.only(bottom: 12),
                          title: const Text('More options'),
                          subtitle: const Text(
                            'Budget shortcut and serving times',
                          ),
                          children: [
                            TextField(
                              controller: _request,
                              enabled: !_busy,
                              decoration: const InputDecoration(
                                labelText: 'Describe your budget',
                                hintText: 'Lunch and merienda for 150 pesos',
                              ),
                            ),
                            TextButton(
                              onPressed: _busy ? null : _readRequest,
                              child: const Text('Apply shortcut'),
                            ),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('Match meal type and time'),
                              subtitle: const Text(
                                'Lunch and dinner use listings marked as main meals. Choose a category or turn this off to make a personal exception.',
                              ),
                              value: _requireSellerMealTimes,
                              onChanged: _busy
                                  ? null
                                  : (value) {
                                      setState(
                                        () => _requireSellerMealTimes = value,
                                      );
                                      _invalidate();
                                    },
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        FilledButton.icon(
                          onPressed: _busy ? null : () => _generate(),
                          icon: const Icon(Icons.restaurant_menu),
                          label: Text(
                            _busy
                                ? 'Checking meals and preferences...'
                                : 'Find my combination',
                          ),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Your saved dietary preferences apply to every plan.',
                          textAlign: TextAlign.center,
                          style: FoodWiseTypography.caption,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (_busy)
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Center(child: CircularProgressIndicator()),
                ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(_error!),
                ),
              if (_notice != null)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(_notice!),
                ),
              if (_searched && plan == null && !_busy && _error == null)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    _meals.length < 2
                        ? 'No matching pair. Fewer than two distinct listings passed availability and your saved dietary checks. Two different listings are needed.'
                        : _requireSellerMealTimes
                        ? 'No matching pair. Lunch and dinner need a main meal with a matching meal-time tag. Some listings may be missing these details. You can select a category to make your own choice. Budget and dietary settings still apply.'
                        : 'No matching pair. No two different eligible listings fit your budget and selected categories. Adjust the budget or categories. Saved dietary settings still apply.',
                  ),
                ),
              MealExclusionPanel(exclusions: _exclusions),
              if (plan != null) ...[
                const SizedBox(height: 16),
                if (_planOptions.isNotEmpty) ...[
                  const Text(
                    'Choose what matters most',
                    style: FoodWiseTypography.sectionTitle,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final entry in _planOptions.entries)
                        ChoiceChip(
                          label: Text(
                            '${_priorityLabels[entry.key]} · ₱${(entry.value.totalCentavos / 100).toStringAsFixed(2)}',
                          ),
                          selected: _priority == entry.key,
                          onSelected: _saving || _busy
                              ? null
                              : (_) => setState(() {
                                  _priority = entry.key;
                                  _plan = entry.value;
                                }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: FoodWiseColors.lightOrange,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Your two-meal plan',
                        style: FoodWiseTypography.sectionTitle,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Total ₱${(plan.totalCentavos / 100).toStringAsFixed(2)} · Remaining ₱${(plan.remainingCentavos / 100).toStringAsFixed(2)}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          value: plan.totalCentavos / plan.budgetCentavos,
                          minHeight: 6,
                          semanticsLabel: 'Share of planned budget used',
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        _planExplanation(plan),
                        style: FoodWiseTypography.caption,
                      ),
                    ],
                  ),
                ),
                _mealCard(plan.first, 0),
                _mealCard(plan.second, 1),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      icon: const Icon(Icons.calendar_today_outlined),
                      label: Text(SavedMealPlan.dayKey(_planDate)),
                      onPressed: _saving
                          ? null
                          : () async {
                              final now = DateTime.now();
                              final date = await showDatePicker(
                                context: context,
                                initialDate: _planDate,
                                firstDate: DateTime(now.year - 1),
                                lastDate: DateTime(now.year + 2),
                              );
                              if (date != null && mounted) {
                                setState(() => _planDate = date);
                              }
                            },
                    ),
                    FilledButton.icon(
                      onPressed: _saving || _busy ? null : _savePlan,
                      icon: const Icon(Icons.bookmark_add_outlined),
                      label: Text(_saving ? 'Saving...' : 'Save plan'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text(
                  'Saved on this device for your account. This tracks planned spending, not purchases.',
                  style: FoodWiseTypography.caption,
                ),
                const ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text('Before you buy'),
                  children: [
                    Text(
                      'Confirm portions, prices, availability, ingredients and possible cross-contact with the seller.',
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
