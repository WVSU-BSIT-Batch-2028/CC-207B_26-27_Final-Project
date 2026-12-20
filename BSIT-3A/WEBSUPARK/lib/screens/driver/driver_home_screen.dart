
import 'package:flutter/material.dart';
import 'package:websupark/screens/driver/driver_common.dart';
import 'package:websupark/theme/app_colors.dart';

// ---------------------------------------------------------------------------
// SAMPLE DATA
// Temporary display values. Replace with Firestore repository data later.
// ---------------------------------------------------------------------------

const String _driverName = 'Yana';
const String _vehicleName = 'White Toyota Vios';
const String _plateNumber = 'ABC-1234';
const String _passNumber = 'S123';

const String _assignedAreaName = 'P-1';
const String _assignedSlot = 'P-1-01';

const int _capacity = 50;
const int _occupied = 42;
const int _availableSpaces = _capacity - _occupied;

const List<_AreaAvailability> _otherAreas = [
  _AreaAvailability(name: 'P-1', availableSpaces: 8, isAssigned: true),
  _AreaAvailability(name: 'P-2', availableSpaces: 0),
  _AreaAvailability(name: 'P-3', availableSpaces: 17),
  _AreaAvailability(name: 'P-4', availableSpaces: 3),
];

// ---------------------------------------------------------------------------
// PARKING AREA MODEL AND STATUS HELPERS
// ---------------------------------------------------------------------------

class _AreaAvailability {
  const _AreaAvailability({
    required this.name,
    required this.availableSpaces,
    this.isAssigned = false,
  });

  final String name;
  final int availableSpaces;
  final bool isAssigned;
}

Color _areaStatusColor(int available) {
  if (available == 0) return AppColors.danger;
  if (available <= 3) return AppColors.warning;
  return AppColors.success;
}

String _areaStatusLabel(int available) {
  if (available == 0) return 'Full';
  if (available <= 3) return 'Almost Full';
  return 'Available';
}

String _greeting() {
  final hour = DateTime.now().hour;
  if (hour < 12) return 'Good Morning';
  if (hour < 18) return 'Good Afternoon';
  return 'Good Evening';
}

// ---------------------------------------------------------------------------
// DRIVER HOME SCREEN
// ---------------------------------------------------------------------------

class DriverHomeScreen extends StatelessWidget {
  const DriverHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DriverPage(
      children: [
        const _WelcomeBanner(),
        const SizedBox(height: 24),

        const DriverSectionHeader(title: 'Overview'),
        const SizedBox(height: 12),

        const _OverviewCards(),
        const SizedBox(height: 24),

        DriverColumns(
          left: const [
            DriverSectionHeader(title: 'My Vehicle'),
            SizedBox(height: 12),
            _VehicleCard(),
          ],
          right: const [
            DriverSectionHeader(title: 'Parking Availability'),
            SizedBox(height: 12),
            _AssignedAreaCard(),
            SizedBox(height: 20),
            DriverSectionHeader(title: 'Other Parking Areas'),
            SizedBox(height: 12),
            _OtherAreasCard(),
          ],
          leftFlex: 1,
          rightFlex: 1,
          gap: 20,
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// WELCOME BANNER
// ---------------------------------------------------------------------------

class _WelcomeBanner extends StatelessWidget {
  const _WelcomeBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF174F70),
            Color(0xFF2586AD),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'DRIVER PORTAL',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.5,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '${_greeting()}, $_driverName!',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Keep track of your vehicle and parking assignment.',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          const Icon(
            Icons.directions_car_outlined,
            color: Colors.white70,
            size: 54,
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// OVERVIEW CARDS
// ---------------------------------------------------------------------------

class _OverviewCards extends StatelessWidget {
  const _OverviewCards();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 700 ? 4 : 2;
        final cardWidth =
            (constraints.maxWidth - (columns - 1) * 12) / columns;

        final cards = [
          const _OverviewCard(
            title: 'Registered Vehicle',
            value: '1',
            subtitle: _plateNumber,
            icon: Icons.directions_car_outlined,
          ),
          const _OverviewCard(
            title: 'Pass Status',
            value: 'Active',
            subtitle: _passNumber,
            icon: Icons.verified_outlined,
          ),
          const _OverviewCard(
            title: 'Assigned Parking',
            value: _assignedSlot,
            subtitle: _assignedAreaName,
            icon: Icons.location_on_outlined,
          ),
          const _OverviewCard(
            title: 'Available Spaces',
            value: '$_availableSpaces',
            subtitle: 'In assigned area',
            icon: Icons.local_parking,
          ),
        ];

        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final card in cards)
              SizedBox(width: cardWidth, child: card),
          ],
        );
      },
    );
  }
}

class _OverviewCard extends StatelessWidget {
  const _OverviewCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
  });

  final String title;
  final String value;
  final String subtitle;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      elevation: 1,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFFE8ECF1)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: AppColors.primary, size: 24),
            const SizedBox(height: 14),
            Text(
              title,
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.textMuted,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10,
                color: AppColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// VEHICLE INFORMATION CARD
// ---------------------------------------------------------------------------

class _VehicleCard extends StatelessWidget {
  const _VehicleCard();

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      color: Colors.white,
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFFE8ECF1)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              height: 135,
              decoration: BoxDecoration(
                color: const Color(0xFFEAF3F8),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.directions_car,
                size: 76,
                color: Color(0xFF397D9B),
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              _vehicleName,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 10),
            const _VehicleInfoRow(
              label: 'Plate Number',
              value: _plateNumber,
            ),
            const SizedBox(height: 12),
            const _VehicleInfoRow(
              label: 'Vehicle Pass',
              value: _passNumber,
            ),
            const SizedBox(height: 12),
            const _VehicleInfoRow(
              label: 'Pass Type',
              value: 'Student / Parent',
            ),
            const SizedBox(height: 12),
            const _VehicleInfoRow(
              label: 'Pass Status',
              value: 'Active',
              valueColor: AppColors.success,
            ),
          ],
        ),
      ),
    );
  }
}

class _VehicleInfoRow extends StatelessWidget {
  const _VehicleInfoRow({
    required this.label,
    required this.value,
    this.valueColor,
  });

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textMuted,
            ),
          ),
        ),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: valueColor ?? AppColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// ASSIGNED PARKING AREA
// ---------------------------------------------------------------------------

class _AssignedAreaCard extends StatelessWidget {
  const _AssignedAreaCard();

  @override
  Widget build(BuildContext context) {
    final percentage = _occupied / _capacity;

    return Card(
      margin: EdgeInsets.zero,
      color: Colors.white,
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFFE8ECF1)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Your Assigned Area',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                _StatusLabel(
                  label: 'Available',
                  color: AppColors.success,
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              _assignedAreaName,
              style: const TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.bold,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Assigned Slot: $_assignedSlot',
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textMuted,
              ),
            ),
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Parking Occupancy',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textMuted,
                  ),
                ),
                Text(
                  '${(percentage * 100).round()}%',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: LinearProgressIndicator(
                value: percentage,
                minHeight: 9,
                backgroundColor: const Color(0xFFE8ECF1),
                valueColor: const AlwaysStoppedAnimation(
                  Color(0xFF397D9B),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _ParkingCount(
                    label: 'Occupied',
                    count: _occupied,
                  ),
                ),
                Expanded(
                  child: _ParkingCount(
                    label: 'Available',
                    count: _availableSpaces,
                  ),
                ),
                Expanded(
                  child: _ParkingCount(
                    label: 'Capacity',
                    count: _capacity,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ParkingCount extends StatelessWidget {
  const _ParkingCount({
    required this.label,
    required this.count,
  });

  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$count',
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          style: const TextStyle(
            fontSize: 10,
            color: AppColors.textMuted,
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// OTHER PARKING AREAS
// ---------------------------------------------------------------------------

class _OtherAreasCard extends StatelessWidget {
  const _OtherAreasCard();

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      color: Colors.white,
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFFE8ECF1)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          children: [
            for (final area in _otherAreas)
              _AreaRow(area: area),
          ],
        ),
      ),
    );
  }
}

class _AreaRow extends StatelessWidget {
  const _AreaRow({required this.area});

  final _AreaAvailability area;

  @override
  Widget build(BuildContext context) {
    final color = _areaStatusColor(area.availableSpaces);

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 12,
      ),
      decoration: BoxDecoration(
        color: area.isAssigned
            ? AppColors.primary.withValues(alpha: 0.08)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: Text(
              area.name,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              '${area.availableSpaces} spaces',
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.textMuted,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Align(
              alignment: Alignment.centerRight,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  _areaStatusLabel(area.availableSpaces),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// REUSABLE STATUS LABEL
// ---------------------------------------------------------------------------

class _StatusLabel extends StatelessWidget {
  const _StatusLabel({
    required this.label,
    required this.color,
  });

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}
