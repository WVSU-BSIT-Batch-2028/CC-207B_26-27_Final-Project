// Layout shared by Sign in and Register (Figma "Sign in" frames): a red
// band at the top and a white sheet with 35 px rounded top corners, a
// close X at the top right and an optional back arrow at the top left.

import 'package:flutter/material.dart';

import 'package:orange150_rental/core/theme/customer_colors.dart';

/// Red backdrop with a white rounded sheet holding [child].
class AuthSheet extends StatelessWidget {
  /// Creates the sheet.
  const AuthSheet({
    super.key,
    required this.onClose,
    required this.child,
    this.leading,
  });

  /// Called by the close X.
  final VoidCallback onClose;

  /// Optional top-left button (e.g. a back arrow).
  final Widget? leading;

  /// The sheet content (scrolls).
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CustomerColors.header,
      body: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.only(top: 40),
          child: Material(
            color: Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(35)),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                  child: Row(
                    children: [
                      ?leading,
                      const Spacer(),
                      IconButton(
                        tooltip: 'Close',
                        icon: const Icon(Icons.close),
                        onPressed: onClose,
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(34, 0, 34, 24),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: Theme(
                          data: Theme.of(context)
                              .copyWith(inputDecorationTheme: _fieldTheme),
                          child: child,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Text field look from the design: light grey fill, grey border, 9 px.
/// Applied as a theme so every field in the sheet (PhoneFormField too) gets it.
const _radius = BorderRadius.all(Radius.circular(9));
const InputDecorationTheme _fieldTheme = InputDecorationTheme(
  filled: true,
  fillColor: CustomerColors.fieldFill,
  labelStyle: TextStyle(color: CustomerColors.textMuted),
  prefixIconColor: CustomerColors.textMuted,
  border: OutlineInputBorder(
    borderRadius: _radius,
    borderSide: BorderSide(color: CustomerColors.fieldBorder),
  ),
  enabledBorder: OutlineInputBorder(
    borderRadius: _radius,
    borderSide: BorderSide(color: CustomerColors.fieldBorder),
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: _radius,
    borderSide: BorderSide(color: CustomerColors.brand, width: 1.5),
  ),
);

/// The maroon "Sign in" / "Create account" button style.
final ButtonStyle authButtonStyle = FilledButton.styleFrom(
  backgroundColor: CustomerColors.button,
  foregroundColor: Colors.white,
  minimumSize: const Size.fromHeight(48),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
  textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
);

/// Small grey link text under the button.
final ButtonStyle authLinkStyle = TextButton.styleFrom(
  foregroundColor: CustomerColors.textMuted,
  textStyle: const TextStyle(fontSize: 14),
);

/// Figma: "Continue browsing as guest" as a small grey pill with an outline.
final ButtonStyle authGuestStyle = OutlinedButton.styleFrom(
  backgroundColor: CustomerColors.fieldFill,
  foregroundColor: const Color(0xFF3D3D3D),
  side: const BorderSide(color: Color(0xFF8A8A8A)),
  shape: const StadiumBorder(),
  minimumSize: const Size(218, 38),
  textStyle: const TextStyle(fontSize: 12),
);

/// Figma: "No account yet? Create One": plain prompt, then only the bold
/// underlined [action] word is the link.
class AuthLinkRow extends StatelessWidget {
  /// Creates the row.
  const AuthLinkRow({
    super.key,
    required this.prompt,
    required this.action,
    required this.onPressed,
  });

  /// The plain text before the link, e.g. "No account yet?".
  final String prompt;

  /// The clickable word(s), e.g. "Create One".
  final String action;

  /// Called when [action] is tapped.
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          '$prompt ',
          style: const TextStyle(color: Color(0xFF3D3D3D), fontSize: 13),
        ),
        TextButton(
          onPressed: onPressed,
          style: TextButton.styleFrom(
            foregroundColor: CustomerColors.brand,
            padding: const EdgeInsets.symmetric(horizontal: 2),
            minimumSize: const Size(0, 40),
          ),
          child: Text(
            action,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              decoration: TextDecoration.underline,
              decorationColor: CustomerColors.brand,
            ),
          ),
        ),
      ],
    );
  }
}
