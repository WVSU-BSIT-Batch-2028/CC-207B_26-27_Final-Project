import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:websupark/models/vehicle_record.dart';
import 'package:websupark/repositories/guard_incident_repository.dart';
import 'package:websupark/routes/app_routes.dart';
import 'package:websupark/screens/guard/models/guard_case.dart';
import 'package:websupark/screens/guard/models/violation_type.dart';
import 'package:websupark/screens/guard/utils/time_format.dart';
import 'package:websupark/screens/guard/widgets/guard_colors.dart';
import 'package:websupark/screens/guard/widgets/guard_widgets.dart';
import 'package:websupark/services/app_services.dart';
import 'package:websupark/theme/app_colors.dart';
import 'package:websupark/widgets/status_chip.dart';

/// Everything about one reported incident, read from Firestore so it is
/// always the saved copy. Opened from "View Incident Details" (after
/// submitting), from the vehicle's violation list and from Check Details.
class IncidentDetailsScreen extends StatefulWidget {
  const IncidentDetailsScreen({
    super.key,
    required this.incidentRef,
    this.guardCase,
  });

  final String incidentRef;

  /// Present right after submitting; used to show the photos instantly.
  final GuardCase? guardCase;

  @override
  State<IncidentDetailsScreen> createState() => _IncidentDetailsScreenState();
}

class _IncidentDetailsScreenState extends State<IncidentDetailsScreen> {
  late final Stream<IncidentRecord?> _incident = AppServices.incidents
      .watchIncident(widget.incidentRef);
  late final Future<List<Uint8List>> _photos = _loadPhotos();
  late final Future<VehicleRecord?> _vehicle = _loadVehicle();

  Future<List<Uint8List>> _loadPhotos() async {
    final fromCase = widget.guardCase?.photos ?? const <Uint8List>[];
    if (fromCase.isNotEmpty) return fromCase;
    return AppServices.incidents.loadEvidence(widget.incidentRef);
  }

  Future<VehicleRecord?> _loadVehicle() async {
    final known = widget.guardCase?.record.base;
    if (known != null) return known;

    final incident = await AppServices.incidents.fetchIncident(
      widget.incidentRef,
    );
    final pass = incident?.passNumber;
    if (pass == null) return null;
    return AppServices.vehicles.findByPassNumber(pass);
  }

  void _openPhoto(BuildContext context, Uint8List bytes) {
    showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(16),
        child: InteractiveViewer(child: Image.memory(bytes)),
      ),
    );
  }

  (String, StatusKind, String) _statusOf(String status) => switch (status) {
    'resolved' => ('RESOLVED', StatusKind.success, 'Resolved by Head Security'),
    'inReview' => (
      'IN REVIEW',
      StatusKind.warning,
      'In review · follow-up ongoing',
    ),
    _ => ('OPEN', StatusKind.warning, 'Open · follow-up pending'),
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: GuardAppBar(
        title: 'Incident Details',
        subtitle: widget.incidentRef,
      ),
      body: SafeArea(
        child: StreamBuilder<IncidentRecord?>(
          stream: _incident,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'Could not load this incident: ${snapshot.error}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.danger),
                  ),
                ),
              );
            }
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            final incident = snapshot.data;
            if (incident == null) {
              return const Center(
                child: Text(
                  'This incident was not found.',
                  style: TextStyle(color: AppColors.textMuted),
                ),
              );
            }
            return _body(context, incident);
          },
        ),
      ),
    );
  }

  Widget _body(BuildContext context, IncidentRecord incident) {
    final type = ViolationType.values.asNameMap()[incident.violationType];
    final typeLabel = type?.label ?? 'Parking violation';
    final (statusLabel, statusKind, statusText) = _statusOf(incident.status);
    final when = incident.reportedAt;
    final notes = incident.notes;

    final area = incident.observedAreaId;
    final detected = incident.observedSlotId == null
        ? area
        : '$area · Slot ${incident.observedSlotId}';
    final assigned = incident.assignedAreaId == null
        ? 'None'
        : incident.assignedSlot == null
        ? incident.assignedAreaId!
        : '${incident.assignedAreaId} · Slot ${incident.assignedSlot}';

    final officer = [
      incident.guardName ?? 'Security officer',
      if ((incident.guardUnit ?? '').isNotEmpty) incident.guardUnit!,
    ].join(' · ');

    return ScreenBody(
      bottom: ElevatedButton.icon(
        onPressed: () => Navigator.of(context).popUntil(
          (route) =>
              route.settings.name == AppRoutes.guardConsole || route.isFirst,
        ),
        icon: const Icon(Icons.shield_outlined, size: 20),
        label: const Text(
          'Return to Patrol',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
        ),
        style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
      ),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.warningSoft,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: GuardColors.warningText.withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: const BoxDecoration(
                  color: AppColors.warning,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.flag_outlined,
                  color: AppColors.sidebar,
                  size: 26,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      incident.plate,
                      style: monoStyle.copyWith(fontSize: 22),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$typeLabel · $area',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: GuardColors.warningText,
                      ),
                    ),
                  ],
                ),
              ),
              StatusChip(label: statusLabel, kind: statusKind),
            ],
          ),
        ),
        const SizedBox(height: 14),
        SectionCard(
          title: 'INCIDENT',
          child: Column(
            children: [
              DetailRow(
                'Reference',
                incident.id,
                valueStyle: monoStyle.copyWith(fontSize: 13),
              ),
              DetailRow(
                'Status',
                statusText,
                valueStyle: const TextStyle(
                  fontSize: 14,
                  color: GuardColors.warningText,
                ),
              ),
              DetailRow('Violation type', typeLabel),
              DetailRow('Offense number', ordinal(incident.offenseNumber ?? 1)),
              DetailRow('Date', when == null ? 'Just now' : formatDate(when)),
              DetailRow('Time', when == null ? '-' : formatHm(when)),
              DetailRow(
                'Synced',
                when == null
                    ? 'Syncing...'
                    : 'Command Center · ${formatHm(when)}',
              ),
              DetailRow('Reported by', officer),
            ],
          ),
        ),
        const SizedBox(height: 14),
        SectionCard(
          title: 'LOCATION',
          child: Column(
            children: [
              DetailRow(
                'Assigned area',
                assigned,
                valueStyle: monoStyle.copyWith(fontSize: 13),
              ),
              DetailRow(
                'Detected area',
                detected,
                valueStyle: monoStyle.copyWith(
                  fontSize: 13,
                  color: GuardColors.warningText,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        SectionCard(
          title: 'VEHICLE AND DRIVER',
          child: FutureBuilder<VehicleRecord?>(
            future: _vehicle,
            builder: (context, snapshot) {
              final v = snapshot.data;
              return Column(
                children: [
                  DetailRow('Driver', v?.driver.fullName ?? '-'),
                  DetailRow('Mobile', v?.driver.mobileNumber ?? '-'),
                  DetailRow(
                    'Vehicle',
                    v == null
                        ? incident.plate
                        : '${v.vehicle.color} ${v.vehicle.makeModel}',
                  ),
                  DetailRow(
                    'Pass number',
                    incident.passNumber ?? '-',
                    valueStyle: monoStyle.copyWith(fontSize: 14),
                  ),
                  DetailRow('Pass type', v?.pass.passType.label ?? '-'),
                ],
              );
            },
          ),
        ),
        if (notes != null && notes.isNotEmpty) ...[
          const SizedBox(height: 14),
          SectionCard(
            title: 'GUARD NOTES',
            child: Text(
              notes,
              style: const TextStyle(
                fontSize: 14,
                height: 1.4,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
        const SizedBox(height: 14),
        FutureBuilder<List<Uint8List>>(
          future: _photos,
          builder: (context, snapshot) {
            final photos = snapshot.data ?? const <Uint8List>[];
            return SectionCard(
              title:
                  'EVIDENCE · ${photos.length} PHOTO${photos.length == 1 ? '' : 'S'}',
              child: snapshot.hasError
                  ? const Text(
                      'Could not load the photos.',
                      style: TextStyle(color: AppColors.danger),
                    )
                  : snapshot.connectionState != ConnectionState.done
                  ? const Text(
                      'Loading photos...',
                      style: TextStyle(color: AppColors.textMuted),
                    )
                  : photos.isEmpty
                  ? const Text(
                      'No photos attached.',
                      style: TextStyle(color: AppColors.textMuted),
                    )
                  : Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final bytes in photos)
                          GestureDetector(
                            onTap: () => _openPhoto(context, bytes),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Image.memory(
                                bytes,
                                width: 96,
                                height: 96,
                                fit: BoxFit.cover,
                              ),
                            ),
                          ),
                      ],
                    ),
            );
          },
        ),
      ],
    );
  }
}
