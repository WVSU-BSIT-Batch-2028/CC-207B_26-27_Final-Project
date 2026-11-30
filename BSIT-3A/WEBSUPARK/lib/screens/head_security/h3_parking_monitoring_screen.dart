import 'dart:async';

import 'package:flutter/material.dart';
import 'package:websupark/repositories/firestore_parking_repository.dart';
import 'package:websupark/repositories/parked_vehicle_repository.dart';
import 'package:websupark/screens/head_security/head_models.dart';
import 'package:websupark/screens/head_security/head_navigation.dart';
import 'package:websupark/screens/head_security/head_sample_data.dart';
import 'package:websupark/screens/head_security/head_widgets.dart';
import 'package:websupark/services/app_services.dart';
import 'package:websupark/theme/app_colors.dart';

class ParkingMonitoringScreen extends StatefulWidget {
  const ParkingMonitoringScreen({super.key});

  @override
  State<ParkingMonitoringScreen> createState() =>
      _ParkingMonitoringScreenState();
}

class _ParkingMonitoringScreenState extends State<ParkingMonitoringScreen> {
  // The slot stream is listened to ONCE. The latest list is kept here and
  // shared with the zone dialog through a ValueNotifier. (Opening a second
  // listener on the same Firestore stream gets no first value, which is
  // why the dialog used to stay on the loading spinner.)
  final ValueNotifier<List<ParkingSlot>?> _slots = ValueNotifier(null);
  StreamSubscription<List<ParkingSlot>>? _slotsSub;
  Object? _slotsError;

  late final Stream<List<ParkingViolationRecord>> _violationsStream =
      AppServices.parking.watchViolations();

  // Entry / exit panel: today by default, 14-day history on demand.
  bool _history = false;
  DateTime _day = startOfDay(DateTime.now());
  late Stream<List<ParkingActivity>> _activityStream = _openActivity();

  @override
  void initState() {
    super.initState();
    HeadClock.ensureStarted();
    _slotsSub = AppServices.parking.watchAllSlots().listen(
      (list) {
        _slots.value = list; // updates the open zone dialog too
        if (mounted) setState(() {});
      },
      onError: (e) {
        if (mounted) setState(() => _slotsError = e);
      },
    );
    HeadClock.now.addListener(_onTick);
    HeadNavigator.requests.addListener(_onNavigation);
  }

  @override
  void dispose() {
    HeadClock.now.removeListener(_onTick);
    HeadNavigator.requests.removeListener(_onNavigation);
    _slotsSub?.cancel();
    _slots.dispose();
    super.dispose();
  }

  Stream<List<ParkingActivity>> _openActivity() {
    return AppServices.parking.watchActivitySince(
      _history ? historyStart() : startOfDay(DateTime.now()),
    );
  }

  /// At midnight "today" moves to the new day by itself.
  void _onTick() {
    final today = startOfDay(DateTime.now());
    if (today != _day) {
      setState(() {
        _day = today;
        _activityStream = _openActivity();
      });
    }
  }

  void _toggleHistory() {
    setState(() {
      _history = !_history;
      _activityStream = _openActivity();
    });
  }

  /// Opened from another page (e.g. a field-feed line): show that zone.
  void _onNavigation() {
    final r = HeadNavigator.requests.value;
    if (r == null || r.page != HeadPages.parking || r.areaId == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _openZone(r.areaId!);
    });
  }

  SampleActivity _toActivity(ParkingActivity event) {
    final isEntry = event.type == 'entry';
    final location = [
      if (event.areaId != null) event.areaId!,
      if (event.slotId != null) 'Slot ${event.slotId}',
    ].join(' · ');

    final detail = [
      event.plate,
      'Pass ${event.passNumber}',
      if (location.isNotEmpty) location,
    ].join(' · ');

    return SampleActivity(
      event.timeLabel,
      isEntry ? 'Gate entry recorded' : 'Gate exit recorded',
      detail,
      isEntry ? ActivityKind.entry : ActivityKind.exit,
      isEntry ? 'ENTRY' : 'EXIT',
    );
  }

  // ---------- Zone cards ----------

  /// One zone as a compact card. Click it to list who is parked there.
  Widget _zoneCard(SampleArea area, int occupied, double width) {
    final available = area.capacity > occupied ? area.capacity - occupied : 0;
    final ratio = area.capacity == 0 ? 0.0 : occupied / area.capacity;

    return SizedBox(
      width: width,
      child: Material(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _openZone(area.id),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.action.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        area.id,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                          color: AppColors.action,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '$occupied / ${area.capacity}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  area.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 10),
                UsageBar(ratio: ratio, color: occupancyColor(ratio)),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${(ratio * 100).round()}% occupied',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                    Text(
                      '$available available',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.success,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Dialog with the occupants of one zone. It listens to the live slot
  /// stream, so it updates while it is open.
  void _openZone(String areaId) {
    final area = sampleAreas.firstWhere(
      (a) => a.id == areaId,
      orElse: () => sampleAreas.first,
    );

    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 640),
          child: ValueListenableBuilder<List<ParkingSlot>?>(
            valueListenable: _slots,
            builder: (context, slots, _) {
              final parked = <ParkingSlot>[
                for (final s in slots ?? const <ParkingSlot>[])
                  if (s.areaId == area.id &&
                      s.countsTowardCapacity &&
                      s.status != 'available')
                    s,
              ]..sort((a, b) => a.slotId.compareTo(b.slotId));

              return Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${area.id} · ${area.name}',
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.pop(dialogContext),
                        ),
                      ],
                    ),
                    Text(
                      '${parked.length} / ${area.capacity} occupied · '
                      '${area.capacity - parked.length < 0 ? 0 : area.capacity - parked.length} available',
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12.5,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Flexible(
                      child: slots == null
                          ? const Center(child: CircularProgressIndicator())
                          : parked.isEmpty
                          ? const Padding(
                              padding: EdgeInsets.symmetric(vertical: 16),
                              child: Text(
                                'No vehicles parked here right now.',
                                style: TextStyle(color: AppColors.textMuted),
                              ),
                            )
                          : ListView(
                              shrinkWrap: true,
                              children: [
                                for (final slot in parked)
                                  _ParkedVehicleCard(
                                    key: ValueKey(
                                      '${slot.slotId}-${slot.vehicleId}',
                                    ),
                                    slot: slot,
                                  ),
                              ],
                            ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  // ---------- Entry / exit panel ----------

  Widget _activityPanel() {
    return Panel(
      title: 'Entry / exit activity',
      caption: _history ? 'Last 14 days' : 'Today',
      headerAction: HeaderChipButton(
        label: _history ? 'Back to today' : '14-day history',
        icon: _history ? Icons.today_outlined : Icons.history,
        active: _history,
        onTap: _toggleHistory,
      ),
      child: StreamBuilder<List<ParkingActivity>>(
        stream: _activityStream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Text(
              'Could not load gate activity: ${snapshot.error}',
              style: const TextStyle(color: AppColors.danger),
            );
          }
          if (!snapshot.hasData) {
            return const SizedBox(
              height: 120,
              child: Center(child: CircularProgressIndicator()),
            );
          }

          final events = snapshot.data!;
          if (events.isEmpty) {
            return Text(
              _history
                  ? 'No gate activity in the last 14 days.'
                  : 'No gate activity yet today.',
              style: const TextStyle(color: AppColors.textMuted),
            );
          }

          // Fixed-height scrolling list, grouped by day in history mode.
          final children = <Widget>[];
          String? lastDay;
          for (final event in events) {
            final when = event.occurredAt?.toLocal() ?? DateTime.now();
            final day = formatDayLabel(when);
            if (_history && day != lastDay) {
              children.add(DayHeader(day));
              lastDay = day;
            }
            children.add(
              ActivityTile(
                _toActivity(event),
                onTap: () => event.areaId == null
                    ? HeadNavigator.go(HeadPages.yellowPass, query: event.plate)
                    : _openZone(event.areaId!),
              ),
            );
          }

          return SizedBox(
            height: 560,
            child: ListView(padding: EdgeInsets.zero, children: children),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = sampleAreas.fold<int>(0, (sum, a) => sum + a.capacity);

    if (_slotsError != null) {
      return Center(
        child: Text('Unable to load live parking data: $_slotsError'),
      );
    }
    final allSlots = _slots.value;
    if (allSlots == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final occupiedByArea = <String, int>{};
    for (final slot in allSlots) {
      if (slot.countsTowardCapacity && slot.status != 'available') {
        occupiedByArea.update(slot.areaId, (n) => n + 1, ifAbsent: () => 1);
      }
    }
    final occupied = occupiedByArea.values.fold<int>(0, (a, b) => a + b);
    final pct = total == 0 ? 0.0 : occupied / total;

    final zonePanel = Panel(
      title: 'Zone capacity',
      caption: 'Click a zone to see who is parked',
      child: LayoutBuilder(
        builder: (context, c) {
          // 1, 2 or 3 cards per row depending on the width.
          final columns = c.maxWidth >= 900
              ? 3
              : c.maxWidth >= 560
              ? 2
              : 1;
          const gap = 12.0;
          final cardWidth = (c.maxWidth - gap * (columns - 1)) / columns;

          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final area in sampleAreas)
                _zoneCard(area, occupiedByArea[area.id] ?? 0, cardWidth),
            ],
          );
        },
      ),
    );

    return HeadPage(
      title: 'Parking Monitoring',
      children: [
        StatRow(
          cards: [
            StatCard(
              icon: Icons.directions_car_outlined,
              label: 'OCCUPIED SPACES',
              value: '$occupied',
              note: '${(pct * 100).toStringAsFixed(1)}%',
              noteColor: AppColors.action,
            ),
            StatCard(
              icon: Icons.local_parking,
              iconColor: AppColors.success,
              label: 'AVAILABLE SPACES',
              value: '${total - occupied}',
              note: 'across ${sampleAreas.length} areas',
              noteColor: AppColors.success,
            ),
            StreamBuilder<List<ParkingViolationRecord>>(
              stream: _violationsStream,
              builder: (context, violationSnapshot) {
                final value = violationSnapshot.hasError
                    ? 'Error'
                    : violationSnapshot.hasData
                    ? '${violationSnapshot.data!.where((v) => v.status != 'resolved').length}'
                    : '…';

                return StatCard(
                  icon: Icons.warning_amber_rounded,
                  iconColor: AppColors.warning,
                  label: 'LOCATION EXCEPTIONS',
                  value: value,
                  note: 'open',
                  onTap: () => HeadNavigator.go(HeadPages.violations),
                );
              },
            ),
          ],
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth < 1000) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  zonePanel,
                  const SizedBox(height: 16),
                  _activityPanel(),
                ],
              );
            }

            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: zonePanel),
                const SizedBox(width: 16),
                Expanded(flex: 2, child: _activityPanel()),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// One parked vehicle inside a zone dialog: plate, slot, status,
/// then the driver / vehicle / pass details loaded from Firestore.
class _ParkedVehicleCard extends StatefulWidget {
  const _ParkedVehicleCard({super.key, required this.slot});

  final ParkingSlot slot;

  @override
  State<_ParkedVehicleCard> createState() => _ParkedVehicleCardState();
}

class _ParkedVehicleCardState extends State<_ParkedVehicleCard> {
  Future<ParkedVehicleInfo>? _info;

  @override
  void initState() {
    super.initState();
    final slot = widget.slot;
    final vehicleId = slot.vehicleId;

    if (vehicleId != null) {
      _info = ParkedVehicleLookup.fetch(
        vehicleId: vehicleId,
        plate: slot.plate ?? '-',
        passNumber: slot.passNumber ?? '-',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final slot = widget.slot;
    final mismatch = slot.status == 'mismatch';

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: mismatch
              ? AppColors.warning.withValues(alpha: 0.5)
              : AppColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(slot.plate ?? 'Unknown plate', style: monoStyle),
              ),
              StatusPill(
                label: mismatch ? 'Mismatch' : 'Parked',
                color: mismatch ? AppColors.warning : AppColors.success,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Slot ${slot.slotId}',
            style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
          ),
          const SizedBox(height: 6),
          if (_info == null)
            DetailRow('Pass number', slot.passNumber ?? '-')
          else
            FutureBuilder<ParkedVehicleInfo>(
              future: _info,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Text(
                    'Could not load details: ${snapshot.error}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.danger,
                    ),
                  );
                }
                if (!snapshot.hasData) {
                  return const Text(
                    'Loading details…',
                    style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                  );
                }

                final info = snapshot.data!;
                final vehicle = [
                  info.makeModel,
                  info.color,
                ].whereType<String>().join(' · ');
                final entered = info.enteredAt?.toLocal();

                return Column(
                  children: [
                    DetailRow('Driver', info.driverName ?? '—'),
                    DetailRow('Mobile', info.driverMobile ?? '—'),
                    DetailRow('Vehicle', vehicle.isEmpty ? '—' : vehicle),
                    DetailRow(
                      'Pass',
                      info.passTypeLabel == null
                          ? info.passNumber
                          : '${info.passNumber} · ${info.passTypeLabel}',
                    ),
                    DetailRow(
                      'Entered',
                      entered == null
                          ? '—'
                          : '${formatDate(entered)} · ${formatTime(entered)}',
                    ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}
