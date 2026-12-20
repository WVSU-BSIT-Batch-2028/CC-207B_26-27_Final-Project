import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../app/theme.dart' show kHeaderHeight;

/// The one header every page uses (Home keeps its hero), sized like the
/// Events header: "TARA ILO" label row, big one-line title, optional subtitle.
/// Each screen passes only its own colors.
///
/// * Tab roots (nothing to go back to) show "TARA ILO" as a plain label.
/// * Other pages show "← TARA ILO" (or [label]) as the back button and a
///   one-step smaller title, since item names are long.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    required this.background,
    required this.accent,
    required this.titleColor,
    this.subtitle,
    this.subtitleColor,
    this.label = 'TARA ILO',
    this.onBack,
    this.trailing,
    this.below,
  });

  final String title;
  final String? subtitle;
  final Color background;

  /// "TARA ILO" label / back button color.
  final Color accent;
  final Color titleColor;

  /// Defaults to [accent].
  final Color? subtitleColor;
  final String label;

  /// Back action. Defaults to popping when there is a page to go back to.
  final VoidCallback? onBack;

  /// Button at the end of the title row (calendar toggle, Locate, Scan...).
  final Widget? trailing;

  /// Button on its own line under the title (Locate in Maps on a dish). The
  /// title then gets the full width and up to 2 lines, so long names show.
  final Widget? below;

  @override
  Widget build(BuildContext context) {
    // Poppins like the Events screen, so every header looks the same.
    final text = GoogleFonts.poppinsTextTheme(Theme.of(context).textTheme);
    final back = onBack ?? (context.canPop() ? () => context.pop() : null);
    final top = MediaQuery.paddingOf(context).top;
    return Material(
      color: background,
      child: ConstrainedBox(
        // Same height everywhere; only a long subtitle or a [below] button makes it taller.
        constraints: BoxConstraints(minHeight: top + kHeaderHeight),
        child: Padding(
          padding: EdgeInsets.fromLTRB(8, top + 4, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 48, // same as a button, so titles line up with or without back
                child: back != null
                    ? TextButton.icon(
                        style: TextButton.styleFrom(foregroundColor: accent),
                        onPressed: back,
                        icon: const Icon(Icons.arrow_back, size: 20),
                        label: Text(label, style: text.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
                      )
                    : Padding(
                        padding: const EdgeInsets.only(left: 12),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(label,
                              style: text.labelLarge?.copyWith(color: accent, fontWeight: FontWeight.w700)),
                        ),
                      ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        maxLines: below != null ? 2 : 1,
                        overflow: TextOverflow.ellipsis,
                        style: (back != null ? text.headlineSmall : text.headlineMedium)
                            ?.copyWith(color: titleColor, fontWeight: FontWeight.w700),
                      ),
                    ),
                    ?trailing,
                  ],
                ),
              ),
              if (subtitle != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    subtitle!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: text.titleLarge?.copyWith(color: subtitleColor ?? accent),
                  ),
                ),
              if (below != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  child: below,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
