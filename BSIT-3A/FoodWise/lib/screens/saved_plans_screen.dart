import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/saved_meal_plan.dart';
import '../services/saved_plan_service.dart';
import '../widgets/food_browse_widgets.dart';
import 'meal_planner_screen.dart';

class SavedPlansScreen extends StatefulWidget {
  const SavedPlansScreen({super.key});
  @override
  State<SavedPlansScreen> createState() => _SavedPlansScreenState();
}

class _SavedPlansScreenState extends State<SavedPlansScreen> {
  final _service = SavedPlanService();
  late Future<List<SavedMealPlan>> _plans;
  StreamSubscription<AuthState>? _auth;
  @override
  void initState() {
    super.initState();
    _plans = _service.load();
    _auth = Supabase.instance.client.auth.onAuthStateChange.listen((_) {
      if (mounted) _reload();
    });
  }

  @override
  void dispose() {
    _auth?.cancel();
    super.dispose();
  }

  void _reload() => setState(() => _plans = _service.load());
  Future<void> _delete(SavedMealPlan plan) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete plan for ${plan.day}?'),
        content: const Text(
          'This removes the saved snapshot from this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    try {
      await _service.delete(plan.day);
      if (mounted) _reload();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not delete this plan. Please retry.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Saved meal plans'),
      actions: [
        IconButton(
          tooltip: 'Refresh plans',
          onPressed: _reload,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: FoodWisePage(
      child: FutureBuilder<List<SavedMealPlan>>(
        future: _plans,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return BrowseState(
              icon: Icons.cloud_off,
              title: 'Plans could not load',
              message: 'Check that you are signed in, then try again.',
              actionLabel: 'Retry',
              onAction: _reload,
            );
          }
          final plans = snapshot.data ?? [];
          final today = SavedMealPlan.dayKey(DateTime.now());
          final todayPlans = plans.where((p) => p.day == today);
          final total = todayPlans.fold<int>(
            0,
            (sum, p) => sum + p.totalCentavos,
          );
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                'Today: ₱${(total / 100).toStringAsFixed(2)} planned',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              const Text(
                'Planned spending, not purchases. One plan per date, saved for your account on this device only. Browser storage can be cleared; these plans do not sync between devices or browser addresses.',
              ),
              const SizedBox(height: 16),
              if (plans.isEmpty)
                const BrowseState(
                  icon: Icons.event_note,
                  title: 'No saved plans yet',
                  message: 'Build a combination, then choose Save plan.',
                ),
              for (final plan in plans)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          plan.day,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        for (final meal in plan.meals)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(meal.name),
                            subtitle: Text('${meal.slot} · ${meal.business}'),
                            trailing: Text(
                              '₱${(meal.priceCentavos / 100).toStringAsFixed(2)}',
                            ),
                          ),
                        Text(
                          'Planned ₱${(plan.totalCentavos / 100).toStringAsFixed(2)} · Budget ₱${(plan.budgetCentavos / 100).toStringAsFixed(2)} · Left ₱${(plan.remainingCentavos / 100).toStringAsFixed(2)}',
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Saved prices are a snapshot. Replan to check current prices, availability and preferences.',
                        ),
                        Wrap(
                          spacing: 8,
                          children: [
                            TextButton.icon(
                              onPressed: () async {
                                await Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) =>
                                        MealPlannerScreen(initialPlan: plan),
                                  ),
                                );
                                if (mounted) _reload();
                              },
                              icon: const Icon(Icons.refresh),
                              label: const Text('Plan again'),
                            ),
                            TextButton.icon(
                              onPressed: () => _delete(plan),
                              icon: const Icon(Icons.delete_outline),
                              label: const Text('Delete'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}
