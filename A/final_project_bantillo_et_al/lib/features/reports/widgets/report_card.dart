// A titled card that shows one report with its own loading, empty and
// error (Retry) states, so one failing report does not hide the others.
//
// Display only: the screen passes in the Future (from the service).
//
// Shop-side redesign (Phase 2): the customer side's white card (no shadow,
// 12 px corners) on the grey page; the total under the title is larger and
// bold so it reads first, and loading shows a grey chart-sized skeleton
// instead of a spinner (H1, H4, H8).
//
// OWNER: Member 3.

import 'package:flutter/material.dart';

import 'package:orange150_rental/core/widgets/empty_view.dart';
import 'package:orange150_rental/core/widgets/error_view.dart';
import 'package:orange150_rental/core/widgets/skeleton_box.dart';
import 'package:orange150_rental/features/reports/services/reports_service.dart';

/// One report card.
class ReportCard<T> extends StatelessWidget {
  /// Creates the card.
  const ReportCard({
    super.key,
    required this.title,
    required this.icon,
    required this.future,
    required this.isEmpty,
    required this.emptyMessage,
    required this.builder,
    required this.onRetry,
    this.subtitle,
  });

  /// Card heading, e.g. "Rentals per month".
  final String title;

  /// Heading icon.
  final IconData icon;

  /// The report data, loading.
  final Future<T> future;

  /// True when the loaded data has nothing to show.
  final bool Function(T data) isEmpty;

  /// Shown when [isEmpty] is true, e.g. "No rentals yet".
  final String emptyMessage;

  /// Builds the chart or list from the data.
  final Widget Function(BuildContext context, T data) builder;

  /// Reloads only this report.
  final VoidCallback onRetry;

  /// Optional line under the title, e.g. a total. Built from the data.
  final String Function(T data)? subtitle;

  @override
  Widget build(BuildContext context) {
    // Figma "Reports": white card with a thin dark outline.
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFF6F6A6B), width: 0.8),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: FutureBuilder<T>(
          future: future,
          builder: (context, snapshot) {
            final done = snapshot.connectionState == ConnectionState.done;
            final data = snapshot.data;
            final hasData = done && !snapshot.hasError && data != null;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Figma: the title alone (no icon).
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: const TextStyle(
                      color: Color(0xFF3A3536),
                      fontSize: 18,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ),
                if (hasData && subtitle != null && !isEmpty(data))
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      subtitle!(data),
                      style: const TextStyle(
                        color: Color(0xFF8B1E2D),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                if (!done)
                  Semantics(
                    label: 'Loading report',
                    child: const SkeletonBox(height: 180, radius: 12),
                  )
                else if (snapshot.hasError)
                  ErrorView(
                    message: snapshot.error is ReportsException
                        ? (snapshot.error! as ReportsException).message
                        : 'Could not load this report. Please try again.',
                    onRetry: onRetry,
                  )
                else if (data == null || isEmpty(data))
                  EmptyView(
                    icon: Icons.insert_chart_outlined,
                    message: emptyMessage,
                  )
                else
                  builder(context, data),
              ],
            );
          },
        ),
      ),
    );
  }
}
