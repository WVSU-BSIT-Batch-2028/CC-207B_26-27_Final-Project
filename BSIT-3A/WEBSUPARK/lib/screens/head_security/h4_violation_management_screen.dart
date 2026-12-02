import 'dart:async';

import 'package:flutter/material.dart';
import 'package:websupark/screens/head_security/head_data.dart';
import 'package:websupark/screens/head_security/head_models.dart';
import 'package:websupark/screens/head_security/head_navigation.dart';
import 'package:websupark/screens/head_security/head_sample_data.dart';
import 'package:websupark/screens/head_security/head_table_tools.dart';
import 'package:websupark/screens/head_security/head_widgets.dart';
import 'package:websupark/theme/app_colors.dart';
import 'package:websupark/utils/validators.dart';

class ViolationManagementScreen extends StatefulWidget {
  const ViolationManagementScreen({super.key});

  @override
  State<ViolationManagementScreen> createState() =>
      _ViolationManagementScreenState();
}

class _ViolationManagementScreenState extends State<ViolationManagementScreen> {
  final ScrollController _tableController = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  final List<StreamSubscription<dynamic>> _subs = [];

  // Live data (null = still loading).
  List<HeadViolation>? _violations;
  Map<String, String> _driverByPlate = const {}; // plate key -> driver name
  Object? _error;

  // Screen state.
  bool _history = false; // false = today, true = last 14 days
  String? _selectedId;
  String _query = '';
  ViolationStatus? _statusFilter; // null = all statuses
  int? _sortIndex;
  SortOrder _order = SortOrder.ascending;

  static final List<SortField<HeadViolation>> _fields = [
    SortField('Vehicle / incident', (v) => v.plate),
    SortField('Violation', (v) => v.type),
    SortField('Date / time', (v) => v.time),
    SortField('Location', (v) => v.detectedAreaId),
    SortField('Reported by', (v) => v.reportedBy),
    SortField('Status', (v) => violationLabel(v.status)),
  ];

  @override
  void initState() {
    super.initState();
    HeadClock.ensureStarted();
    _subs.addAll([
      HeadData.watchViolations().listen(
        (list) => setState(() => _violations = list),
        onError: (e) => setState(() => _error = e),
      ),
      // Used only to show the driver's name beside a plate.
      HeadData.watchVehicles().listen((vehicles) {
        final map = {for (final v in vehicles) v.plateKey: v.driverName};
        setState(() => _driverByPlate = map);
      }, onError: (_) {}),
    ]);
    HeadClock.now.addListener(_onTick);
    HeadNavigator.requests.addListener(_onNavigation);
  }

  @override
  void dispose() {
    HeadClock.now.removeListener(_onTick);
    HeadNavigator.requests.removeListener(_onNavigation);
    for (final s in _subs) {
      s.cancel();
    }
    _tableController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  /// Rebuild when the clock ticks so "today" moves at midnight.
  void _onTick() => setState(() {});

  /// Opened from a notification / urgent card: select that incident.
  void _onNavigation() {
    final r = HeadNavigator.requests.value;
    if (r == null || r.page != HeadPages.violations) return;
    final id = r.incidentId;

    setState(() {
      if (id == null) return;
      final match = (_violations ?? const <HeadViolation>[])
          .where((v) => v.id == id)
          .firstOrNull;
      // An older incident lives in the 14-day history, so switch to it.
      if (match != null && !isSameDay(match.time, DateTime.now())) {
        _history = true;
      }
      _selectedId = id;
      _statusFilter = null;
      _query = '';
      _searchController.clear();
      _sortIndex = null;
    });
  }

  // ---------- Data for the current view ----------

  /// Violations of today, or of the last 14 days in history mode.
  List<HeadViolation> get _inRange {
    final start = _history ? historyStart() : startOfDay(DateTime.now());
    return (_violations ?? const <HeadViolation>[])
        .where((v) => !v.time.isBefore(start))
        .toList();
  }

  List<HeadViolation> _filtered(List<HeadViolation> range) {
    var list = range
        .where((v) => _statusFilter == null || v.status == _statusFilter)
        .toList();
    list = searchItems(
      list,
      _query,
      (v) => [
        v.plate,
        v.id,
        v.type,
        v.reportedBy,
        v.detectedAreaId,
        v.assignedAreaId,
        violationLabel(v.status),
        _driverByPlate[normalizePlate(v.plate)],
      ],
    );
    return sortItems(
      list,
      _sortIndex == null ? null : _fields[_sortIndex!],
      _order,
    );
  }

  HeadViolation? _find(String? id) => (_violations ?? const <HeadViolation>[])
      .where((v) => v.id == id)
      .firstOrNull;

  void _toggleStatus(ViolationStatus? status) {
    setState(() {
      _statusFilter = _statusFilter == status ? null : status;
      _sortIndex = null;
    });
  }

  Future<void> _updateStatus(HeadViolation v, ViolationStatus newStatus) async {
    try {
      await HeadData.updateViolationStatus(v.id, newStatus);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }

  void _onHeaderSort(int column) {
    setState(() {
      if (_sortIndex == column) {
        _order = _order.isDescending
            ? SortOrder.ascending
            : SortOrder.descending;
      } else {
        _sortIndex = column;
        _order = SortOrder.ascending;
      }
    });
  }

  // ---------- Detail panels ----------

  Widget _detailPanels(HeadViolation v) {
    final driver = _driverByPlate[normalizePlate(v.plate)] ?? 'Unknown driver';
    final color = violationColor(v.status);
    final reviewTitle = switch (v.status) {
      ViolationStatus.pending => 'Awaiting review',
      ViolationStatus.inReview => 'Under review',
      ViolationStatus.resolved => 'Resolved',
    };

    return Column(
      children: [
        Panel(
          title: 'Selected incident',
          caption: v.id,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InfoBanner(
                icon: Icons.warning_amber_rounded,
                color: color,
                title: v.plate,
                text: v.type,
              ),
              const SizedBox(height: 8),
              DetailRow('Driver', driver),
              DetailRow(
                'Assigned / detected',
                '${v.assignedAreaId} → ${v.detectedAreaId}',
              ),
              DetailRow('Reported', formatStamp(v.reportedAt)),
              DetailRow('Security guard', v.reportedBy),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.action.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'GUARD NOTES',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.action,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      v.notes.isEmpty ? 'No notes from the guard.' : v.notes,
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Update status',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final s in ViolationStatus.values)
                    ChoiceChip(
                      label: Text(violationLabel(s)),
                      selected: v.status == s,
                      onSelected: (_) => _updateStatus(v, s),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Panel(
          title: 'Review history',
          child: HeadTimeline(
            entries: [
              TimelineEntry(
                'Incident submitted',
                'By ${v.reportedBy}',
                formatStamp(v.reportedAt),
              ),
              const TimelineEntry(
                'Visible to head security and driver',
                'Record saved',
                '',
              ),
              TimelineEntry(
                reviewTitle,
                '',
                '',
                state: v.status == ViolationStatus.resolved
                    ? TimelineState.done
                    : TimelineState.pending,
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return HeadPage(
        title: 'Violation Management',
        children: [
          Text(
            'Could not load violations: ${friendlyError(_error!)}',
            style: const TextStyle(color: AppColors.danger),
          ),
        ],
      );
    }
    if (_violations == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final range = _inRange;
    final filtered = _filtered(range);
    final scope = _history ? '14 days' : 'today';
    int count(ViolationStatus s) => range.where((v) => v.status == s).length;

    // Keep the selection valid: fall back to the first visible row.
    final selected =
        _find(_selectedId) ?? (filtered.isEmpty ? null : filtered.first);
    final selectedIndex = selected == null
        ? -1
        : filtered.indexWhere((v) => v.id == selected.id);

    return HeadPage(
      title: 'Violation Management',
      children: [
        StatRow(
          cards: [
            StatCard(
              icon: Icons.report_gmailerrorred_outlined,
              iconColor: AppColors.danger,
              label: 'PENDING',
              value: '${count(ViolationStatus.pending)}',
              note: scope,
              selected: _statusFilter == ViolationStatus.pending,
              onTap: () => _toggleStatus(ViolationStatus.pending),
            ),
            StatCard(
              icon: Icons.find_in_page_outlined,
              iconColor: AppColors.warning,
              label: 'IN REVIEW',
              value: '${count(ViolationStatus.inReview)}',
              note: scope,
              selected: _statusFilter == ViolationStatus.inReview,
              onTap: () => _toggleStatus(ViolationStatus.inReview),
            ),
            StatCard(
              icon: Icons.check_circle_outline,
              iconColor: AppColors.success,
              label: 'RESOLVED',
              value: '${count(ViolationStatus.resolved)}',
              note: scope,
              selected: _statusFilter == ViolationStatus.resolved,
              onTap: () => _toggleStatus(ViolationStatus.resolved),
            ),
            StatCard(
              icon: Icons.bar_chart,
              label: 'TOTAL VIOLATIONS',
              value: '${range.length}',
              note: _history ? 'last 14 days' : 'today',
              selected: _statusFilter == null,
              onTap: () => setState(() => _statusFilter = null),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            SizedBox(
              width: 360,
              child: HeadSearchField(
                controller: _searchController,
                hint: 'Search incident, plate, guard...',
                onChanged: (value) => setState(() => _query = value),
              ),
            ),
            HeadDropdown<ViolationStatus?>(
              value: _statusFilter,
              width: 160,
              items: [
                const DropdownMenuItem<ViolationStatus?>(
                  value: null,
                  child: Text('Status: All'),
                ),
                for (final s in ViolationStatus.values)
                  DropdownMenuItem<ViolationStatus?>(
                    value: s,
                    child: Text(violationLabel(s)),
                  ),
              ],
              onChanged: (value) => setState(() => _statusFilter = value),
            ),
            SortControls(
              labels: [for (final f in _fields) f.label],
              fieldIndex: _sortIndex,
              order: _order,
              onFieldChanged: (i) => setState(() => _sortIndex = i),
              onOrderChanged: (o) => setState(() => _order = o),
            ),
          ],
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final tablePanel = Panel(
              title: 'Reported violations and history',
              caption:
                  '${filtered.length} records · ${_history ? 'last 14 days' : 'today'}',
              headerAction: HeaderChipButton(
                label: _history ? 'Back to today' : '14-day history',
                icon: _history ? Icons.today_outlined : Icons.history,
                active: _history,
                onTap: () => setState(() => _history = !_history),
              ),
              child: LayoutBuilder(
                builder: (context, tableConstraints) {
                  final tableWidth = tableConstraints.maxWidth < 800
                      ? 800.0
                      : tableConstraints.maxWidth;

                  return Scrollbar(
                    controller: _tableController,
                    thumbVisibility: true,
                    scrollbarOrientation: ScrollbarOrientation.bottom,
                    child: SingleChildScrollView(
                      controller: _tableController,
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.only(bottom: 12),
                      child: SizedBox(
                        width: tableWidth,
                        child: HeadTable(
                          columns: const [
                            HeadColumn('Incident / vehicle', flex: 3),
                            HeadColumn('Violation', flex: 2),
                            HeadColumn('Date / time', flex: 2),
                            HeadColumn('Location', flex: 2),
                            HeadColumn('Reported by', flex: 2),
                            HeadColumn('Status', flex: 2),
                          ],
                          sortColumn: _sortIndex,
                          sortAscending: !_order.isDescending,
                          onSort: _onHeaderSort,
                          selectedIndex: selectedIndex >= 0
                              ? selectedIndex
                              : null,
                          onRowTap: (i) =>
                              setState(() => _selectedId = filtered[i].id),
                          emptyText: _history
                              ? 'No violations match in the last 14 days.'
                              : 'No violations match today.',
                          rows: [
                            for (final v in filtered)
                              [
                                TwoLineCell(v.plate, v.id),
                                Text(
                                  v.type,
                                  style: const TextStyle(fontSize: 13),
                                ),
                                Text(
                                  formatStamp(v.reportedAt),
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                                Text(v.detectedAreaId, style: monoStyle),
                                Text(
                                  v.reportedBy,
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                                StatusPill(
                                  label: violationLabel(v.status),
                                  color: violationColor(v.status),
                                ),
                              ],
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            );

            final detailPanel = selected == null
                ? const Panel(
                    title: 'Selected incident',
                    child: Text('Select a violation from the list.'),
                  )
                : _detailPanels(selected);

            if (constraints.maxWidth < 900) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [tablePanel, const SizedBox(height: 16), detailPanel],
              );
            }

            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: tablePanel),
                const SizedBox(width: 16),
                Expanded(flex: 2, child: detailPanel),
              ],
            );
          },
        ),
      ],
    );
  }
}
