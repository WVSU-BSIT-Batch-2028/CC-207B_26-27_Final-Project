import 'dart:async';

import 'package:flutter/material.dart';
import 'package:websupark/screens/head_security/head_data.dart';
import 'package:websupark/screens/head_security/head_models.dart';
import 'package:websupark/screens/head_security/head_navigation.dart';
import 'package:websupark/screens/head_security/head_table_tools.dart';
import 'package:websupark/screens/head_security/head_widgets.dart';
import 'package:websupark/theme/app_colors.dart';

/// Which stat card is acting as the table filter.
enum YellowCard { all, active, exited, longest }

class YellowPassScreen extends StatefulWidget {
  const YellowPassScreen({super.key});

  @override
  State<YellowPassScreen> createState() => _YellowPassScreenState();
}

class _YellowPassScreenState extends State<YellowPassScreen> {
  final TextEditingController _searchController = TextEditingController();
  StreamSubscription<List<HeadVehicle>>? _sub;

  List<HeadVehicle>? _vehicles; // every registered vehicle (live)
  Object? _error;

  YellowCard _card = YellowCard.all;
  String _query = '';
  int? _sortIndex;
  SortOrder _order = SortOrder.ascending;
  String? _selectedId;

  // Sort choices (index = position in this list).
  static final List<SortField<HeadVehicle>> _fields = [
    SortField('Plate number', (v) => v.plate),
    SortField('Driver', (v) => v.driverName),
    SortField('Pass number', (v) => v.passNumber),
    SortField('Purpose', (v) => v.purpose ?? ''),
    SortField('Entry', (v) => v.enteredAt),
    SortField('Exit', (v) => v.exitedAt),
    SortField('Duration', (v) => v.stay),
    SortField('Status', (v) => _statusOf(v).$1),
  ];

  /// (label, color) of a Yellow-pass vehicle.
  static (String, Color) _statusOf(HeadVehicle v) {
    if (v.isInside) return ('Inside', AppColors.warning);
    if (!v.sessionActive && v.enteredAt != null && v.exitedAt != null) {
      return ('Exited', AppColors.success);
    }
    return ('Not yet entered', AppColors.textMuted);
  }

  @override
  void initState() {
    super.initState();
    HeadClock.ensureStarted();
    // This is the SAME live join the Vehicle Lists page uses, so every
    // add / edit / delete there appears here immediately.
    _sub = HeadData.watchVehicles().listen(
      (list) => setState(() => _vehicles = list),
      onError: (e) => setState(() => _error = e),
    );
    HeadClock.now.addListener(_onTick); // keeps durations counting up live
    HeadNavigator.requests.addListener(_onNavigation);
  }

  @override
  void dispose() {
    HeadClock.now.removeListener(_onTick);
    HeadNavigator.requests.removeListener(_onNavigation);
    _sub?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onTick() => setState(() {});

  void _onNavigation() {
    final r = HeadNavigator.requests.value;
    if (r == null || r.page != HeadPages.yellowPass) return;
    setState(() {
      _card = YellowCard.all;
      _query = r.query ?? '';
      _searchController.text = _query;
      _sortIndex = null;
    });
  }

  void _pickCard(YellowCard card) {
    setState(() {
      _card = _card == card ? YellowCard.all : card;
      if (_card == YellowCard.longest) {
        _sortIndex = 6; // Duration
        _order = SortOrder.descending;
      } else {
        _sortIndex = null;
      }
    });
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

  List<HeadVehicle> _visible(List<HeadVehicle> yellow) {
    var list = yellow.where((v) {
      return switch (_card) {
        YellowCard.all || YellowCard.longest => true,
        YellowCard.active => v.isInside,
        YellowCard.exited => !v.sessionActive && v.exitedAt != null,
      };
    }).toList();

    list = searchItems(
      list,
      _query,
      (v) => [
        v.plate,
        v.driverName,
        v.passNumber,
        v.purpose,
        v.makeModel,
        _statusOf(v).$1,
      ],
    );

    return sortItems(
      list,
      _sortIndex == null ? null : _fields[_sortIndex!],
      _order,
    );
  }

  String _durationText(HeadVehicle v) =>
      v.stay == null ? '-' : formatDuration(v.stay!);

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return HeadPage(
        title: 'Yellow Pass Monitoring',
        children: [
          Text(
            'Could not load yellow passes: ${friendlyError(_error!)}',
            style: const TextStyle(color: AppColors.danger),
          ),
        ],
      );
    }
    if (_vehicles == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final yellow = _vehicles!.where((v) => v.isYellow).toList();
    final active = yellow.where((v) => v.isInside).length;
    final exited = yellow
        .where((v) => !v.sessionActive && v.exitedAt != null)
        .length;
    final stays = yellow.map((v) => v.stay).whereType<Duration>();
    final longest = stays.isEmpty
        ? Duration.zero
        : stays.reduce((a, b) => a > b ? a : b);

    final list = _visible(yellow);
    final selected =
        list.where((v) => v.vehicleId == _selectedId).firstOrNull ??
        (list.isEmpty ? null : list.first);
    final selectedIndex = selected == null
        ? -1
        : list.indexWhere((v) => v.vehicleId == selected.vehicleId);

    final tablePanel = Panel(
      title: 'Yellow pass records',
      caption: '$active active · ${yellow.length} total',
      child: LayoutBuilder(
        builder: (context, c) {
          final width = c.maxWidth < 900 ? 900.0 : c.maxWidth;

          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: width,
              child: HeadTable(
                columns: const [
                  HeadColumn('Vehicle / pass', flex: 3),
                  HeadColumn('Driver', flex: 3),
                  HeadColumn('Purpose', flex: 3),
                  HeadColumn('Entry', flex: 3),
                  HeadColumn('Exit', flex: 3),
                  HeadColumn('Duration', flex: 2),
                  HeadColumn('Status', flex: 3),
                ],
                // table column -> sort field
                sortColumn: switch (_sortIndex) {
                  0 => 0,
                  1 => 1,
                  3 => 2,
                  4 => 3,
                  5 => 4,
                  6 => 5,
                  7 => 6,
                  _ => null,
                },
                sortAscending: !_order.isDescending,
                onSort: (col) => _onHeaderSort(const [0, 1, 3, 4, 5, 6, 7][col]),
                selectedIndex: selectedIndex >= 0 ? selectedIndex : null,
                onRowTap: (i) => setState(() => _selectedId = list[i].vehicleId),
                emptyText: yellow.isEmpty
                    ? 'No Yellow pass vehicles yet. Add one in Vehicle Lists.'
                    : 'No records match your search.',
                rows: [
                  for (final v in list)
                    [
                      TwoLineCell(v.plate, 'Pass ${v.passNumber}', mono: true),
                      Text(v.driverName, style: const TextStyle(fontSize: 13)),
                      Text(
                        (v.purpose ?? '').isEmpty ? '-' : v.purpose!,
                        style: const TextStyle(fontSize: 13),
                      ),
                      Text(
                        v.enteredAt == null ? '-' : formatStamp(v.enteredAt),
                        style: const TextStyle(fontSize: 12.5),
                      ),
                      Text(
                        v.sessionActive || v.exitedAt == null
                            ? '-'
                            : formatStamp(v.exitedAt),
                        style: const TextStyle(fontSize: 12.5),
                      ),
                      Text(_durationText(v), style: monoStyle),
                      StatusPill(
                        label: _statusOf(v).$1,
                        color: _statusOf(v).$2,
                      ),
                    ],
                ],
              ),
            ),
          );
        },
      ),
    );

    Widget detail() {
      final sel = selected;
      if (sel == null) {
        return const Panel(
          title: 'Selected yellow pass',
          child: Text('Select a record from the list.'),
        );
      }
      final isInside = sel.sessionActive;

      return Column(
        children: [
          Panel(
            title: 'Selected yellow pass',
            caption: 'Pass ${sel.passNumber}',
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.warning,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Text(
                        'YP',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      sel.plate,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                DetailRow('Driver', sel.driverName),
                DetailRow('Purpose', (sel.purpose ?? '').isEmpty ? '-' : sel.purpose!),
                DetailRow('Entry', sel.enteredAt == null ? '-' : formatStamp(sel.enteredAt)),
                DetailRow(
                  'Exit',
                  isInside
                      ? 'Not yet'
                      : sel.exitedAt == null
                      ? '-'
                      : formatStamp(sel.exitedAt),
                ),
                DetailRow('Duration', _durationText(sel)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Panel(
            title: 'Entry to exit timeline',
            caption: isInside ? 'Live' : null,
            child: HeadTimeline(
              entries: [
                if (sel.enteredAt == null)
                  const TimelineEntry(
                    'Waiting for entry',
                    'The guard has not recorded an entry yet',
                    '-',
                    state: TimelineState.pending,
                  )
                else
                  TimelineEntry(
                    'Entry recorded',
                    'Pass ${sel.passNumber}',
                    formatTime(sel.enteredAt!),
                  ),
                if (sel.enteredAt != null)
                  isInside
                      ? TimelineEntry(
                          'Exit not yet recorded',
                          'Inside for ${_durationText(sel)} so far',
                          '-',
                          state: TimelineState.pending,
                        )
                      : TimelineEntry(
                          'Exit recorded',
                          'Total stay ${_durationText(sel)}',
                          sel.exitedAt == null ? '-' : formatTime(sel.exitedAt!),
                        ),
              ],
            ),
          ),
        ],
      );
    }

    return HeadPage(
      title: 'Yellow Pass Monitoring',
      children: [
        StatRow(
          cards: [
            StatCard(
              icon: Icons.confirmation_number_outlined,
              iconColor: AppColors.warning,
              label: 'ACTIVE YELLOW PASSES',
              value: '$active',
              note: 'inside campus',
              selected: _card == YellowCard.active,
              onTap: () => _pickCard(YellowCard.active),
            ),
            StatCard(
              icon: Icons.logout,
              iconColor: AppColors.success,
              label: 'EXITED',
              value: '$exited',
              selected: _card == YellowCard.exited,
              onTap: () => _pickCard(YellowCard.exited),
            ),
            StatCard(
              icon: Icons.timer_outlined,
              label: 'LONGEST STAY',
              value: formatDuration(longest),
              selected: _card == YellowCard.longest,
              onTap: () => _pickCard(YellowCard.longest),
            ),
          ],
        ),
        const SizedBox(height: 16),
        const InfoBanner(
          icon: Icons.info_outline,
          color: AppColors.warning,
          text:
              'Duration is calculated from the entry and exit scans. No time limit is enforced, so a long stay is not a violation.',
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            SizedBox(
              width: 320,
              child: HeadSearchField(
                controller: _searchController,
                hint: 'Search plate, driver, pass, purpose...',
                onChanged: (value) => setState(() => _query = value),
              ),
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
            if (constraints.maxWidth < 900) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [tablePanel, const SizedBox(height: 16), detail()],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: tablePanel),
                const SizedBox(width: 16),
                Expanded(flex: 2, child: detail()),
              ],
            );
          },
        ),
      ],
    );
  }
}