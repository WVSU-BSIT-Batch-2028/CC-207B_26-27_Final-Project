import 'package:flutter/material.dart';
import 'package:websupark/data/sample_parking_areas.dart';
import 'package:websupark/models/parking_area.dart';
import 'package:websupark/screens/guard/guard_vehicle.dart';
import 'package:websupark/screens/guard/widgets/guard_widgets.dart';
import 'package:websupark/theme/app_colors.dart';

/// Step before "Verify Parking": the officer taps the area where the vehicle
/// was actually found. Closing the screen with an area returns it to the
/// caller (Navigator.pop(area)).
class SelectParkingAreaScreen extends StatefulWidget {
  const SelectParkingAreaScreen({super.key, required this.record});

  final GuardVehicle record;

  @override
  State<SelectParkingAreaScreen> createState() =>
      _SelectParkingAreaScreenState();
}

class _SelectParkingAreaScreenState extends State<SelectParkingAreaScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final record = widget.record;
    final assignedId = record.assignedArea?.id;

    final areas = sampleParkingAreas.where((a) {
      final q = _query.trim().toLowerCase();
      return q.isEmpty ||
          a.id.toLowerCase().contains(q) ||
          a.name.toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      appBar: GuardAppBar(
        title: 'Where is the vehicle?',
        subtitle: 'SELECT THE PARKING AREA',
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${record.plate} · ${record.passType.label}',
                    style: monoStyle.copyWith(fontSize: 15),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    assignedId == null
                        ? 'This pass has no assigned parking area.'
                        : 'Assigned area: ${record.assignedAreaLabel}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    onChanged: (v) => setState(() => _query = v),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: 'Search area, e.g. P-6 or CICT',
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: areas.isEmpty
                  ? const Center(
                      child: Text(
                        'No parking area matches.',
                        style: TextStyle(color: AppColors.textMuted),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                      itemCount: areas.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, i) => _AreaTile(
                        area: areas[i],
                        isAssigned: areas[i].id == assignedId,
                        allowedForPass: areas[i].allowedPassTypes.contains(
                          record.passType,
                        ),
                        onTap: () => Navigator.pop(context, areas[i]),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AreaTile extends StatelessWidget {
  const _AreaTile({
    required this.area,
    required this.isAssigned,
    required this.allowedForPass,
    required this.onTap,
  });

  final ParkingArea area;
  final bool isAssigned;
  final bool allowedForPass;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isAssigned ? AppColors.action : AppColors.border,
          width: isAssigned ? 2 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 56,
                padding: const EdgeInsets.symmetric(vertical: 10),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.action.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  area.id,
                  style: monoStyle.copyWith(
                    fontSize: 15,
                    color: AppColors.action,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      area.name,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${area.capacity} spaces · '
                      '${allowedForPass ? 'allowed for this pass' : 'not for this pass type'}',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: allowedForPass
                            ? AppColors.textMuted
                            : AppColors.danger,
                      ),
                    ),
                  ],
                ),
              ),
              if (isAssigned)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.action,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'ASSIGNED',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                )
              else
                const Icon(Icons.chevron_right, color: AppColors.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}
