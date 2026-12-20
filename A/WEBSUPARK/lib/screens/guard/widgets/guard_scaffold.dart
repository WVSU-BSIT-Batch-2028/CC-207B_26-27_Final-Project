import 'package:flutter/material.dart';
import 'package:websupark/routes/app_routes.dart';
import 'package:websupark/theme/app_colors.dart';

const double kGuardRailBreakpoint = 600;
const double kGuardExtendedBreakpoint = 900;

enum GuardTab { patrol, scan, checks }

/// One frame for every guard screen: same bottom bar / side rail,
/// same breakpoints, content centered up to [maxContentWidth].
class GuardScaffold extends StatelessWidget {
  const GuardScaffold({
    super.key,
    required this.selected,
    required this.body,
    this.appBar,
    this.onSelect,
    this.maxContentWidth = 720,
    this.hideBarOnNarrow = false,
  });

  final GuardTab selected;
  final Widget body;
  final PreferredSizeWidget? appBar;

  /// The shell overrides this to switch tabs in place.
  final ValueChanged<GuardTab>? onSelect;

  /// 1200 for the dashboard tabs, 720 for forms and records.
  final double maxContentWidth;

  /// Camera screen: no bottom bar on phones (rail still shows on wide).
  final bool hideBarOnNarrow;

  void _go(BuildContext context, GuardTab tab) {
    if (tab == selected) return;
    if (tab == GuardTab.scan) {
      Navigator.pushNamed(context, AppRoutes.guardScan);
    } else {
      Navigator.pushNamedAndRemoveUntil(
        context,
        AppRoutes.guardConsole,
        (_) => false,
        arguments: tab,
      );
    }
  }

  static const _items = [
    (GuardTab.patrol, Icons.shield_outlined, Icons.shield, 'Patrol'),
    (GuardTab.scan, Icons.center_focus_strong_outlined,
        Icons.center_focus_strong, 'Scan'),
    (GuardTab.checks, Icons.history, Icons.history, 'Checks'),
  ];

  @override
  Widget build(BuildContext context) {
    final select = onSelect ?? (GuardTab t) => _go(context, t);
    final index = selected.index;

    final content = Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxContentWidth),
        child: Scaffold(
          backgroundColor: AppColors.background,
          appBar: appBar,
          body: body,
        ),
      ),
    );

    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth >= kGuardRailBreakpoint;
      final extended = box.maxWidth >= kGuardExtendedBreakpoint;

      if (wide) {
        return Scaffold(
          backgroundColor: AppColors.background,
          body: Row(children: [
            NavigationRail(
              selectedIndex: index,
              onDestinationSelected: (i) => select(GuardTab.values[i]),
              extended: extended,
              minExtendedWidth: 200,
              labelType: extended
                  ? NavigationRailLabelType.none
                  : NavigationRailLabelType.all,
              backgroundColor: AppColors.surface,
              indicatorColor: AppColors.action.withValues(alpha: 0.12),
              selectedIconTheme: const IconThemeData(color: AppColors.action),
              unselectedIconTheme:
                  const IconThemeData(color: AppColors.textMuted),
              destinations: [
                for (final (_, icon, selIcon, label) in _items)
                  NavigationRailDestination(
                    icon: Icon(icon),
                    selectedIcon: Icon(selIcon),
                    label: Text(label),
                  ),
              ],
            ),
            const VerticalDivider(width: 1, color: AppColors.border),
            Expanded(child: content),
          ]),
        );
      }

      return Scaffold(
        backgroundColor: AppColors.background,
        body: content,
        bottomNavigationBar: hideBarOnNarrow
            ? null
            : DecoratedBox(
                decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: AppColors.border)),
                ),
                child: NavigationBar(
                  selectedIndex: index,
                  onDestinationSelected: (i) => select(GuardTab.values[i]),
                  backgroundColor: AppColors.surface,
                  surfaceTintColor: Colors.transparent,
                  indicatorColor: AppColors.action.withValues(alpha: 0.12),
                  height: 68,
                  destinations: [
                    for (final (_, icon, selIcon, label) in _items)
                      NavigationDestination(
                        icon: Icon(icon),
                        selectedIcon: Icon(selIcon, color: AppColors.action),
                        label: label,
                      ),
                  ],
                ),
              ),
      );
    });
  }
}