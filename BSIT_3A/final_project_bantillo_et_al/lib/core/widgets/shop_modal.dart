// Staff modals (Figma "Record Payments", "Release Checklist", "Returned
// Checklist"):
//   * ShopModalPage: a go_router page shown as a centered dialog on wide
//     screens and as a full page on phones. The route, its path and what
//     it returns on pop are unchanged.
//   * ShopModalHeader: white header, title on the left, a boxed X.
//   * ShopModalFooter: light pink footer, an amount on the left, Cancel
//     and the main button on the right.
//
// OWNER: Member 3.

import 'package:flutter/material.dart';

import 'package:orange150_rental/core/theme/app_colors.dart';
import 'package:orange150_rental/core/utils/formatters.dart';

/// A route page that is a dialog from [dialogMinWidth], else a full page.
class ShopModalPage<T> extends Page<T> {
  /// Creates the page.
  const ShopModalPage({required this.child, super.key, super.name});

  /// The screen (a Scaffold).
  final Widget child;

  /// Window width from which the screen opens as a dialog.
  static const double dialogMinWidth = 600;

  @override
  Route<T> createRoute(BuildContext context) {
    if (MediaQuery.sizeOf(context).width < dialogMinWidth) {
      return MaterialPageRoute<T>(settings: this, builder: (_) => child);
    }
    return DialogRoute<T>(
      context: context,
      settings: this,
      // Forms: an outside tap must not throw away what staff typed.
      barrierDismissible: false,
      builder: (_) => Dialog(
        insetPadding: const EdgeInsets.all(24),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 780),
          child: child,
        ),
      ),
    );
  }
}

/// White modal header: title and a boxed close button.
class ShopModalHeader extends StatelessWidget implements PreferredSizeWidget {
  /// Creates the header.
  const ShopModalHeader({super.key, required this.title});

  /// "Record Payments", "Release Checklist"...
  final String title;

  @override
  Size get preferredSize => const Size.fromHeight(76);

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      child: SafeArea(
        bottom: false,
        child: Container(
          height: 76,
          padding: const EdgeInsets.fromLTRB(22, 0, 16, 0),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: Color(0xFFEDE7E7))),
          ),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: const TextStyle(
                      color: AppColors.inkDark,
                      fontSize: 20,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.of(context).maybePop(),
                style: IconButton.styleFrom(
                  side: const BorderSide(color: Color(0xFFE0DADA)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                icon: const Icon(Icons.close, size: 18),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Light pink footer: [label] and [amount] on the left, Cancel and
/// [action] on the right; [message] (why the action is off) above.
class ShopModalFooter extends StatelessWidget {
  /// Creates the footer.
  const ShopModalFooter({
    super.key,
    required this.label,
    required this.amount,
    required this.action,
    this.message,
    this.amountColor = AppColors.maroon,
    this.onCancel,
  });

  /// "Balance", "Penalty Fee"...
  final String label;

  /// Shown in pesos under [label].
  final double amount;

  /// Color of the amount.
  final Color amountColor;

  /// The main button.
  final Widget action;

  /// Line above the buttons, e.g. why the action is disabled.
  final String? message;

  /// Cancel; defaults to closing the modal.
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: const Color(0xFFFBF7F7),
      child: SafeArea(
        top: false,
        child: Container(
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: Color(0xFFEDE7E7))),
          ),
          padding: const EdgeInsets.fromLTRB(20, 12, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (message != null) ...[
                Text(
                  message!,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
              ],
              Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label, style: theme.textTheme.bodySmall),
                        Text(
                          Formatters.peso(amount),
                          style: TextStyle(
                            color: amountColor,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  OutlinedButton(
                    onPressed:
                        onCancel ?? () => Navigator.of(context).maybePop(),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.inkDark,
                      backgroundColor: Colors.white,
                      side: const BorderSide(color: Color(0xFFE0DADA)),
                      minimumSize: const Size(64, 44),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  action,
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The maroon main button style used in these footers.
  static ButtonStyle get primaryStyle => FilledButton.styleFrom(
    backgroundColor: const Color(0xFF7A1F2B),
    minimumSize: const Size(0, 44),
    padding: const EdgeInsets.symmetric(horizontal: 18),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
  );
}

/// The one white card that holds a modal's form (Figma).
class ShopModalCard extends StatelessWidget {
  /// Creates the card.
  const ShopModalCard({super.key, required this.children});

  /// Card content, top to bottom.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x22000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

/// Small section heading inside a ShopModalCard, with an icon.
class ShopModalHeading extends StatelessWidget {
  /// Creates the heading.
  const ShopModalHeading(this.text, {super.key, required this.icon});

  /// Heading text.
  final String text;

  /// Leading icon.
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 6),
      child: Semantics(
        header: true,
        child: Row(
          children: [
            Icon(icon, size: 18, color: AppColors.inkDark),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: const TextStyle(
                  color: AppColors.inkDark,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
