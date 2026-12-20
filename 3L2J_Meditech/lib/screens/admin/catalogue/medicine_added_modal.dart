import 'package:flutter/material.dart';

import '../../../widgets/theme/app_colors.dart';

/// Success modal after a new catalogue entry is saved (still pending review until activated).
Future<void> showMedicineAddedModal(
  BuildContext context, {
  required String label,
  required String displayId,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => AlertDialog(
      icon: const Icon(Icons.check_circle, color: AppColors.primary, size: 48),
      title: const Text('Medicine added'),
      content: Text(
        '$label ($displayId) is in the catalogue as Pending review.\n\n'
        'Record a "Matched and valid" FDA check, then approve and activate it so '
        'pharmacies can add it to inventory.',
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Done'),
        ),
      ],
    ),
  );
}