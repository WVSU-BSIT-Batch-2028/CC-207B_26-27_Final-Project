// The one confirmation dialog for the whole app (Figma "Cancel booking"):
//
//                                              [X]
//      Are you sure you want to cancel this booking?
//            This action cannot be undone.
//      ( Keep booking )   ( Cancel booking )
//
// A close X at the top right, a bold centered title, a grey centered
// message, then the safe choice (outlined) and the confirm choice (pink,
// maroon border). Closing with X, Back or a tap outside means "no".
//
// Example:
//   final ok = await showConfirmDialog(
//     context,
//     title: 'Sign out?',
//     message: 'You will need to sign in again.',
//     cancelLabel: 'Stay signed in',
//     confirmLabel: 'Sign out',
//   );
//
// OWNER: team lead.

import 'package:flutter/material.dart';

/// Shows the dialog; true only when [confirmLabel] is pressed.
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String cancelLabel,
  required String confirmLabel,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => _ConfirmDialog(
      title: title,
      message: message,
      cancelLabel: cancelLabel,
      confirmLabel: confirmLabel,
    ),
  );
  return result == true;
}

/// The dialog body behind [showConfirmDialog]: X, title, message and two buttons.
class _ConfirmDialog extends StatelessWidget {
  const _ConfirmDialog({
    required this.title,
    required this.message,
    required this.cancelLabel,
    required this.confirmLabel,
  });

  final String title;
  final String message;
  final String cancelLabel;
  final String confirmLabel;

  static const Color _maroon = Color(0xFF8B1E2D);

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
    );
    return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 8, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(false),
                  icon: const Icon(Icons.close),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Column(
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        title,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.black,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Color(0xFF5E5A5B),
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        OutlinedButton(
                          onPressed: () => Navigator.of(context).pop(false),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.black,
                            side: const BorderSide(color: Colors.black87),
                            minimumSize: const Size(128, 44),
                            shape: shape,
                          ),
                          child: Text(cancelLabel),
                        ),
                        OutlinedButton(
                          onPressed: () => Navigator.of(context).pop(true),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _maroon,
                            backgroundColor: const Color(0xFFFBE7E9),
                            side: const BorderSide(color: _maroon),
                            minimumSize: const Size(128, 44),
                            shape: shape,
                          ),
                          child: Text(confirmLabel),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
