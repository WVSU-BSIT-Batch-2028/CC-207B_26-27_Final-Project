// Reports (staff/owner), opened from More -> Reports (/shop/reports):
//   * Rentals per month: fl_chart bar chart
//   * Most-rented items: top 5 ranked list
//   * Revenue per month: fl_chart bar chart in pesos (Formatters.peso)
// A month range selector (3 / 6 / 12 months, default 6) reloads all three.
// Each report has its own loading, empty ("No rentals yet") and error
// (Retry) state. Pull to refresh. Wide screens (>= 900 px): the two charts
// sit side by side.
//
// Shop-side redesign (Phase 2): grey page with white SectionCards; the range
// selector (a SegmentedButton) is in its own "Time range" card at the top,
// and each chart card shows its title and total first (H1, H4, H8).
//
// OWNER: Member 3.

import 'package:flutter/material.dart';

import 'package:orange150_rental/core/router/route_names.dart';
import 'package:orange150_rental/core/theme/app_colors.dart';
import 'package:orange150_rental/core/utils/formatters.dart';
import 'package:orange150_rental/core/widgets/back_or_home_button.dart';
import 'package:orange150_rental/core/widgets/brand_app_bar.dart';
import 'package:orange150_rental/features/reports/models/report_data.dart';
import 'package:orange150_rental/features/reports/services/reports_service.dart';
import 'package:orange150_rental/features/reports/widgets/month_bar_chart.dart';
import 'package:orange150_rental/features/reports/widgets/report_card.dart';
import 'package:orange150_rental/features/reports/widgets/top_items_list.dart';

/// The "Reports" screen.
class ReportsScreen extends StatefulWidget {
  /// Creates the screen.
  const ReportsScreen({super.key});

  /// Content width from which the two charts sit side by side.
  static const double twoColumnBreakpoint = 900;

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

/// State for [ReportsScreen]: the chosen time range and each report load.
class _ReportsScreenState extends State<ReportsScreen> {
  final ReportsService _service = ReportsService();

  ReportRange _range = ReportRange.months6;

  late Future<List<MonthValue>> _rentals;
  late Future<List<TopItem>> _topItems;
  late Future<List<MonthValue>> _revenue;

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  /// Starts all three reports for [_range] (no setState: used by initState).
  void _loadAll() {
    _rentals = _service.rentalsPerMonth(_range);
    _topItems = _service.topItems(_range);
    _revenue = _service.revenuePerMonth(_range);
  }

  /// New range from the selector.
  void _setRange(ReportRange range) {
    setState(() {
      _range = range;
      _loadAll();
    });
  }

  /// Pull to refresh: reload all and wait (errors show inside each card).
  Future<void> _refresh() async {
    setState(_loadAll);
    await Future.wait<Object?>([
      _rentals.then((v) => v, onError: (_) => null),
      _topItems.then((v) => v, onError: (_) => null),
      _revenue.then((v) => v, onError: (_) => null),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white, // Figma "Reports"
      // Customer redesign 2: shared header with the Orange 150 mark (H4).
      appBar: BrandAppBar(
        // Staff header: dark maroon, as on the Dashboard.
        backgroundColor: AppColors.maroonDeep,
        showLogo: false, // no hanger mark on staff headers
        // Back to the previous page, or to More when opened directly.
        leading: const BackOrHomeButton(fallback: RoutePaths.shopMore),
        title: 'Reports',
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: _refresh,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide =
                constraints.maxWidth >= ReportsScreen.twoColumnBreakpoint;
            final rentals = _rentalsCard();
            final revenue = _revenueCard();

            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(32, 16, 32, 24),
              children: [
                _rangeSelector(),
                const SizedBox(height: 24),
                if (wide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: rentals),
                      const SizedBox(width: 32),
                      Expanded(child: revenue),
                    ],
                  )
                else ...[
                  rentals,
                  revenue,
                ],
                _topItemsCard(),
              ],
            );
          },
        ),
      ),
    );
  }

  /// 3 / 6 / 12 months, as rounded pill buttons (Figma "Time Range").
  Widget _rangeSelector() {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF6F6A6B), width: 0.8),
      ),
      child: Wrap(
        spacing: 18,
        runSpacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: const Text(
                  'Time Range',
                  style: TextStyle(color: Color(0xFF3A3536), fontSize: 18),
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Shows the last :',
                style: TextStyle(color: Color(0xFF3A3536), fontSize: 13),
              ),
            ],
          ),
          const SizedBox(width: 12),
          for (final range in ReportRange.values) _rangePill(range),
        ],
      ),
    );
  }

  /// One range pill; the chosen one is pink with a border.
  Widget _rangePill(ReportRange range) {
    final selected = range == _range;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? const Color(0xFFF7E3E4) : const Color(0xFFF1F0F0),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: selected ? const Color(0xFFE2B5B9) : const Color(0xFFDDDADA),
          ),
        ),
        child: InkWell(
          customBorder: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          onTap: () => _setRange(range),
          child: Container(
            width: 120,
            height: 42,
            alignment: Alignment.center,
            child: Text(
              range.label,
              style: TextStyle(
                color: const Color(0xFF4A4446),
                fontSize: 15,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Bar chart of rentals per month.
  Widget _rentalsCard() {
    return ReportCard<List<MonthValue>>(
      title: 'Rentals per month',
      icon: Icons.bar_chart,
      future: _rentals,
      isEmpty: ReportMath.isAllZero,
      emptyMessage: 'No rentals yet',
      onRetry: () =>
          setState(() => _rentals = _service.rentalsPerMonth(_range)),
      subtitle: (data) {
        final total = ReportMath.total(data).round();
        return '$total ${total == 1 ? 'rental' : 'rentals'} '
            'in the last ${_range.label}';
      },
      builder: (context, data) => MonthBarChart(
        values: data,
        color: const Color(0xFFB86B6E), // Figma dusty rose, 3:1+ on white
        formatValue: (v) =>
            '${v.round()} ${v.round() == 1 ? 'rental' : 'rentals'}',
        formatAxis: (v) => v == v.roundToDouble() ? '${v.round()}' : '',
      ),
    );
  }

  /// Chart of revenue per month.
  Widget _revenueCard() {
    return ReportCard<List<MonthValue>>(
      title: 'Revenue per month',
      icon: Icons.payments_outlined,
      future: _revenue,
      isEmpty: ReportMath.isAllZero,
      emptyMessage: 'No payments recorded yet',
      onRetry: () =>
          setState(() => _revenue = _service.revenuePerMonth(_range)),
      subtitle: (data) =>
          '${Formatters.peso(ReportMath.total(data))} '
          'in the last ${_range.label}',
      builder: (context, data) => MonthBarChart(
        values: data,
        // UI audit #34: success green (about 5:1 on white) instead of
        // gold (about 2.3:1, below the 3:1 needed for chart bars).
        color: AppColors.success,
        formatValue: Formatters.peso,
        formatAxis: ReportMath.compactPeso,
      ),
    );
  }

  /// The most rented items, ranked.
  Widget _topItemsCard() {
    return ReportCard<List<TopItem>>(
      title: 'Most Rented items',
      icon: Icons.emoji_events_outlined,
      future: _topItems,
      isEmpty: (data) => data.isEmpty,
      emptyMessage: 'No rentals yet',
      onRetry: () => setState(() => _topItems = _service.topItems(_range)),
      subtitle: (_) => 'by rank · last ${_range.label}',
      builder: (context, data) => TopItemsList(items: data),
    );
  }
}
