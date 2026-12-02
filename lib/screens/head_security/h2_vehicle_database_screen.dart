import 'dart:async';

import 'package:flutter/material.dart';
import 'package:websupark/data/sample_parking_areas.dart';
import 'package:websupark/repositories/firestore_parking_repository.dart';
import 'package:websupark/screens/head_security/head_data.dart';
import 'package:websupark/screens/head_security/head_models.dart';
import 'package:websupark/screens/head_security/head_navigation.dart';
import 'package:websupark/screens/head_security/head_sample_data.dart';
import 'package:websupark/screens/head_security/head_table_tools.dart';
import 'package:websupark/screens/head_security/head_widgets.dart';
import 'package:websupark/screens/head_security/vehicle_form_dialog.dart';
import 'package:websupark/models/pass_type.dart';
import 'package:websupark/services/app_services.dart';
import 'package:websupark/theme/app_colors.dart';
import 'package:websupark/utils/validators.dart';

/// Which table is shown.
/// assignment = vehicles with a parking privilege (area + slot),
/// yellow     = Yellow-pass vehicles ("Without parking privilege"),
/// outside    = outside / temporary vehicles.
enum VehicleTableType { assignment, yellow, outside }

/// Which stat card is acting as the table filter.
enum VehicleCard { all, inside, expiring, expired }

/// Entry-status filter. There is no "Outside" status: a vehicle that is not
/// on campus simply has no entry status.
enum EntryFilter {
  all('Entry status: All'),
  authorized('Inside · Authorized'),
  mismatch('Inside · Mismatch'),
  expired('Expired');

  const EntryFilter(this.label);
  final String label;
}

class VehicleDatabaseScreen extends StatefulWidget {
  const VehicleDatabaseScreen({super.key});

  @override
  State<VehicleDatabaseScreen> createState() => _VehicleDatabaseScreenState();
}

class _VehicleDatabaseScreenState extends State<VehicleDatabaseScreen> {
  final ScrollController _tableController = ScrollController();
  final TextEditingController _searchController = TextEditingController();

  // Live data (null = still loading).
  List<HeadVehicle>? _vehicles;
  List<HeadViolation> _violations = const [];
  List<OutsideRecord>? _outside;
  List<ParkingSlot> _slots = const []; // live parking slots
  Object? _error;
  final List<StreamSubscription<dynamic>> _subs = [];

  // Screen state.
  VehicleTableType _tableType = VehicleTableType.assignment;
  VehicleCard _card = VehicleCard.all;
  EntryFilter _entryFilter = EntryFilter.all;
  bool _notInside = false; // set by "Vehicles outside" on the Overview
  PassType? _passType; // null = all pass types
  String _query = '';
  int? _sortIndex;
  SortOrder _order = SortOrder.ascending;
  String? _selectedVehicleId;
  String? _selectedOutsideId;

  @override
  void initState() {
    super.initState();
    _subs.addAll([
      HeadData.watchVehicles().listen(
        (v) => setState(() => _vehicles = v),
        onError: (e) => setState(() => _error = e),
      ),
      HeadData.watchViolations().listen(
        (v) => setState(() => _violations = v),
        onError: (e) => setState(() => _error = e),
      ),
      HeadData.watchOutside().listen(
        (v) => setState(() => _outside = v),
        onError: (e) => setState(() => _error = e),
      ),
      AppServices.parking.watchAllSlots().listen(
        (v) => setState(() => _slots = v),
        onError: (_) {},
      ),
    ]);
    HeadNavigator.requests.addListener(_onNavigation);
  }

  @override
  void dispose() {
    HeadNavigator.requests.removeListener(_onNavigation);
    for (final s in _subs) {
      s.cancel();
    }
    _tableController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  /// Other pages can open this one with a search text or a filter.
  void _onNavigation() {
    final r = HeadNavigator.requests.value;
    if (r == null || r.page != HeadPages.vehicles) return;
    setState(() {
      _tableType = VehicleTableType.assignment;
      _card = r.filter == 'inside' ? VehicleCard.inside : VehicleCard.all;
      _entryFilter = EntryFilter.all;
      _notInside = r.filter == 'outside';
      _passType = null;
      _query = r.query ?? '';
      _searchController.text = _query;
      _sortIndex = null;
    });
  }

  // ---------- Status helpers ----------

  Set<String> get _openViolationPlates => {
    for (final v in _violations)
      if (v.status != ViolationStatus.resolved) normalizePlate(v.plate),
  };

  /// Scanned inside the campus (same rule as the Central Overview).
  bool _isIn(HeadVehicle v) => isVehicleInside(v, parkedVehicleIds(_slots));

  EntryState _stateOf(HeadVehicle v, Set<String> openPlates) {
    if (v.expired) return EntryState.expired;
    if (!_isIn(v)) return EntryState.outside;
    return openPlates.contains(v.plateKey)
        ? EntryState.mismatch
        : EntryState.authorized;
  }

  (String, Color) _pill(EntryState s) => switch (s) {
    EntryState.authorized => ('Inside · Authorized', AppColors.success),
    EntryState.mismatch => ('Inside · Mismatch', AppColors.warning),
    EntryState.outside => ('—', AppColors.textMuted),
    EntryState.expired => ('Expired', AppColors.danger),
  };

  // ---------- Sort fields ----------

  /// Sort choices of the Parking Assignment table (index = position).
  List<SortField<HeadVehicle>> get _assignmentSortFields => [
    SortField('Driver', (v) => v.driverName),
    SortField('Plate number', (v) => v.plate),
    SortField('Pass number', (v) => v.passNumber),
    SortField('Pass type', (v) => v.passType?.label),
    SortField('Assigned area', (v) => v.assignedAreaId),
    SortField('Assigned slot', (v) => v.assignedSlot),
    SortField('Expiration', (v) => v.validUntil),
    SortField('Entry status', (v) => _pill(_stateOf(v, _openViolationPlates)).$1),
    SortField('Last activity', (v) => v.lastActivityAt),
  ];

  /// Sort choices of the Yellow Pass Vehicles table.
  List<SortField<HeadVehicle>> get _yellowSortFields => [
    SortField('Driver', (v) => v.driverName),
    SortField('Plate number', (v) => v.plate),
    SortField('Pass number', (v) => v.passNumber),
    SortField('Purpose', (v) => v.purpose ?? ''),
    SortField('Expiration', (v) => v.validUntil),
    SortField('Entry status', (v) => _pill(_stateOf(v, _openViolationPlates)).$1),
    SortField('Last activity', (v) => v.lastActivityAt),
  ];

  List<SortField<HeadVehicle>> get _vehicleSortFields =>
      _tableType == VehicleTableType.yellow
      ? _yellowSortFields
      : _assignmentSortFields;

  List<SortField<OutsideRecord>> get _outsideSortFields => [
    SortField('Plate number', (r) => r.plate),
    SortField('Type', (r) => r.category),
    SortField('Purpose', (r) => r.purpose),
    SortField('Destination', (r) => r.destination),
    SortField('Entry', (r) => r.entryAt),
    SortField('Exit', (r) => r.exitAt),
  ];

  // ---------- Filtering pipeline ----------

  List<HeadVehicle> _visibleVehicles() {
    // Yellow-pass vehicles and parking vehicles live in separate tables.
    final wantYellow = _tableType == VehicleTableType.yellow;
    final all = (_vehicles ?? const <HeadVehicle>[])
        .where((v) => v.isYellow == wantYellow)
        .toList();

    final openPlates = _openViolationPlates;
    var list = all.where((v) {
      final okCard = switch (_card) {
        VehicleCard.all => true,
        VehicleCard.inside => _isIn(v),
        VehicleCard.expiring => v.expiringSoon,
        VehicleCard.expired => v.expired,
      };
      final state = _stateOf(v, openPlates);
      final okEntry = switch (_entryFilter) {
        EntryFilter.all => true,
        EntryFilter.authorized => state == EntryState.authorized,
        EntryFilter.mismatch => state == EntryState.mismatch,
        EntryFilter.expired => state == EntryState.expired,
      };
      final okNotInside = !_notInside || !_isIn(v);
      final okType = _passType == null || v.passType == _passType;
      return okCard && okEntry && okType && okNotInside;
    }).toList();

    list = searchItems(
      list,
      _query,
      (v) => [
        v.driverName,
        v.plate,
        v.passNumber,
        v.makeModel,
        v.color,
        v.mobile,
        v.assignedAreaId,
        v.assignedSlot,
        v.passType?.label,
        v.purpose,
      ],
    );

    return sortItems(
      list,
      _sortIndex == null ? null : _vehicleSortFields[_sortIndex!],
      _order,
    );
  }

  List<OutsideRecord> _visibleOutside() {
    // The "Currently inside" card keeps only outside vehicles still on site.
    final base = (_outside ?? const <OutsideRecord>[])
        .where((r) => _card != VehicleCard.inside || r.onSite)
        .toList();
    final list = searchItems(
      base,
      _query,
      (r) => [r.plate, r.category, r.purpose, r.destination],
    );
    return sortItems(
      list,
      _sortIndex == null ? null : _outsideSortFields[_sortIndex!],
      _order,
    );
  }

  // ---------- Actions ----------

  void _snack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  void _pickCard(VehicleCard card) {
    setState(() {
      // "Currently inside" also covers outside vehicles, so it may stay on
      // that tab; the other cards only describe registered vehicles.
      if (_tableType == VehicleTableType.outside &&
          card != VehicleCard.inside) {
        _tableType = VehicleTableType.assignment;
      }
      // Tapping the active card again clears the filter.
      _card = _card == card ? VehicleCard.all : card;
      _entryFilter = EntryFilter.all;
      _notInside = false;
      if (_card == VehicleCard.expiring) {
        // Soonest expiry first (Expiration is field 4 in the yellow table
        // and field 6 in the parking-assignment table).
        _sortIndex = _tableType == VehicleTableType.yellow ? 4 : 6;
        _order = SortOrder.ascending;
      } else {
        _sortIndex = null;
      }
    });
  }

  void _setTableType(VehicleTableType type) {
    setState(() {
      _tableType = type;
      _sortIndex = null;
      _order = SortOrder.ascending;
    });
  }

  void _onHeaderSort(int column, Map<int, int> columnToField) {
    final field = columnToField[column];
    if (field == null) return;
    setState(() {
      if (_sortIndex == field) {
        _order = _order.isDescending ? SortOrder.ascending : SortOrder.descending;
      } else {
        _sortIndex = field;
        _order = SortOrder.ascending;
      }
    });
  }

  Future<void> _addOrEdit({HeadVehicle? vehicle, OutsideRecord? outside}) async {
    final bool? saved;
    if (_tableType == VehicleTableType.outside) {
      saved = await showDialog<bool>(
        context: context,
        builder: (_) => OutsideFormDialog(existing: outside),
      );
    } else {
      saved = await showDialog<bool>(
        context: context,
        builder: (_) => VehicleFormDialog(
          all: _vehicles ?? const [],
          existing: vehicle,
          // Editing keeps the vehicle's own kind; "Add" follows the open tab.
          kind: vehicle != null
              ? (vehicle.isYellow ? VehicleKind.yellow : VehicleKind.parking)
              : (_tableType == VehicleTableType.yellow
                    ? VehicleKind.yellow
                    : VehicleKind.parking),
        ),
      );
    }
    if (saved == true) _snack('Saved.');
  }

  Future<bool> _confirm(String title, String message) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _deleteVehicle(HeadVehicle v) async {
    if (!await _confirm(
      'Delete vehicle?',
      'Delete ${v.plate} (${v.driverName}) and its pass ${v.passNumber}? This cannot be undone.',
    )) {
      return;
    }
    try {
      await HeadData.deleteVehicle(v);
      if (_selectedVehicleId == v.vehicleId) {
        setState(() => _selectedVehicleId = null);
      }
      _snack('${v.plate} deleted.');
    } catch (e) {
      _snack(friendlyError(e));
    }
  }

  Future<void> _deleteOutside(OutsideRecord r) async {
    if (!await _confirm('Delete record?', 'Delete the record for ${r.plate}?')) {
      return;
    }
    try {
      await HeadData.deleteOutside(r.id);
      if (_selectedOutsideId == r.id) {
        setState(() => _selectedOutsideId = null);
      }
      _snack('${r.plate} deleted.');
    } catch (e) {
      _snack(friendlyError(e));
    }
  }

  // ---------- Small widgets ----------

  Widget _actionButtons({
    required VoidCallback onEdit,
    required VoidCallback onDelete,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Edit',
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.edit_outlined, size: 18),
          onPressed: onEdit,
        ),
        IconButton(
          tooltip: 'Delete',
          visualDensity: VisualDensity.compact,
          icon: const Icon(
            Icons.delete_outline,
            size: 18,
            color: AppColors.danger,
          ),
          onPressed: onDelete,
        ),
      ],
    );
  }

  Widget _statusGuide() {
    Widget item(String label, Color color, String text) => SizedBox(
      width: 300,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          StatusPill(label: label, color: color),
          const SizedBox(height: 6),
          Text(
            text,
            style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
          ),
        ],
      ),
    );

    return Panel(
      title: 'Entry status guide',
      child: Wrap(
        spacing: 24,
        runSpacing: 14,
        children: [
          item(
            'Inside · Authorized',
            AppColors.success,
            'On campus with a valid pass and no open violation.',
          ),
          item(
            'Inside · Mismatch',
            AppColors.warning,
            'On campus, but there is an open violation, such as parking outside the assigned area.',
          ),
          item(
            'Expired',
            AppColors.danger,
            'The pass validity date has passed. The pass must be renewed before entry.',
          ),
        ],
      ),
    );
  }

  Widget _toolbar() {
    final outside = _tableType == VehicleTableType.outside;
    final yellow = _tableType == VehicleTableType.yellow;
    final fields = outside
        ? _outsideSortFields.map((f) => f.label).toList()
        : _vehicleSortFields.map((f) => f.label).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SegmentedButton<VehicleTableType>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: VehicleTableType.assignment,
                  icon: Icon(Icons.local_parking, size: 18),
                  label: Text('Parking Assignment'),
                ),
                ButtonSegment(
                  value: VehicleTableType.yellow,
                  icon: Icon(Icons.confirmation_number_outlined, size: 18),
                  label: Text('Yellow Pass Vehicles'),
                ),
                ButtonSegment(
                  value: VehicleTableType.outside,
                  icon: Icon(Icons.local_shipping_outlined, size: 18),
                  label: Text('Outside vehicles'),
                ),
              ],
              selected: {_tableType},
              onSelectionChanged: (s) => _setTableType(s.first),
            ),
            FilledButton.icon(
              onPressed: _addOrEdit,
              icon: const Icon(Icons.add, size: 18),
              label: Text(
                outside
                    ? 'Add outside vehicle'
                    : yellow
                    ? 'Add yellow pass vehicle'
                    : 'Add vehicle',
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            SizedBox(
              width: 280,
              child: HeadSearchField(
                controller: _searchController,
                hint: outside
                    ? 'Search plate, type, purpose...'
                    : 'Search plate, driver, pass, area...',
                onChanged: (value) => setState(() => _query = value),
              ),
            ),
            if (!outside) ...[
              HeadDropdown<EntryFilter>(
                value: _entryFilter,
                width: 210,
                items: [
                  for (final f in EntryFilter.values)
                    DropdownMenuItem(value: f, child: Text(f.label)),
                ],
                onChanged: (value) =>
                    setState(() => _entryFilter = value ?? EntryFilter.all),
              ),
              if (_notInside)
                InputChip(
                  label: const Text('Not inside the campus'),
                  onDeleted: () => setState(() => _notInside = false),
                ),
              if (!yellow)
                HeadDropdown<PassType?>(
                  value: _passType,
                  width: 240,
                  items: [
                    const DropdownMenuItem<PassType?>(
                      value: null,
                      child: Text('All pass types'),
                    ),
                    for (final t in PassType.values)
                      if (t.hasParkingPrivilege)
                        DropdownMenuItem<PassType?>(
                          value: t,
                          child: Text(t.label, overflow: TextOverflow.ellipsis),
                        ),
                  ],
                  onChanged: (value) => setState(() => _passType = value),
                ),
            ],
            SortControls(
              labels: fields,
              fieldIndex: _sortIndex,
              order: _order,
              onFieldChanged: (i) => setState(() => _sortIndex = i),
              onOrderChanged: (o) => setState(() => _order = o),
            ),
          ],
        ),
      ],
    );
  }

  // ---------- Tables ----------

  Widget _scrollTable(double minWidth, Widget Function(double width) build) {
    return LayoutBuilder(
      builder: (context, c) {
        final width = c.maxWidth < minWidth ? minWidth : c.maxWidth;
        return Scrollbar(
          controller: _tableController,
          thumbVisibility: true,
          scrollbarOrientation: ScrollbarOrientation.bottom,
          child: SingleChildScrollView(
            controller: _tableController,
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(bottom: 12),
            child: SizedBox(width: width, child: build(width)),
          ),
        );
      },
    );
  }

  /// Column of the table that is currently sorted (null if none).
  int? _sortColumnFor(Map<int, int> columnToField) => _sortIndex == null
      ? null
      : columnToField.entries
            .where((e) => e.value == _sortIndex)
            .map((e) => e.key)
            .firstOrNull;

  String _areaName(String? id) {
    final match = sampleParkingAreas.where((a) => a.id == id);
    return match.isEmpty ? '-' : '${match.first.id} · ${match.first.name}';
  }

  /// "Nov 31, 2026" colored by urgency, with "12 days left" below it.
  Widget _expirationCell(HeadVehicle v) {
    if (v.validUntil == null) return const Text('-');
    final days = v.daysLeft ?? 0;
    final color = v.expired
        ? AppColors.danger
        : v.expiringSoon
        ? AppColors.warning
        : AppColors.textPrimary;
    final note = v.expired
        ? 'Expired'
        : days == 0
        ? 'Expires today'
        : '$days day${days == 1 ? '' : 's'} left';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          formatDate(v.validUntil!),
          style: TextStyle(
            fontSize: 12.5,
            color: color,
            fontWeight: v.expiringSoon || v.expired
                ? FontWeight.w600
                : FontWeight.w400,
          ),
        ),
        Text(
          note,
          style: TextStyle(
            fontSize: 11,
            color: v.expired || v.expiringSoon
                ? color
                : AppColors.textMuted,
          ),
        ),
      ],
    );
  }

  Widget _statusCell(HeadVehicle v, Set<String> openPlates) {
    final state = _stateOf(v, openPlates);
    // Not on campus = no entry status.
    if (state == EntryState.outside) {
      return const Text('—', style: TextStyle(color: AppColors.textMuted));
    }
    final pill = _pill(state);
    return StatusPill(label: pill.$1, color: pill.$2);
  }

  /// Table 1: vehicles WITH a parking privilege (assigned area + slot).
  Widget _assignmentTable(List<HeadVehicle> list, Set<String> openPlates) {
    final selectedIndex = list.indexWhere(
      (v) => v.vehicleId == _selectedVehicleId,
    );
    // table column -> sort field index
    const map = {0: 0, 1: 1, 2: 2, 3: 4, 4: 5, 6: 6, 7: 7};

    return _scrollTable(1300, (_) {
      return HeadTable(
        columns: const [
          HeadColumn('Driver', flex: 3),
          HeadColumn('Vehicle', flex: 2),
          HeadColumn('Pass number', flex: 2),
          HeadColumn('Assigned area', flex: 4),
          HeadColumn('Assigned slot', flex: 2),
          HeadColumn('Current location', flex: 3),
          HeadColumn('Expiration', flex: 2),
          HeadColumn('Entry status', flex: 3),
          HeadColumn('Actions', flex: 2),
        ],
        sortColumn: _sortColumnFor(map),
        sortAscending: !_order.isDescending,
        onSort: (c) => _onHeaderSort(c, map),
        selectedIndex: selectedIndex >= 0 ? selectedIndex : null,
        onRowTap: (i) => setState(() => _selectedVehicleId = list[i].vehicleId),
        warningRows: {
          for (var i = 0; i < list.length; i++)
            if (_stateOf(list[i], openPlates) == EntryState.mismatch) i,
        },
        emptyText: 'No parking-assignment vehicles match.',
        rows: [
          for (final v in list)
            [
              TwoLineCell(v.driverName, v.mobile),
              TwoLineCell(v.plate, '${v.color} ${v.makeModel}'.trim(), mono: true),
              Text(v.passNumber, style: monoStyle),
              Text(_areaName(v.assignedAreaId), style: const TextStyle(fontSize: 12.5)),
              Text(v.assignedSlot ?? '-', style: monoStyle),
              Text(
                _isIn(v) && v.currentSlotId != null
                    ? v.currentSlotId!
                    : _isIn(v)
                    ? 'Inside (no slot)'
                    : 'Not inside',
                style: TextStyle(
                  fontSize: 12.5,
                  color: _isIn(v) &&
                          v.currentSlotId != null &&
                          v.currentSlotId != v.assignedSlot
                      ? AppColors.warning
                      : AppColors.textMuted,
                ),
              ),
              _expirationCell(v),
              _statusCell(v, openPlates),
              _actionButtons(
                onEdit: () => _addOrEdit(vehicle: v),
                onDelete: () => _deleteVehicle(v),
              ),
            ],
        ],
      );
    });
  }

  /// Table 2: Yellow-pass vehicles (no parking privilege). The Yellow Pass
  /// Monitoring page reads the same live list, so it follows every change.
  Widget _yellowTable(List<HeadVehicle> list, Set<String> openPlates) {
    final selectedIndex = list.indexWhere(
      (v) => v.vehicleId == _selectedVehicleId,
    );
    const map = {0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5, 6: 6};

    return _scrollTable(1150, (_) {
      return HeadTable(
        columns: const [
          HeadColumn('Driver', flex: 3),
          HeadColumn('Vehicle', flex: 3),
          HeadColumn('Pass number', flex: 2),
          HeadColumn('Purpose', flex: 3),
          HeadColumn('Expiration', flex: 2),
          HeadColumn('Entry status', flex: 3),
          HeadColumn('Last activity', flex: 3),
          HeadColumn('Actions', flex: 2),
        ],
        sortColumn: _sortColumnFor(map),
        sortAscending: !_order.isDescending,
        onSort: (c) => _onHeaderSort(c, map),
        selectedIndex: selectedIndex >= 0 ? selectedIndex : null,
        onRowTap: (i) => setState(() => _selectedVehicleId = list[i].vehicleId),
        emptyText: 'No Yellow-pass vehicles yet. Use "Add yellow pass vehicle".',
        rows: [
          for (final v in list)
            [
              TwoLineCell(v.driverName, v.mobile),
              TwoLineCell(v.plate, '${v.color} ${v.makeModel}'.trim(), mono: true),
              Text(v.passNumber, style: monoStyle),
              Text(
                (v.purpose ?? '').isEmpty ? '-' : v.purpose!,
                style: const TextStyle(fontSize: 13),
              ),
              _expirationCell(v),
              _statusCell(v, openPlates),
              Text(
                v.lastActivityAt == null
                    ? 'No activity yet'
                    : '${v.lastActivityLabel} ${formatStamp(v.lastActivityAt)}',
                style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
              ),
              _actionButtons(
                onEdit: () => _addOrEdit(vehicle: v),
                onDelete: () => _deleteVehicle(v),
              ),
            ],
        ],
      );
    });
  }

  Widget _outsideTable(List<OutsideRecord> list) {
    final selectedIndex = list.indexWhere((r) => r.id == _selectedOutsideId);
    const map = {0: 0, 1: 2, 2: 3, 3: 4, 4: 5};

    return _scrollTable(1000, (_) {
      return HeadTable(
        columns: const [
          HeadColumn('Vehicle / type', flex: 3),
          HeadColumn('Purpose', flex: 3),
          HeadColumn('Destination', flex: 3),
          HeadColumn('Entry', flex: 2),
          HeadColumn('Exit', flex: 2),
          HeadColumn('Status', flex: 2),
          HeadColumn('Actions', flex: 2),
        ],
        sortColumn: _sortIndex == null
            ? null
            : map.entries
                  .where((e) => e.value == _sortIndex)
                  .map((e) => e.key)
                  .firstOrNull,
        sortAscending: !_order.isDescending,
        onSort: (c) => _onHeaderSort(c, map),
        selectedIndex: selectedIndex >= 0 ? selectedIndex : null,
        onRowTap: (i) => setState(() => _selectedOutsideId = list[i].id),
        emptyText: 'No outside vehicle records yet.',
        rows: [
          for (final r in list)
            [
              TwoLineCell(r.plate, r.category, mono: true),
              Text(r.purpose, style: const TextStyle(fontSize: 13)),
              Text(r.destination, style: const TextStyle(fontSize: 13)),
              Text(formatStamp(r.entryAt), style: const TextStyle(fontSize: 12.5)),
              Text(
                r.exitAt == null ? '-' : formatStamp(r.exitAt),
                style: const TextStyle(fontSize: 12.5),
              ),
              r.onSite
                  ? const StatusPill(label: 'On site', color: AppColors.action)
                  : const StatusPill(label: 'Exited', color: AppColors.textMuted),
              _actionButtons(
                onEdit: () => _addOrEdit(outside: r),
                onDelete: () => _deleteOutside(r),
              ),
            ],
        ],
      );
    });
  }

  // ---------- Detail card (appears when a row is clicked) ----------

  Widget _vehicleDetail(HeadVehicle v, Set<String> openPlates) {
    // Violations of this vehicle AND any other vehicle of the same driver.
    final driverPlates = {
      for (final x in _vehicles ?? const <HeadVehicle>[])
        if (x.driverId == v.driverId && v.driverId.isNotEmpty) x.plateKey,
      v.plateKey,
    };
    final violations = _violations
        .where((x) => driverPlates.contains(normalizePlate(x.plate)))
        .toList();
    final pill = _pill(_stateOf(v, openPlates));

    return Panel(
      title: 'Vehicle details',
      caption: v.passNumber == '-' ? null : 'Pass ${v.passNumber}',
      headerAction: IconButton(
        tooltip: 'Close',
        visualDensity: VisualDensity.compact,
        icon: const Icon(Icons.close, size: 18),
        onPressed: () => setState(() => _selectedVehicleId = null),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const IconTile(icon: Icons.directions_car_outlined),
              const SizedBox(width: 12),
              Expanded(child: TwoLineCell(v.plate, v.makeModel, mono: true)),
              StatusPill(label: pill.$1, color: pill.$2),
            ],
          ),
          const SizedBox(height: 8),
          DetailRow('Driver', v.driverName),
          DetailRow('Mobile', v.mobile),
          DetailRow('Color', v.color),
          DetailRow('Pass type', v.passType?.label ?? 'No pass'),
          DetailRow(
            'Valid until',
            v.validUntil == null ? '-' : formatDate(v.validUntil!),
          ),
          DetailRow('Parking assignment', v.assignmentLabel),
          if (v.isYellow && (v.purpose ?? '').isNotEmpty)
            DetailRow('Purpose', v.purpose!),
          DetailRow(
            'Last activity',
            v.lastActivityAt == null
                ? 'No activity yet'
                : '${v.lastActivityLabel} ${formatStamp(v.lastActivityAt)}',
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _addOrEdit(vehicle: v),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Edit'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _deleteVehicle(v),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.danger,
                  ),
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: const Text('Delete'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            'VIOLATIONS (${violations.length})',
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 8),
          if (violations.isEmpty)
            const Text(
              'No violations on record.',
              style: TextStyle(color: AppColors.textMuted, fontSize: 13),
            )
          else
            for (final x in violations)
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () =>
                    HeadNavigator.go(HeadPages.violations, incidentId: x.id),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              x.type,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                            Text(
                              '${x.id} · ${x.plate} · ${formatStamp(x.reportedAt)}',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      StatusPill(
                        label: violationLabel(x.status),
                        color: violationColor(x.status),
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }

  Widget _outsideDetail(OutsideRecord r) {
    return Panel(
      title: 'Outside vehicle details',
      headerAction: IconButton(
        tooltip: 'Close',
        visualDensity: VisualDensity.compact,
        icon: const Icon(Icons.close, size: 18),
        onPressed: () => setState(() => _selectedOutsideId = null),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const IconTile(icon: Icons.local_shipping_outlined),
              const SizedBox(width: 12),
              Expanded(child: TwoLineCell(r.plate, r.category, mono: true)),
            ],
          ),
          const SizedBox(height: 8),
          DetailRow('Purpose', r.purpose),
          DetailRow('Destination', r.destination),
          DetailRow('Entry', formatStamp(r.entryAt)),
          DetailRow('Exit', r.exitAt == null ? 'Still on site' : formatStamp(r.exitAt)),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _addOrEdit(outside: r),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Edit'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _deleteOutside(r),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.danger,
                  ),
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: const Text('Delete'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------- Build ----------

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return HeadPage(
        title: 'Vehicle Lists',
        children: [
          Text(
            'Could not load vehicles: ${friendlyError(_error!)}',
            style: const TextStyle(color: AppColors.danger),
          ),
        ],
      );
    }
    if (_vehicles == null || _outside == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final all = _vehicles!;
    final openPlates = _openViolationPlates;
    final isOutside = _tableType == VehicleTableType.outside;
    final vehicles = isOutside ? const <HeadVehicle>[] : _visibleVehicles();
    final outsideList = isOutside ? _visibleOutside() : const <OutsideRecord>[];

    final selectedVehicle = all
        .where((v) => v.vehicleId == _selectedVehicleId)
        .firstOrNull;
    final selectedOutside = (_outside ?? const <OutsideRecord>[])
        .where((r) => r.id == _selectedOutsideId)
        .firstOrNull;

    final Widget table = isOutside
        ? _outsideTable(outsideList)
        : _tableType == VehicleTableType.yellow
        ? _yellowTable(vehicles, openPlates)
        : _assignmentTable(vehicles, openPlates);

    final count = isOutside ? outsideList.length : vehicles.length;
    final tablePanel = Panel(
      title: switch (_tableType) {
        VehicleTableType.assignment => 'Parking assignment',
        VehicleTableType.yellow => 'Yellow pass vehicles',
        VehicleTableType.outside => 'Outside vehicles',
      },
      caption: '$count record(s)',
      child: table,
    );

    final Widget? detail = isOutside
        ? (selectedOutside == null ? null : _outsideDetail(selectedOutside))
        : (selectedVehicle == null
              ? null
              : _vehicleDetail(selectedVehicle, openPlates));

    return HeadPage(
      title: 'Vehicle Lists',
      children: [
        StatRow(
          cards: [
            StatCard(
              icon: Icons.storage_outlined,
              label: 'REGISTERED VEHICLES',
              value: '${all.length}',
              selected: _card == VehicleCard.all &&
                  _tableType != VehicleTableType.outside &&
                  _entryFilter == EntryFilter.all &&
                  !_notInside,
              onTap: () => _pickCard(VehicleCard.all),
            ),
            StatCard(
              icon: Icons.login,
              iconColor: AppColors.success,
              label: 'CURRENTLY INSIDE',
              value:
                  '${all.where(_isIn).length + _outside!.where((r) => r.onSite).length}',
              note: 'on campus',
              selected: _card == VehicleCard.inside,
              onTap: () => _pickCard(VehicleCard.inside),
            ),
            StatCard(
              icon: Icons.event_outlined,
              iconColor: AppColors.warning,
              label: 'EXPIRING IN 30 DAYS',
              value: '${all.where((v) => v.expiringSoon).length}',
              note: '30 days or less',
              selected: _card == VehicleCard.expiring,
              onTap: () => _pickCard(VehicleCard.expiring),
            ),
            StatCard(
              icon: Icons.block,
              iconColor: AppColors.danger,
              label: 'EXPIRED PASSES',
              value: '${all.where((v) => v.expired).length}',
              selected: _card == VehicleCard.expired,
              onTap: () => _pickCard(VehicleCard.expired),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _statusGuide(),
        const SizedBox(height: 16),
        _toolbar(),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            if (detail == null) return tablePanel;
            if (constraints.maxWidth < 1100) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [tablePanel, const SizedBox(height: 16), detail],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: tablePanel),
                const SizedBox(width: 16),
                SizedBox(width: 380, child: detail),
              ],
            );
          },
        ),
      ],
    );
  }
}