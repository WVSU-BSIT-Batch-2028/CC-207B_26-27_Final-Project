import 'package:flutter/material.dart';

import '../services/meal_service.dart';

class MealExclusionPanel extends StatelessWidget {
  const MealExclusionPanel({super.key, required this.exclusions});
  final List<MealExclusion> exclusions;
  @override
  Widget build(BuildContext context) => exclusions.isEmpty
      ? const SizedBox.shrink()
      : Card(
          child: ExpansionTile(
            title: Text('Why ${exclusions.length} listings were excluded'),
            subtitle: const Text('First blocking reason for each listing'),
            children: [
              for (final item in exclusions)
                ListTile(
                  leading: const Icon(Icons.info_outline),
                  title: Text(item.meal.name),
                  subtitle: Text(item.reason),
                ),
            ],
          ),
        );
}
