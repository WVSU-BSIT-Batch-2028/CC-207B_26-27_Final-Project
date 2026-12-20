
import 'package:flutter/material.dart';
import 'package:websupark/screens/driver/driver_common.dart';
import 'package:websupark/theme/app_colors.dart';
import 'package:websupark/widgets/status_chip.dart';

// ---------------------------------------------------------------------------
// SAMPLE DATA
// TODO: Replace these values with repository data.
// ---------------------------------------------------------------------------

const String _areaName = 'P-1';
const String _parkingNumber = 'P-1-01';
const String _passName = 'Blue Pass';
const String _passCode = 'S123';
const String _locationName = 'WVSU Main Campus';
const String _passValidUntil = 'March 31, 2027';

const int _openSpaces = 8;
const int _totalSpaces = 50;
const int _occupiedSpaces = _totalSpaces - _openSpaces;

enum _SlotState { yours, available, occupied }

class _Slot {
  const _Slot(this.id, this.state);

  final String id;
  final _SlotState state;
}

const List<_Slot> _topRow = [
  _Slot('P-1-01', _SlotState.yours),
  _Slot('P-1-02', _SlotState.occupied),
  _Slot('P-1-03', _SlotState.available),
  _Slot('P-1-04', _SlotState.occupied),
  _Slot('P-1-05', _SlotState.available),
];

const List<_Slot> _bottomRow = [
  _Slot('P-1-06', _SlotState.occupied),
  _Slot('P-1-07', _SlotState.available),
  _Slot('P-1-08', _SlotState.occupied),
  _Slot('P-1-09', _SlotState.available),
  _Slot('P-1-10', _SlotState.occupied),
];

// ---------------------------------------------------------------------------
// DRIVER ASSIGNMENT SCREEN
// ---------------------------------------------------------------------------

class DriverAssignmentScreen extends StatelessWidget {
  const DriverAssignmentScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DriverPage(
      children: [
        const DriverHeader(
          title: 'My Parking Assignment',
          subtitle: 'View your assigned parking area and vehicle pass',
          icon: Icons.local_parking_outlined,
        ),
        const SizedBox(height: 22),

        const DriverSectionHeader(title: 'Assignment Overview'),
        const SizedBox(height: 12),

        const _AssignmentSummaryCard(),
        const SizedBox(height: 22),

        const DriverSectionHeader(
          title: 'Parking Area Map',
          action: 'P-1',
        ),
        const SizedBox(height: 12),

        const _MapCard(),
        const SizedBox(height: 22),

        const DriverSectionHeader(title: 'Vehicle Pass Information'),
        const SizedBox(height: 12),

        const _PassValidCard(),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// ASSIGNMENT SUMMARY
// ---------------------------------------------------------------------------

class _AssignmentSummaryCard extends StatelessWidget {
  const _AssignmentSummaryCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.navy,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.local_parking,
                  color: Colors.white,
                  size: 23,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'YOUR ASSIGNED AREA',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      _areaName,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 23,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const StatusChip(
                label: 'ACTIVE',
                kind: StatusKind.success,
              ),
            ],
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Expanded(
                  child: _AssignmentDetail(
                    label: 'Assigned Parking Slot',
                    value: _parkingNumber,
                    icon: Icons.local_parking_outlined,
                  ),
                ),
                Container(
                  width: 1,
                  height: 42,
                  color: Colors.white24,
                ),
                const SizedBox(width: 14),
                const Expanded(
                  child: _AssignmentDetail(
                    label: 'Vehicle Pass',
                    value: _passName,
                    icon: Icons.badge_outlined,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const Row(
            children: [
              Icon(
                Icons.location_on_outlined,
                size: 15,
                color: Colors.white70,
              ),
              SizedBox(width: 5),
              Text(
                _locationName,
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AssignmentDetail extends StatelessWidget {
  const _AssignmentDetail({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 13, color: Colors.white70),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 10,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// PARKING MAP
// ---------------------------------------------------------------------------

class _MapCard extends StatelessWidget {
  const _MapCard();

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.location_on_outlined,
                  color: AppColors.primary,
                  size: 18,
                ),
                const SizedBox(width: 6),
                const Expanded(
                  child: Text(
                    'Parking Area P-1',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  '$_openSpaces available',
                  style: const TextStyle(
                    color: AppColors.success,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            const Text(
              'Illustrative view of the assigned parking area',
              style: TextStyle(
                color: AppColors.textMuted,
                fontSize: 11,
              ),
            ),
            const SizedBox(height: 18),

            const _SlotRow(slots: _topRow),

            const SizedBox(height: 13),

            const _EntryLane(),

            const SizedBox(height: 13),

            const _SlotRow(slots: _bottomRow),

            const SizedBox(height: 18),

            const Divider(color: AppColors.border, height: 1),

            const SizedBox(height: 14),

            const Wrap(
              spacing: 16,
              runSpacing: 10,
              children: [
                _LegendItem(
                  color: AppColors.navy,
                  label: 'Your slot',
                ),
                _LegendItem(
                  color: AppColors.successSoft,
                  label: 'Available',
                ),
                _LegendItem(
                  color: AppColors.border,
                  label: 'Occupied',
                ),
              ],
            ),

            const SizedBox(height: 18),

            const _AvailabilitySummary(),
          ],
        ),
      ),
    );
  }
}

class _EntryLane extends StatelessWidget {
  const _EntryLane();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 9,
      ),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: const Row(
        children: [
          Icon(
            Icons.arrow_forward,
            color: AppColors.primary,
            size: 16,
          ),
          SizedBox(width: 7),
          Text(
            'ENTRY',
            style: TextStyle(
              color: AppColors.primary,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
            ),
          ),
          Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 10),
              child: Divider(
                color: AppColors.border,
                height: 1,
              ),
            ),
          ),
          Text(
            'ONE WAY',
            style: TextStyle(
              color: AppColors.textMuted,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _SlotRow extends StatelessWidget {
  const _SlotRow({required this.slots});

  final List<_Slot> slots;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final slot in slots)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: _SlotTile(slot: slot),
            ),
          ),
      ],
    );
  }
}

class _SlotTile extends StatelessWidget {
  const _SlotTile({required this.slot});

  final _Slot slot;

  @override
  Widget build(BuildContext context) {
    final (background, foreground, border) = switch (slot.state) {
      _SlotState.yours => (
          AppColors.navy,
          Colors.white,
          AppColors.navy,
        ),
      _SlotState.available => (
          AppColors.successSoft,
          AppColors.success,
          AppColors.success,
        ),
      _SlotState.occupied => (
          AppColors.border,
          AppColors.textMuted,
          AppColors.border,
        ),
    };

    return Container(
      height: 55,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: border),
      ),
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (slot.state == _SlotState.yours)
                Icon(
                  Icons.directions_car,
                  color: foreground,
                  size: 15,
                ),
              Text(
                slot.id,
                style: TextStyle(
                  color: foreground,
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (slot.state == _SlotState.yours)
                const Text(
                  'YOU',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 8,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({
    required this.color,
    required this.label,
  });

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 11,
          height: 11,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(
            color: AppColors.textMuted,
            fontSize: 11,
          ),
        ),
      ],
    );
  }
}

class _AvailabilitySummary extends StatelessWidget {
  const _AvailabilitySummary();

  @override
  Widget build(BuildContext context) {
    final occupancy = _occupiedSpaces / _totalSpaces;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Parking Occupancy',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              '$_occupiedSpaces / $_totalSpaces occupied',
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 11,
              ),
            ),
          ],
        ),
        const SizedBox(height: 9),
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: LinearProgressIndicator(
            value: occupancy,
            minHeight: 8,
            backgroundColor: AppColors.border,
            valueColor: const AlwaysStoppedAnimation<Color>(
              AppColors.primary,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '$_openSpaces parking spaces are currently available.',
          style: const TextStyle(
            color: AppColors.textMuted,
            fontSize: 11,
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// VEHICLE PASS VALIDITY
// ---------------------------------------------------------------------------

class _PassValidCard extends StatelessWidget {
  const _PassValidCard();

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const DriverIconBox(
              icon: Icons.event_available_outlined,
            ),
            const SizedBox(width: 13),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Pass Valid Until',
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 11,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    _passValidUntil,
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 11,
                vertical: 8,
              ),
              decoration: BoxDecoration(
                color: AppColors.successSoft,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                _passCode,
                style: TextStyle(
                  color: AppColors.success,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
