import 'dart:async';

import 'package:flutter/material.dart';
import 'package:websupark/screens/head_security/head_data.dart';
import 'package:websupark/screens/head_security/head_models.dart';
import 'package:websupark/screens/head_security/head_navigation.dart';
import 'package:websupark/screens/head_security/head_table_tools.dart';
import 'package:websupark/screens/head_security/head_widgets.dart';
import 'package:websupark/services/app_services.dart';
import 'package:websupark/theme/app_colors.dart';

enum OutsideCard { all, onSite, enteredToday, exitedToday }

class OutsideVehiclesScreen extends StatefulWidget {
  const OutsideVehiclesScreen({super.key});

  @override
  State<OutsideVehiclesScreen> createState() => _OutsideVehiclesScreenState();
}

class _OutsideVehiclesScreenState extends State<OutsideVehiclesScreen> {
  final TextEditingController _searchController = TextEditingController();
  StreamSubscription<List<OutsideRecord>>? _sub;

  List<OutsideRecord>? _records; // live
  Object? _error;

  OutsideCard _card = OutsideCard.all;
  String _query = '';
  int? _sortIndex;
  SortOrder _order = SortOrder.ascending;
  String? _selectedId;

  static final List<SortField<OutsideRecord>> _fields = [
    SortField('Plate number', (r) => r.plate),
    SortField('Type', (r) => r.category),
    SortField('Purpose', (r) => r.purpose),
    SortField('Destination', (r) => r.destination),
    SortField('Entry', (r) => r.entryAt),
    SortField('Exit', (r) => r.exitAt),
    SortField('Duration', (r) => r.duration),
    SortField('Status', (r) => r.onSite ? 'On site' : 'Exited'),
  ];

  @override
  void initState() {
    super.initState();
    HeadClock.ensureStarted();
    // Same collection the Vehicle Lists "Outside vehicles" table edits.
    _sub = HeadData.watchOutside().listen(
      (list) => setState(() => _records = list),
      onError: (e) => setState(() => _error = e),
    );
    HeadClock.now.addListener(_onTick);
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
    if (r == null || r.page != HeadPages.outside) return;
    setState(() {
      _card = OutsideCard.all;
      _query = r.query ?? '';
      _searchController.text = _query;
      _sortIndex = null;
    });
  }

  bool _enteredToday(OutsideRecord r) =>
      r.entryAt != null && isSameDay(r.entryAt!, DateTime.now());

  bool _exitedToday(OutsideRecord r) =>
      r.exitAt != null && isSameDay(r.exitAt!, DateTime.now());

  void _pickCard(OutsideCard card) {
    setState(() {
      _card = _card == card ? OutsideCard.all : card;
      _sortIndex = null;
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

  List<OutsideRecord> _visible(List<OutsideRecord> all) {
    var list = all.where((r) {
      return switch (_card) {
        // Default view: today's records plus anything still on site.
        OutsideCard.all => _enteredToday(r) || _exitedToday(r) || r.onSite,
        OutsideCard.onSite => r.onSite,
        OutsideCard.enteredToday => _enteredToday(r),
        OutsideCard.exitedToday => _exitedToday(r),
      };
    }).toList();

    list = searchItems(
      list,
      _query,
      (r) => [r.plate, r.category, r.purpose, r.destination],
    );

    return sortItems(
      list,
      _sortIndex == null ? null : _fields[_sortIndex!],
      _order,
    );
  }

  String _duration(OutsideRecord r) =>
      r.duration == null ? '-' : formatDuration(r.duration!);

  Future<void> _recordExit(OutsideRecord r) async {
    try {
      await AppServices.parking.recordOutsideVehicleExit(r.id);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return HeadPage(
        title: 'Outside Vehicles',
        children: [
          Text(
            'Could not load outside vehicles: ${friendlyError(_error!)}',
            style: const TextStyle(color: AppColors.danger),
          ),
        ],
      );
    }
    if (_records == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final all = _records!;
    final onSite = all.where((r) => r.onSite).length;
    final enteredToday = all.where(_enteredToday).length;
    final exitedToday = all.where(_exitedToday).length;

    final list = _visible(all);
    final selected =
        list.where((r) => r.id == _selectedId).firstOrNull ??
        (list.isEmpty ? null : list.first);
    final selectedIndex = selected == null
        ? -1
        : list.indexWhere((r) => r.id == selected.id);

    final tablePanel = Panel(
      title: 'Entry and exit activity',
      caption: '${list.length} records',
      child: LayoutBuilder(
        builder: (context, c) {
          final width = c.maxWidth < 900 ? 900.0 : c.maxWidth;
          // table column -> sort field
          const colToField = [0, 2, 3, 4, 5, 6, 7];

          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: width,
              child: HeadTable(
                columns: const [
                  HeadColumn('Vehicle / type', flex: 3),
                  HeadColumn('Purpose', flex: 3),
                  HeadColumn('Destination', flex: 3),
                  HeadColumn('Entry', flex: 3),
                  HeadColumn('Exit', flex: 3),
                  HeadColumn('Duration', flex: 2),
                  HeadColumn('Status', flex: 2),
                ],
                sortColumn: _sortIndex == null
                    ? null
                    : !colToField.contains(_sortIndex!)
                    ? null
                    : colToField.indexOf(_sortIndex!),
                sortAscending: !_order.isDescending,
                onSort: (col) => _onHeaderSort(colToField[col]),
                selectedIndex: selectedIndex >= 0 ? selectedIndex : null,
                onRowTap: (i) => setState(() => _selectedId = list[i].id),
                emptyText: 'No outside vehicle records match.',
                rows: [
                  for (final r in list)
                    [
                      TwoLineCell(r.plate, r.category, mono: true),
                      Text(r.purpose, style: const TextStyle(fontSize: 13)),
                      Text(r.destination, style: const TextStyle(fontSize: 13)),
                      Text(
                        formatStamp(r.entryAt),
                        style: const TextStyle(fontSize: 12.5),
                      ),
                      Text(
                        r.exitAt == null ? '-' : formatStamp(r.exitAt),
                        style: const TextStyle(fontSize: 12.5),
                      ),
                      Text(_duration(r), style: monoStyle),
                      r.onSite
                          ? const StatusPill(
                              label: 'On site',
                              color: AppColors.action,
                            )
                          : const StatusPill(
                              label: 'Exited',
                              color: AppColors.textMuted,
                            ),
                    ],
                ],
              ),
            ),
          );
        },
      ),
    );

    Widget details() {
      final sel = selected;
      if (sel == null) {
        return const Panel(
          title: 'Selected record',
          child: Text('Select a record from the list.'),
        );
      }

      return Column(
        children: [
          Panel(
            title: 'Selected record',
            caption: sel.onSite ? 'Monitored' : 'Exited',
            child: Column(
              children: [
                Row(
                  children: [
                    const IconTile(icon: Icons.local_shipping_outlined),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TwoLineCell(sel.plate, sel.category, mono: true),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                DetailRow('Purpose', sel.purpose),
                DetailRow('Destination', sel.destination),
                DetailRow('Entry', formatStamp(sel.entryAt)),
                DetailRow(
                  'Exit',
                  sel.onSite ? 'Not yet' : formatStamp(sel.exitAt),
                ),
                DetailRow('Duration', _duration(sel)),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: sel.onSite ? () => _recordExit(sel) : null,
                  icon: const Icon(Icons.logout, size: 18),
                  label: const Text('Record exit'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Panel(
            title: 'Live activity',
            caption: sel.onSite ? 'Live' : null,
            child: HeadTimeline(
              entries: [
                TimelineEntry(
                  'Entry recorded',
                  sel.destination,
                  sel.entryAt == null ? '-' : formatTime(sel.entryAt!),
                ),
                sel.onSite
                    ? TimelineEntry(
                        'Still on site',
                        'On site for ${_duration(sel)} so far',
                        '-',
                        state: TimelineState.pending,
                      )
                    : TimelineEntry(
                        'Exit recorded',
                        'Total stay ${_duration(sel)}',
                        sel.exitAt == null ? '-' : formatTime(sel.exitAt!),
                      ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const InfoBanner(
            icon: Icons.info_outline,
            color: AppColors.warning,
            text:
                'If the destination or purpose cannot be verified, '
                'request a field check. Do not create a violation '
                'automatically.',
          ),
        ],
      );
    }

    return HeadPage(
      title: 'Outside Vehicles',
      children: [
        StatRow(
          cards: [
            StatCard(
              icon: Icons.local_shipping_outlined,
              label: 'CURRENTLY ON SITE',
              value: '$onSite',
              note: 'temporary vehicles',
              selected: _card == OutsideCard.onSite,
              onTap: () => _pickCard(OutsideCard.onSite),
            ),
            StatCard(
              icon: Icons.login,
              iconColor: AppColors.success,
              label: 'ENTERED TODAY',
              value: '$enteredToday',
              selected: _card == OutsideCard.enteredToday,
              onTap: () => _pickCard(OutsideCard.enteredToday),
            ),
            StatCard(
              icon: Icons.logout,
              iconColor: AppColors.textMuted,
              label: 'EXITED TODAY',
              value: '$exitedToday',
              selected: _card == OutsideCard.exitedToday,
              onTap: () => _pickCard(OutsideCard.exitedToday),
            ),
          ],
        ),
        const SizedBox(height: 16),
        const InfoBanner(
          icon: Icons.shield_outlined,
          color: AppColors.action,
          text: 'Outside or unregistered vehicles are monitored as temporary access records. They are not automatically classified as violations.',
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
                hint: 'Search plate, type, purpose, destination...',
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
                children: [tablePanel, const SizedBox(height: 16), details()],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: tablePanel),
                const SizedBox(width: 16),
                Expanded(flex: 2, child: details()),
              ],
            );
          },
        ),
      ],
    );
  }
}
