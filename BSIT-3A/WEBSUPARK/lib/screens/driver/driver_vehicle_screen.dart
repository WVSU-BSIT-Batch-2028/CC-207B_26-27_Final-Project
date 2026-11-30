
import 'package:flutter/material.dart';
import 'package:websupark/screens/driver/driver_common.dart';
import 'package:websupark/screens/driver/renewal_common.dart';
import 'package:websupark/theme/app_colors.dart';
import 'package:websupark/widgets/status_chip.dart';

// ---------------------------------------------------------------------------
// SAMPLE VEHICLE DATA
// TODO: Replace these values with repository data.
// ---------------------------------------------------------------------------

const String _vehicleName = 'White Toyota Vios';
const String _plateNumber = 'ABC-1234';
const String _passNumber = 'S123';
const String _passType = 'Blue Pass';
const String _passExpiration = 'March 31, 2027';

const String _assignedArea = 'P-1';
const String _assignedSlot = 'P-1-01';

const List<String> _months = [
  'January', 'February', 'March', 'April',
  'May', 'June', 'July', 'August',
  'September', 'October', 'November', 'December',
];

String _formatDate(DateTime date) =>
    '${_months[date.month - 1]} ${date.day}, ${date.year}';

class _Detail {
  const _Detail({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;
}

const List<_Detail> _details = [
  _Detail(label: 'Driver Name', value: 'Yana', icon: Icons.person_outline),
  _Detail(
    label: 'Mobile Number',
    value: '+63 917 555 0148',
    icon: Icons.phone_outlined,
  ),
  _Detail(
    label: 'Vehicle Plate Number',
    value: _plateNumber,
    icon: Icons.confirmation_number_outlined,
  ),
  _Detail(
    label: 'Vehicle Color',
    value: 'White',
    icon: Icons.palette_outlined,
  ),
  _Detail(
    label: 'Vehicle Type',
    value: 'Toyota Vios',
    icon: Icons.directions_car_outlined,
  ),
  _Detail(
    label: 'Vehicle Pass Number',
    value: _passNumber,
    icon: Icons.badge_outlined,
  ),
  _Detail(
    label: 'Pass Type',
    value: _passType,
    icon: Icons.credit_card_outlined,
  ),
  _Detail(
    label: 'Pass Expiration',
    value: _passExpiration,
    icon: Icons.event_outlined,
  ),
];

// ---------------------------------------------------------------------------
// DRIVER VEHICLE SCREEN
// ---------------------------------------------------------------------------

class DriverVehicleScreen extends StatefulWidget {
  const DriverVehicleScreen({super.key});

  @override
  State<DriverVehicleScreen> createState() =>
      _DriverVehicleScreenState();
}

class _DriverVehicleScreenState extends State<DriverVehicleScreen> {
  bool _renewalSubmitted = false;

  void _showRenewalDialog() {
    showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (_) => _RenewalDialog(
        onSubmitted: () {
          setState(() {
            _renewalSubmitted = true;
          });
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DriverPage(
      maxWidth: 850,
      children: [
        const DriverHeader(
          title: 'My Vehicle',
          subtitle: 'View your registered vehicle and pass information',
          icon: Icons.directions_car_outlined,
        ),
        const SizedBox(height: 22),
        const _VehicleBanner(),
        const SizedBox(height: 24),
        const DriverSectionHeader(title: 'Vehicle Information'),
        const SizedBox(height: 12),
        const _VehicleInformationCard(),
        const SizedBox(height: 24),
        const DriverSectionHeader(title: 'Parking Assignment'),
        const SizedBox(height: 12),
        const _ParkingAssignmentCard(),
        const SizedBox(height: 24),
        const DriverSectionHeader(title: 'Vehicle Pass'),
        const SizedBox(height: 12),
        const _PassInformationCard(),
        const SizedBox(height: 24),
        const DriverSectionHeader(title: 'Pass Renewal'),
        const SizedBox(height: 12),
        _PassRenewalCard(
          renewalSubmitted: _renewalSubmitted,
          onRenew: _showRenewalDialog,
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// VEHICLE BANNER
// ---------------------------------------------------------------------------

class _VehicleBanner extends StatelessWidget {
  const _VehicleBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.navy,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.directions_car_outlined,
              color: Colors.white,
              size: 29,
            ),
          ),
          const SizedBox(width: 15),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _vehicleName,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: 5),
                Text(
                  '$_plateNumber  ·  $_passNumber',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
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
    );
  }
}

// ---------------------------------------------------------------------------
// VEHICLE INFORMATION
// ---------------------------------------------------------------------------

class _VehicleInformationCard extends StatelessWidget {
  const _VehicleInformationCard();

  @override
  Widget build(BuildContext context) {
    final vehicleDetails = _details
        .where(
          (detail) =>
              detail.label == 'Vehicle Plate Number' ||
              detail.label == 'Vehicle Color' ||
              detail.label == 'Vehicle Type',
        )
        .toList();

    return _InformationCard(
      children: [
        for (var i = 0; i < vehicleDetails.length; i++) ...[
          _DetailRow(detail: vehicleDetails[i]),
          if (i != vehicleDetails.length - 1)
            const Divider(height: 1, color: AppColors.border),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// PARKING ASSIGNMENT
// ---------------------------------------------------------------------------

class _ParkingAssignmentCard extends StatelessWidget {
  const _ParkingAssignmentCard();

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                const DriverIconBox(
                  icon: Icons.local_parking_outlined,
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Assigned Parking Area',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 11,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        _assignedArea,
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 16,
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
            const Divider(height: 25, color: AppColors.border),
            Row(
              children: [
                const Expanded(
                  child: _AssignmentDetail(
                    label: 'Parking Slot',
                    value: _assignedSlot,
                  ),
                ),
                Container(
                  height: 35,
                  width: 1,
                  color: AppColors.border,
                ),
                const SizedBox(width: 16),
                const Expanded(
                  child: _AssignmentDetail(
                    label: 'Parking Area',
                    value: _assignedArea,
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

class _AssignmentDetail extends StatelessWidget {
  const _AssignmentDetail({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: AppColors.textMuted,
            fontSize: 11,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          value,
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// VEHICLE PASS INFORMATION
// ---------------------------------------------------------------------------

class _PassInformationCard extends StatelessWidget {
  const _PassInformationCard();

  @override
  Widget build(BuildContext context) {
    final passDetails = _details
        .where(
          (detail) =>
              detail.label == 'Driver Name' ||
              detail.label == 'Mobile Number' ||
              detail.label == 'Vehicle Pass Number' ||
              detail.label == 'Pass Type' ||
              detail.label == 'Pass Expiration',
        )
        .toList();

    return _InformationCard(
      children: [
        for (var i = 0; i < passDetails.length; i++) ...[
          _DetailRow(detail: passDetails[i]),
          if (i != passDetails.length - 1)
            const Divider(height: 1, color: AppColors.border),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// PASS RENEWAL CARD
// ---------------------------------------------------------------------------

class _PassRenewalCard extends StatelessWidget {
  const _PassRenewalCard({
    required this.renewalSubmitted,
    required this.onRenew,
  });

  final bool renewalSubmitted;
  final VoidCallback onRenew;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const DriverIconBox(
                  icon: Icons.autorenew_rounded,
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Vehicle Pass Renewal',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Keep your vehicle pass active by renewing it.',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                StatusChip(
                  label: renewalSubmitted ? 'SUBMITTED' : 'ACTIVE',
                  kind: renewalSubmitted
                      ? StatusKind.neutral
                      : StatusKind.success,
                ),
              ],
            ),
            const SizedBox(height: 18),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.event_outlined,
                    color: AppColors.textMuted,
                    size: 19,
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Current Pass Expiration',
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  Text(
                    _passExpiration,
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: renewalSubmitted ? null : onRenew,
                icon: Icon(
                  renewalSubmitted
                      ? Icons.check_circle_outline
                      : Icons.autorenew_rounded,
                  size: 18,
                ),
                label: Text(
                  renewalSubmitted
                      ? 'Renewal Request Submitted'
                      : 'Renew Pass',
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.navy,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: AppColors.border,
                  disabledForegroundColor: AppColors.textMuted,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// FOUR-STEP RENEWAL DIALOG
// ---------------------------------------------------------------------------

class _RenewalDialog extends StatefulWidget {
  const _RenewalDialog({
    required this.onSubmitted,
  });

  final VoidCallback onSubmitted;

  @override
  State<_RenewalDialog> createState() => _RenewalDialogState();
}

class _RenewalDialogState extends State<_RenewalDialog> {
  int _step = 1;

  bool _cashierSelected = false;
  bool _confirmed = false;

  DateTime? _visitDate;
  String? _dateError;

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    var first = today;
    while (first.weekday > DateTime.friday) {
      first = first.add(const Duration(days: 1));
    }

    final picked = await showDatePicker(
      context: context,
      initialDate: _visitDate ?? first,
      firstDate: today,
      lastDate: today.add(const Duration(days: 60)),
      selectableDayPredicate: (day) =>
          day.weekday <= DateTime.friday,
    );

    if (picked != null) {
      setState(() {
        _visitDate = picked;
        _dateError = null;
      });
    }
  }

  void _nextStep() {
    if (_step == 1) {
      if (!_cashierSelected) return;

      setState(() => _step = 2);
      return;
    }

    if (_step == 2) {
      if (_visitDate == null) {
        setState(() {
          _dateError = 'Please choose a visit date.';
        });
        return;
      }

      setState(() => _step = 3);
    }
  }

  void _previousStep() {
    if (_step > 1 && _step < 4) {
      setState(() => _step--);
    }
  }

  void _submit() {
    if (!_confirmed || _step != 3) return;

    // Notify the parent screen immediately.
    // This disables the Renew Pass button.
    widget.onSubmitted();

    // Keep the dialog open and show the confirmation.
    setState(() {
      _step = 4;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 20,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: 560,
          maxHeight: 720,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildHeader(),
            _buildProgress(),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 18, 22, 12),
                child: _buildStepContent(),
              ),
            ),
            _buildFooter(),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final titles = {
      1: 'Payment Method',
      2: 'Visit Details',
      3: 'Review Renewal',
      4: 'Submitted',
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 18, 14, 14),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.autorenew_rounded,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Vehicle Pass Renewal',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  _step == 4
                      ? 'Your renewal request has been submitted.'
                      : 'Step $_step of 3 · ${titles[_step]}',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close),
            tooltip: 'Close',
          ),
        ],
      ),
    );
  }

  Widget _buildProgress() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 22),
      child: Row(
        children: [
          for (var i = 1; i <= 4; i++)
            Expanded(
              child: Container(
                height: 4,
                margin: EdgeInsets.only(right: i < 4 ? 6 : 0),
                decoration: BoxDecoration(
                  color: i <= _step
                      ? AppColors.primary
                      : AppColors.border,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildStepContent() {
    switch (_step) {
      case 1:
        return _buildPaymentStep();
      case 2:
        return _buildVisitStep();
      case 3:
        return _buildReviewStep();
      case 4:
        return _buildSubmittedStep();
      default:
        return const SizedBox.shrink();
    }
  }

  // -------------------------------------------------------------------------
  // STEP 1: PAYMENT METHOD
  // -------------------------------------------------------------------------

  Widget _buildPaymentStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _RenewalHeading(
          title: 'Pay at Cashier',
          subtitle: 'Choose how you will pay for your vehicle pass renewal.',
        ),
        const SizedBox(height: 18),
        _RenewalInfoCard(
          children: const [
            _RenewalInfoRow(label: 'Vehicle', value: renewalVehicle),
            _RenewalInfoRow(label: 'Plate Number', value: renewalPlate),
            _RenewalInfoRow(label: 'Current Pass', value: renewalPass),
            _RenewalInfoRow(label: 'Pass Type', value: renewalPassType),
          ],
        ),
        const SizedBox(height: 20),
        const Text(
          'Payment Method',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 10),
        InkWell(
          onTap: () {
            setState(() {
              _cashierSelected = !_cashierSelected;
            });
          },
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: _cashierSelected
                  ? AppColors.primary.withValues(alpha: 0.06)
                  : Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _cashierSelected
                    ? AppColors.primary
                    : AppColors.border,
                width: _cashierSelected ? 1.5 : 1,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.account_balance_outlined,
                  color: _cashierSelected
                      ? AppColors.primary
                      : AppColors.textMuted,
                  size: 25,
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Pay at Admin Cashier',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Visit the Admin Cashier to pay the renewal fee.',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  _cashierSelected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  color: _cashierSelected
                      ? AppColors.primary
                      : AppColors.textMuted,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        _buildFeeCard(),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // STEP 2: VISIT DETAILS
  // -------------------------------------------------------------------------

  Widget _buildVisitStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _RenewalHeading(
          title: 'Admin payment details',
          subtitle: 'Choose your preferred date to visit the Admin Cashier.',
        ),
        const SizedBox(height: 18),
        _RenewalInfoCard(
          children: const [
            _RenewalInfoRow(
              label: 'Payment Location',
              value: 'Admin Cashier',
            ),
            _RenewalInfoRow(
              label: 'Office Hours',
              value: 'Mon–Fri, 8:00 AM–5:00 PM',
            ),
          ],
        ),
        const SizedBox(height: 20),
        const Text(
          'Preferred Visit Date',
          style: TextStyle(
            fontSize: 12,
            color: AppColors.textMuted,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 7),
        InkWell(
          onTap: _pickDate,
          borderRadius: BorderRadius.circular(10),
          child: InputDecorator(
            decoration: InputDecoration(
              hintText: 'Select a date',
              errorText: _dateError,
              suffixIcon: const Icon(
                Icons.calendar_today_outlined,
                size: 18,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 14,
              ),
            ),
            child: Text(
              _visitDate == null
                  ? 'Select a date'
                  : _formatDate(_visitDate!),
              style: TextStyle(
                fontSize: 13,
                color: _visitDate == null
                    ? AppColors.textMuted
                    : AppColors.textPrimary,
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.help_outline,
                size: 19,
                color: AppColors.primary,
              ),
              SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'What to bring',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Your current vehicle pass, valid ID, and $renewalFee payment.',
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _buildFeeCard(),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // STEP 3: REVIEW
  // -------------------------------------------------------------------------

  Widget _buildReviewStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _RenewalHeading(
          title: 'Review your renewal',
          subtitle:
              'Make sure the information below is correct before submitting.',
        ),
        const SizedBox(height: 18),
        _RenewalInfoCard(
          children: [
            const _RenewalInfoRow(label: 'Vehicle', value: renewalVehicle),
            const _RenewalInfoRow(
              label: 'Plate Number',
              value: renewalPlate,
            ),
            const _RenewalInfoRow(
              label: 'Current Pass',
              value: renewalPass,
            ),
            const _RenewalInfoRow(
              label: 'Pass Type',
              value: renewalPassType,
            ),
            const _RenewalInfoRow(
              label: 'Valid Until',
              value: renewalValidUntil,
            ),
            _RenewalInfoRow(
              label: 'Visit Date',
              value: _visitDate == null
                  ? 'Not selected'
                  : _formatDate(_visitDate!),
            ),
            const _RenewalInfoRow(
              label: 'Payment',
              value: 'At Admin Cashier',
            ),
            const _RenewalInfoRow(
              label: 'Renewal Fee',
              value: renewalFee,
              emphasize: true,
            ),
          ],
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Checkbox(
                value: _confirmed,
                onChanged: (value) {
                  setState(() {
                    _confirmed = value ?? false;
                  });
                },
                visualDensity: VisualDensity.compact,
              ),
              const Expanded(
                child: Padding(
                  padding: EdgeInsets.only(top: 9),
                  child: Text(
                    'I confirm that the information provided is accurate and complete.',
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.4,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // STEP 4: RENEWAL SUBMITTED
  // -------------------------------------------------------------------------

  Widget _buildSubmittedStep() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.10),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_circle_outline_rounded,
                color: AppColors.primary,
                size: 48,
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'Renewal Request Submitted!',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Your vehicle pass renewal request has been successfully submitted.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.5,
                color: AppColors.textMuted,
              ),
            ),
            const SizedBox(height: 22),
            _RenewalInfoCard(
              children: [
                const _RenewalInfoRow(
                  label: 'Vehicle',
                  value: renewalVehicle,
                ),
                const _RenewalInfoRow(
                  label: 'Pass Number',
                  value: renewalPass,
                ),
                _RenewalInfoRow(
                  label: 'Visit Date',
                  value: _visitDate == null
                      ? 'Not selected'
                      : _formatDate(_visitDate!),
                ),
                const _RenewalInfoRow(
                  label: 'Payment',
                  value: 'Pending at Admin Cashier',
                ),
                const _RenewalInfoRow(
                  label: 'Renewal Fee',
                  value: renewalFee,
                  emphasize: true,
                ),
              ],
            ),
            const SizedBox(height: 18),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline,
                    color: AppColors.primary,
                    size: 19,
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Please visit the Admin Cashier on your selected date to complete your payment. Bring your current vehicle pass and valid ID.',
                      style: TextStyle(
                        fontSize: 11,
                        height: 1.5,
                        color: AppColors.textMuted,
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

  // -------------------------------------------------------------------------
  // RENEWAL FEE
  // -------------------------------------------------------------------------

  Widget _buildFeeCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Row(
        children: [
          Expanded(
            child: Text(
              'Renewal Fee',
              style: TextStyle(
                color: AppColors.textMuted,
                fontSize: 13,
              ),
            ),
          ),
          Text(
            renewalFee,
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // DIALOG FOOTER
  // -------------------------------------------------------------------------

  Widget _buildFooter() {
    if (_step == 4) {
      return Container(
        padding: const EdgeInsets.fromLTRB(22, 14, 22, 20),
        decoration: const BoxDecoration(
          border: Border(
            top: BorderSide(color: AppColors.border),
          ),
        ),
        child: SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: () => Navigator.pop(context),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.navy,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text('Done'),
          ),
        ),
      );
    }

    final canContinue = _step == 1
        ? _cashierSelected
        : _step == 2
            ? _visitDate != null
            : _confirmed;

    return Container(
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 20),
      decoration: const BoxDecoration(
        border: Border(
          top: BorderSide(color: AppColors.border),
        ),
      ),
      child: Row(
        children: [
          if (_step > 1)
            Expanded(
              child: OutlinedButton(
                onPressed: _previousStep,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.textPrimary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  side: const BorderSide(color: AppColors.border),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: const Text('Back'),
              ),
            ),
          if (_step > 1) const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: ElevatedButton(
              onPressed: canContinue
                  ? (_step == 3 ? _submit : _nextStep)
                  : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.navy,
                foregroundColor: Colors.white,
                disabledBackgroundColor: AppColors.border,
                disabledForegroundColor: AppColors.textMuted,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(_step == 3 ? 'Submit Renewal' : 'Continue'),
                  const SizedBox(width: 8),
                  Icon(
                    _step == 3
                        ? Icons.check_circle_outline
                        : Icons.arrow_forward_rounded,
                    size: 18,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// RENEWAL DIALOG COMPONENTS
// ---------------------------------------------------------------------------

class _RenewalHeading extends StatelessWidget {
  const _RenewalHeading({
    required this.title,
    required this.subtitle,
  });

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          subtitle,
          style: const TextStyle(
            fontSize: 12,
            height: 1.4,
            color: AppColors.textMuted,
          ),
        ),
      ],
    );
  }
}

class _RenewalInfoCard extends StatelessWidget {
  const _RenewalInfoCard({
    required this.children,
  });

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: children,
      ),
    );
  }
}

class _RenewalInfoRow extends StatelessWidget {
  const _RenewalInfoRow({
    required this.label,
    required this.value,
    this.emphasize = false,
  });

  final String label;
  final String value;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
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
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 12,
                fontWeight: emphasize
                    ? FontWeight.w800
                    : FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// REUSABLE VEHICLE INFORMATION COMPONENTS
// ---------------------------------------------------------------------------

class _InformationCard extends StatelessWidget {
  const _InformationCard({
    required this.children,
  });

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 5,
        ),
        child: Column(children: children),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.detail,
  });

  final _Detail detail;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: Row(
        children: [
          Icon(
            detail.icon,
            color: AppColors.textMuted,
            size: 18,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              detail.label,
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 12,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              detail.value,
              textAlign: TextAlign.end,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
