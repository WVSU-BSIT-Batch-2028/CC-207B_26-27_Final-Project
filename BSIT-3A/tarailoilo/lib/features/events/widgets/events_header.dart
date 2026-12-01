import 'package:flutter/material.dart';

import '../../../widgets/page_header.dart';
import 'events_theme.dart';

/// Orange Events header: the shared [PageHeader] in the Events colors
/// (yellow "TARA ILO", white title, yellow subtitle).
class EventsHeader extends StatelessWidget {
  const EventsHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.onBack,
    this.trailing,
  });

  final String title;

  /// Yellow line under the title (the event time on S21).
  final String? subtitle;

  /// What "← TARA ILO" does. Defaults to going back; the Events tab root has
  /// nothing to go back to, so it shows just the label.
  final VoidCallback? onBack;

  /// Extra button next to the title (the calendar/list toggle on S20).
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => PageHeader(
        title: title,
        subtitle: subtitle,
        onBack: onBack,
        trailing: trailing,
        background: EventsColors.orange,
        accent: EventsColors.yellow,
        titleColor: Colors.white,
      );
}
