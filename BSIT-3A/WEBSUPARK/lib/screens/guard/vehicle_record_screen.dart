import 'package:flutter/material.dart';
import 'package:websupark/models/parking_area.dart';
import 'package:websupark/repositories/firestore_parking_repository.dart';
import 'package:websupark/routes/app_routes.dart';
import 'package:websupark/screens/guard/guard_vehicle.dart';
import 'package:websupark/screens/guard/incident_details_screen.dart';
import 'package:websupark/screens/guard/models/guard_case.dart';
import 'package:websupark/screens/guard/models/parking_check.dart';
import 'package:websupark/screens/guard/models/vehicle_check.dart';
import 'package:websupark/screens/guard/models/violation_type.dart';
import 'package:websupark/screens/guard/select_parking_area_screen.dart';
import 'package:websupark/screens/guard/utils/time_format.dart';
import 'package:websupark/screens/guard/widgets/guard_colors.dart';
import 'package:websupark/screens/guard/widgets/guard_widgets.dart';
import 'package:websupark/services/app_services.dart';
import 'package:websupark/theme/app_colors.dart';
import 'package:websupark/widgets/phone_frame.dart';
import 'package:websupark/widgets/status_chip.dart';

class VehicleRecordScreen extends StatefulWidget {
  final GuardVehicle record;

  const VehicleRecordScreen({super.key, required this.record});

  @override
  State<VehicleRecordScreen> createState() => _VehicleRecordScreenState();
}

class _VehicleRecordScreenState extends State<VehicleRecordScreen> {
  GuardVehicle get record => widget.record;

  late Future<bool> _entryStatus;
  late Future<List<ParkingViolationRecord>> _violations;
  late Future<VehicleCheck?> _lastCheck;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _entryStatus = AppServices.parking.hasOpenEntry(record.base.vehicle.id);
    _violations = AppServices.incidents.forPlate(record.plate);
    _lastCheck = AppServices.vehicleChecks.lastForPlate(record.plate);
  }

  /// Step 1: the officer picks the area where the vehicle was found.
  /// Step 2: the Verify Parking screen compares it with the assigned area.
  Future<void> _verify(BuildContext context) async {
    try {
      final hasEntry = await _entryStatus;
      if (!context.mounted) return;

      final area = await Navigator.push<ParkingArea>(
        context,
        MaterialPageRoute(
          builder: (_) =>
              PhoneFrame(child: SelectParkingAreaScreen(record: record)),
        ),
      );
      if (area == null || !context.mounted) return;

      await Navigator.pushNamed(
        context,
        AppRoutes.guardVerifyParking,
        arguments: GuardCase(
          record: record,
          check: ParkingCheck.selected(area: area, hasOpenEntry: hasEntry),
        ),
      );

      // Coming back: refresh what the verification may have changed.
      if (!mounted) return;
      setState(() {
        _entryStatus = AppServices.parking.hasOpenEntry(record.base.vehicle.id);
        _violations = AppServices.incidents.forPlate(record.plate);
        _lastCheck = AppServices.vehicleChecks.lastForPlate(record.plate);
      });
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to check parking entry: $error')),
      );
    }
  }

  Future<void> _recordEntry() async {
    if (_saving) return;
    setState(() => _saving = true);

    try {
      await AppServices.parking.recordEntry(
        passNumber: record.passNumber,
        vehicleId: record.base.vehicle.id,
        plate: record.plate,
      );

      if (!mounted) return;
      setState(() {
        _entryStatus = AppServices.parking.hasOpenEntry(record.base.vehicle.id);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Entry recorded for ${record.plate}.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Entry failed: $error')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _recordExit() async {
    if (_saving) return;
    setState(() => _saving = true);

    try {
      await AppServices.parking.recordExit(vehicleId: record.base.vehicle.id);

      if (!mounted) return;
      setState(() {
        _entryStatus = AppServices.parking.hasOpenEntry(record.base.vehicle.id);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Exit recorded for ${record.plate}.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Exit failed: $error')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _openIncident(String ref) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) =>
            PhoneFrame(child: IncidentDetailsScreen(incidentRef: ref)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final valid = record.isPassValid;

    return Scaffold(
      appBar: GuardAppBar(
        title: 'Vehicle Record',
        subtitle: 'PASS ${record.passNumber}',
      ),
      body: SafeArea(
        child: ScreenBody(
          bottom: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ElevatedButton.icon(
                onPressed: _saving ? null : _recordEntry,
                icon: const Icon(Icons.login),
                label: const Text('Record Gate Entry'),
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _saving ? null : _recordExit,
                icon: const Icon(Icons.logout),
                label: const Text('Record Gate Exit'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
              ),
              const SizedBox(height: 8),
              ElevatedButton.icon(
                onPressed: _saving ? null : () => _verify(context),
                icon: const Icon(Icons.location_on_outlined, size: 20),
                label: const Text('Verify Parking Location'),
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                ),
              ),
            ],
          ),
          children: [
            _StatusBanner(record: record),
            const SizedBox(height: 14),
            SectionCard(
              title: 'DRIVER',
              child: Column(
                children: [
                  DetailRow("Driver's name", record.driverName),
                  DetailRow('Mobile number', record.mobile),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SectionCard(
              title: 'VEHICLE',
              child: Column(
                children: [
                  DetailRow(
                    'Plate number',
                    record.plate,
                    valueStyle: monoStyle.copyWith(fontSize: 14),
                  ),
                  DetailRow('Vehicle model', record.vehicleModel),
                  DetailRow('Vehicle color', record.vehicleColor),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SectionCard(
              title: 'PASS AND PARKING',
              child: Column(
                children: [
                  DetailRow(
                    'Vehicle pass number',
                    record.passNumber,
                    valueStyle: monoStyle.copyWith(fontSize: 14),
                  ),
                  DetailRow('Pass type', record.passType.label),
                  DetailRow('Pass color', record.passType.colorName),
                  DetailRow(
                    'Assigned parking area',
                    record.assignedArea == null
                        ? 'None'
                        : '${record.assignedArea!.id} · ${record.assignedArea!.name}',
                    valueStyle: monoStyle.copyWith(fontSize: 13),
                  ),
                  DetailRow(
                    'Assigned parking slot',
                    record.assignedSlot ?? 'None',
                    valueStyle: monoStyle.copyWith(fontSize: 13),
                  ),
                  DetailRow('Pass expiration', record.passExpiry),
                  DetailRow(
                    'Validity status',
                    record.passStatusLabel,
                    valueStyle: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: valid ? AppColors.success : AppColors.danger,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SectionCard(
              title: 'SECURITY INFORMATION',
              child: Column(
                children: [
                  FutureBuilder<bool>(
                    future: _entryStatus,
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return const DetailRow(
                          'Entry status',
                          'Could not load',
                        );
                      }
                      if (!snapshot.hasData) {
                        return const DetailRow('Entry status', 'Checking...');
                      }
                      final inside = snapshot.data!;
                      return DetailRow(
                        'Entry status',
                        inside ? 'Inside · open entry' : 'No open entry',
                        valueStyle: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: inside
                              ? AppColors.success
                              : GuardColors.warningText,
                        ),
                      );
                    },
                  ),
                  FutureBuilder<VehicleCheck?>(
                    future: _lastCheck,
                    builder: (context, snapshot) {
                      final check = snapshot.data;
                      final text = snapshot.hasError
                          ? 'Could not load'
                          : snapshot.connectionState != ConnectionState.done
                          ? 'Checking...'
                          : check == null
                          ? 'Never verified'
                          : '${check.createdAt == null ? 'Today' : formatDate(check.createdAt!)} · ${check.time}';
                      return DetailRow('Last verification', text);
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            FutureBuilder<List<ParkingViolationRecord>>(
              future: _violations,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const SectionCard(
                    title: 'VIOLATIONS',
                    child: Text(
                      'Could not load the violation history.',
                      style: TextStyle(color: AppColors.danger),
                    ),
                  );
                }
                if (!snapshot.hasData) {
                  return const SectionCard(
                    title: 'VIOLATIONS',
                    child: Text(
                      'Loading...',
                      style: TextStyle(color: AppColors.textMuted),
                    ),
                  );
                }

                // Newest first. "Current" = not resolved yet.
                final all = snapshot.data!.reversed.toList();
                final current = all
                    .where((v) => v.status != 'resolved')
                    .toList();
                final previous = all
                    .where((v) => v.status == 'resolved')
                    .toList();

                return Column(
                  children: [
                    SectionCard(
                      title: 'CURRENT VIOLATIONS · ${current.length}',
                      child: _ViolationList(
                        items: current,
                        emptyText: 'No open violations.',
                        onOpen: _openIncident,
                      ),
                    ),
                    const SizedBox(height: 14),
                    SectionCard(
                      title: 'PREVIOUS VIOLATIONS · ${previous.length}',
                      child: _ViolationList(
                        items: previous,
                        emptyText: 'No resolved violations.',
                        onOpen: _openIncident,
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 14),
            // Guidelines, Rules and Regulations no. 5.
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.action.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, size: 18, color: AppColors.action),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'A valid pass is displayed on the passenger side (right-hand) of the front windshield and can be read from outside.',
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.35,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ViolationList extends StatelessWidget {
  const _ViolationList({
    required this.items,
    required this.emptyText,
    required this.onOpen,
  });

  final List<ParkingViolationRecord> items;
  final String emptyText;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return Text(
        emptyText,
        style: const TextStyle(color: AppColors.textMuted, fontSize: 13),
      );
    }

    return Column(
      children: [
        for (final v in items)
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => onOpen(v.id),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ViolationType.values.asNameMap()[v.type]?.label ??
                              v.type,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        Text(
                          '${v.id} · ${v.reportedAt == null ? 'Just now' : formatDate(v.reportedAt!)} · ${v.observedAreaId}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  StatusChip(
                    label: switch (v.status) {
                      'resolved' => 'RESOLVED',
                      'inReview' => 'IN REVIEW',
                      _ => 'PENDING',
                    },
                    kind: switch (v.status) {
                      'resolved' => StatusKind.success,
                      'inReview' => StatusKind.warning,
                      _ => StatusKind.danger,
                    },
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _StatusBanner extends StatelessWidget {
  final GuardVehicle record;
  const _StatusBanner({required this.record});

  @override
  Widget build(BuildContext context) {
    final valid = record.isPassValid;
    final Color strong = valid ? AppColors.success : AppColors.danger;
    final Color soft = valid ? AppColors.successSoft : AppColors.dangerSoft;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: soft,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: strong.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: valid ? GuardColors.successDark : AppColors.danger,
              shape: BoxShape.circle,
            ),
            child: Icon(
              valid ? Icons.verified_outlined : Icons.block,
              color: Colors.white,
              size: 26,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  children: [
                    Text(record.plate, style: monoStyle.copyWith(fontSize: 22)),
                    Text(
                      '● ${record.passStatusLabel.toUpperCase()}',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
                        color: strong,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '${record.driverName} · ${record.vehicleSummary}',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: strong,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
