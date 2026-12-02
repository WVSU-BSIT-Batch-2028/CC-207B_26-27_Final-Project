import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/catalogue_providers.dart';
import '../../../widgets/theme/app_colors.dart';
import 'medicine_drawer.dart';

// Resolves the selected catalogue row and hosts [MedicineDrawer] in the admin shell.
class CatalogueMedicineShellDrawer extends ConsumerWidget {
  const CatalogueMedicineShellDrawer({
    super.key,
    required this.selection,
    required this.onClose,
  });

  /// `'new'` to add, otherwise a medicine id.
  final String selection;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(catalogueListProvider);

  if (selection == 'new') {
      return MedicineDrawer(key: const ValueKey('new'), medicine: null, onClose: onClose);
    }

    return list.when(
      loading: () => const Material(
        color: AppColors.surface,
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (_, _) => Material(
        color: AppColors.surface,
        child: Center(
          child: TextButton(
            onPressed: () => ref.invalidate(catalogueListProvider),
            child: const Text('Could not load medicine. Tap to retry.'),
          ),
        ),
      ),
      data: (rows) {
        final medicine = rows.where((m) => m.id == selection).firstOrNull;
        if (medicine == null) {
          return Material(
            color: AppColors.surface,
            child: Center(
              child: TextButton(
                onPressed: () => ref.invalidate(catalogueListProvider),
                child: const Text('Medicine not found. Tap to refresh.'),
              ),
            ),
          );
        }
        return MedicineDrawer(
          key: ValueKey(selection),
          medicine: medicine,
          onClose: onClose,
        );
      },
    );
  }
}