import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Standard success modal for confirm-then-act flows in admin and pharmacy apps.
Future<void> showSuccessModal(
  BuildContext context, {
  required String title,
  required String message,
  IconData icon = Icons.check_circle,
  Color iconColor = AppColors.primary,
  String buttonLabel = 'Done',
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => AlertDialog(
      icon: Icon(icon, color: iconColor, size: 48),
      title: Text(title),
      content: Text(message),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(buttonLabel),
        ),
      ],
    ),
  );
}