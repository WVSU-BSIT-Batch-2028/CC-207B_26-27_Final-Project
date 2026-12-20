import 'package:flutter/material.dart';

// ---------------------------------------------------------------------------
// DRIVER STORE: the single source of truth for every driver screen.
//
// Every screen reads from [DriverStore.instance] and rebuilds through
// ListenableBuilder, so a change made in one place shows up everywhere.
// It uses only Flutter's built-in ChangeNotifier, so no new package is needed.
//
// TODO: the async methods below simulate a backend call with a short delay.
// Replace the marked "TODO backend" lines with your repository / API calls.
// ---------------------------------------------------------------------------

const String renewalFee = '₱500.00'; // TODO: replace with repository data

/// Error with a message that is safe to show to the driver.
class DriverStoreException implements Exception {
  const DriverStoreException(this.message);

  final String message;

  @override
  String toString() => message;
}

// ---------------------------------------------------------------------------
// FORMATTING
// ---------------------------------------------------------------------------
const List<String> _fullMonths = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', 'August',
  'September', 'October', 'November', 'December',
];
const List<String> _shortMonths = [
  'Jan.', 'Feb.', 'Mar.', 'Apr.', 'May', 'June', 'July', 'Aug.', 'Sept.',
  'Oct.', 'Nov.', 'Dec.',
];

/// "March 31, 2027"
String formatLongDate(DateTime d) =>
    '${_fullMonths[d.month - 1]} ${d.day}, ${d.year}';

/// "Sept. 28"
String formatShortDate(DateTime d) => '${_shortMonths[d.month - 1]} ${d.day}';

/// "7:30 AM"
String formatTime(DateTime d) {
  final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final minute = d.minute.toString().padLeft(2, '0');
  return '$hour:$minute ${d.hour < 12 ? 'AM' : 'PM'}';
}

/// "Today · 7:30 AM" or "Sept. 28 · 2:42 PM"
String formatAlertTime(DateTime t) {
  final now = DateTime.now();
  final today = t.year == now.year && t.month == now.month && t.day == now.day;
  return '${today ? 'Today' : formatShortDate(t)} · ${formatTime(t)}';
}

// ---------------------------------------------------------------------------
// VALIDATION
// ---------------------------------------------------------------------------
final RegExp _carPlate = RegExp(r'^([A-Z]{3})(\d{3,4})$');
final RegExp _motoPlate = RegExp(r'^(\d{3,4})([A-Z]{2,3})$');
final RegExp _plateOk = RegExp(r'^([A-Z]{3}-\d{3,4}|\d{3,4}-[A-Z]{2,3})$');

/// "abc 1234" -> "ABC-1234". Text that is not a plate is only trimmed and
/// upper-cased, so [validatePlate] can reject it.
String normalizePlate(String raw) {
  final compact = raw.toUpperCase().replaceAll(RegExp(r'[\s-]+'), '');
  final car = _carPlate.firstMatch(compact);
  if (car != null) return '${car[1]}-${car[2]}';
  final moto = _motoPlate.firstMatch(compact);
  if (moto != null) return '${moto[1]}-${moto[2]}';
  return raw.trim().toUpperCase();
}

String? validatePlate(String? value) {
  final v = (value ?? '').trim();
  if (v.isEmpty) return 'Plate number is required.';
  if (!_plateOk.hasMatch(normalizePlate(v))) {
    return 'Enter a valid plate number, for example ABC-1234.';
  }
  return null;
}

String? validateVehicleType(String? value) {
  final v = (value ?? '').trim();
  if (v.isEmpty) return 'Vehicle type / model is required.';
  if (v.length < 2 || v.length > 40) {
    return 'Use between 2 and 40 characters.';
  }
  if (!RegExp(r'^[A-Za-z0-9][A-Za-z0-9 .\-]*$').hasMatch(v)) {
    return 'Use only letters, numbers, spaces, dots and dashes.';
  }
  return null;
}

String? validateDriverName(String? value) {
  final v = (value ?? '').trim();
  if (v.isEmpty) return 'Name is required.';
  if (v.length < 2 || v.length > 60) return 'Use between 2 and 60 characters.';
  if (!RegExp(r"^[\p{L}][\p{L} .'\-]*$", unicode: true).hasMatch(v)) {
    return 'Use only letters, spaces, dots, apostrophes and dashes.';
  }
  return null;
}

/// Accepts 09171234567, +639171234567 or 63917...; returns "+63 917 123 4567",
/// or null when the number is not a valid Philippine mobile number.
String? normalizeMobile(String raw) {
  var digits = raw.replaceAll(RegExp(r'[^\d+]'), '');
  if (digits.startsWith('+63')) {
    digits = '0${digits.substring(3)}';
  } else if (digits.startsWith('63') && digits.length == 12) {
    digits = '0${digits.substring(2)}';
  }
  if (!RegExp(r'^09\d{9}$').hasMatch(digits)) return null;
  final d = digits.substring(1);
  return '+63 ${d.substring(0, 3)} ${d.substring(3, 6)} ${d.substring(6)}';
}

String? validateMobile(String? value) {
  final v = (value ?? '').trim();
  if (v.isEmpty) return 'Mobile number is required.';
  if (normalizeMobile(v) == null) {
    return 'Enter a valid mobile number, for example 0917 555 0148.';
  }
  return null;
}

// ---------------------------------------------------------------------------
// MODELS
// ---------------------------------------------------------------------------
@immutable
class DriverProfile {
  const DriverProfile({required this.name, required this.mobile});

  final String name;
  final String mobile;

  DriverProfile copyWith({String? name, String? mobile}) =>
      DriverProfile(name: name ?? this.name, mobile: mobile ?? this.mobile);
}

/// The vehicle fields a driver may correct. Protected fields (vehicle id,
/// pass id, area, slot, approval status) are NOT part of this class.
@immutable
class VehicleInfo {
  const VehicleInfo({
    required this.plate,
    required this.type,
    required this.color,
  });

  final String plate;
  final String type;
  final String color;

  /// "White Toyota Vios"
  String get displayName => '$color $type';

  @override
  bool operator ==(Object other) =>
      other is VehicleInfo &&
      other.plate == plate &&
      other.type == type &&
      other.color == color;

  @override
  int get hashCode => Object.hash(plate, type, color);
}

/// Administrative pass data. Drivers can read it but never edit it.
@immutable
class ParkingPass {
  const ParkingPass({
    required this.id,
    required this.number,
    required this.type,
    required this.validUntil,
    required this.areaCode,
    required this.slot,
  });

  final String id;
  final String number; // BLUE-025
  final String type; // Blue Pass
  final DateTime validUntil;
  final String areaCode; // A
  final String slot; // A-025

  ParkingPass copyWith({DateTime? validUntil, String? areaCode, String? slot}) =>
      ParkingPass(
        id: id,
        number: number,
        type: type,
        validUntil: validUntil ?? this.validUntil,
        areaCode: areaCode ?? this.areaCode,
        slot: slot ?? this.slot,
      );
}

@immutable
class ParkingArea {
  const ParkingArea({
    required this.code,
    required this.zone,
    required this.capacity,
    required this.occupied,
  });

  final String code;
  final String zone;
  final int capacity;
  final int occupied;

  String get name => 'Area $code';
  String get longName => 'Parking Area $code';
  int get available => capacity - occupied;
}

enum RenewalStatus { pending, approved, rejected }

@immutable
class RenewalRequest {
  const RenewalRequest({
    required this.reference,
    required this.proposedVehicle,
    required this.previousVehicle,
    required this.fee,
    required this.paymentMethod,
    required this.visitDate,
    required this.status,
    required this.submittedAt,
    this.decidedAt,
    this.rejectionReason,
  });

  final String reference;

  /// What the driver asked for. Only becomes official when approved.
  final VehicleInfo proposedVehicle;

  /// The registered vehicle at the time of submitting.
  final VehicleInfo previousVehicle;
  final String fee;
  final String paymentMethod;
  final DateTime visitDate;
  final RenewalStatus status;
  final DateTime submittedAt;
  final DateTime? decidedAt;
  final String? rejectionReason;

  bool get hasVehicleChanges => proposedVehicle != previousVehicle;

  RenewalRequest decided(RenewalStatus newStatus, {String? reason}) =>
      RenewalRequest(
        reference: reference,
        proposedVehicle: proposedVehicle,
        previousVehicle: previousVehicle,
        fee: fee,
        paymentMethod: paymentMethod,
        visitDate: visitDate,
        status: newStatus,
        submittedAt: submittedAt,
        decidedAt: DateTime.now(),
        rejectionReason: reason,
      );
}

/// The renewal the driver is filling in (steps 1 to 3). Not saved until
/// submitted.
class RenewalDraft {
  RenewalDraft({
    required this.vehicle,
    this.visitDate,
    this.paymentSelected = false,
  });

  VehicleInfo vehicle;
  DateTime? visitDate;
  bool paymentSelected;
}

enum AlertCategory { parking, account }

enum AlertTone { info, success, warning, danger }

@immutable
class DriverAlert {
  const DriverAlert({
    required this.id,
    required this.category,
    required this.icon,
    required this.tone,
    required this.title,
    required this.message,
    required this.time,
  });

  final String id;
  final AlertCategory category;
  final IconData icon;
  final AlertTone tone;
  final String title;
  final String message;
  final DateTime time;
}

@immutable
class ViolationRecord {
  const ViolationRecord({
    required this.date,
    required this.title,
    required this.location,
    required this.reference,
    required this.resolved,
  });

  final DateTime date;
  final String title;
  final String location;
  final String reference;
  final bool resolved;
}

// ---------------------------------------------------------------------------
// STORE
// ---------------------------------------------------------------------------
class DriverStore extends ChangeNotifier {
  /// Public so tests can create a fresh store. The app uses [instance].
  DriverStore() {
    final now = DateTime.now();
    _alerts.addAll([
      DriverAlert(
        id: 'n1',
        category: AlertCategory.parking,
        icon: Icons.local_parking,
        tone: AlertTone.info,
        title: 'Parking Reminder',
        message:
            'Your vehicle is registered to ${assignedArea.longName}. Please park only in your assigned area.',
        time: now.subtract(const Duration(minutes: 30)),
      ),
      DriverAlert(
        id: 'n2',
        category: AlertCategory.parking,
        icon: Icons.local_parking,
        tone: AlertTone.success,
        title: 'Parking Availability',
        message:
            '${assignedArea.longName} currently has ${assignedArea.available} available spaces.',
        time: now.subtract(const Duration(minutes: 45)),
      ),
      DriverAlert(
        id: 'n3',
        category: AlertCategory.parking,
        icon: Icons.warning_amber_rounded,
        tone: AlertTone.danger,
        title: 'Violation Notice',
        message:
            'Your vehicle ${_vehicle.plate} has been reported for parking outside its assigned area.',
        time: DateTime(2026, 9, 28, 14, 42),
      ),
      DriverAlert(
        id: 'n4',
        category: AlertCategory.account,
        icon: Icons.event_outlined,
        tone: AlertTone.warning,
        title: 'Pass Expiration',
        message:
            'Your ${_pass.type} is valid until ${formatLongDate(_pass.validUntil)}.',
        time: DateTime(2026, 9, 16, 9, 0),
      ),
    ]);
  }

  static final DriverStore instance = DriverStore();

  // -- Data (TODO: load from your repository) -------------------------------
  DriverProfile _profile =
      const DriverProfile(name: 'Yana', mobile: '+63 917 555 0148');

  // Protected: set by administrators only.
  final String vehicleId = 'VEH-0001';

  VehicleInfo _vehicle = const VehicleInfo(
    plate: 'ABC-1234',
    type: 'Toyota Vios',
    color: 'White',
  );

  ParkingPass _pass = ParkingPass(
    id: 'PASS-0025',
    number: 'BLUE-025',
    type: 'Blue Pass',
    validUntil: DateTime(2027, 3, 31),
    areaCode: 'A',
    slot: 'A-025',
  );

  List<ParkingArea> _areas = const [
    ParkingArea(code: 'A', zone: 'North Campus', capacity: 50, occupied: 42),
    ParkingArea(code: 'B', zone: 'North Campus', capacity: 40, occupied: 40),
    ParkingArea(code: 'C', zone: 'North Campus', capacity: 60, occupied: 43),
    ParkingArea(code: 'D', zone: 'North Campus', capacity: 30, occupied: 27),
  ];

  final List<ViolationRecord> _violations = [
    ViolationRecord(
      date: DateTime(2026, 9, 28),
      title: 'Wrong Parking Area',
      location: 'B-014',
      reference: 'PV-0928-14',
      resolved: false,
    ),
    ViolationRecord(
      date: DateTime(2026, 9, 10),
      title: 'Wrong Parking Area',
      location: 'C-021',
      reference: 'PV-0910-07',
      resolved: true,
    ),
  ];

  /// Plates already registered by OTHER drivers.
  /// TODO backend: replace with a real uniqueness check.
  final Set<String> _otherPlates = {'XYZ-9876', 'NCR-4521'};

  final String schoolYear = '2026-2027';

  final List<DriverAlert> _alerts = [];
  final Set<String> _readIds = {'n4'};
  int _alertSeq = 4;
  int _referenceSeq = 148;

  RenewalRequest? _renewal;
  RenewalDraft? _draft;
  bool _submitting = false;

  // -- Read access ----------------------------------------------------------
  DriverProfile get profile => _profile;
  VehicleInfo get vehicle => _vehicle;
  ParkingPass get pass => _pass;
  List<ParkingArea> get areas => List.unmodifiable(_areas);
  List<ViolationRecord> get violations => List.unmodifiable(_violations);
  List<DriverAlert> get alerts => List.unmodifiable(_alerts);
  RenewalRequest? get renewal => _renewal;
  bool get isSubmitting => _submitting;

  ParkingArea get assignedArea => _areas.firstWhere(
        (a) => a.code == _pass.areaCode,
        orElse: () => _areas.first,
      );

  bool get hasPendingRenewal => _renewal?.status == RenewalStatus.pending;
  bool get canStartRenewal => !hasPendingRenewal && !_submitting;

  /// The renewal being filled in. Created on first use.
  RenewalDraft get draft => _draft ??= _freshDraft();

  bool get draftHasVehicleChanges => draft.vehicle != _vehicle;

  bool isRead(String id) => _readIds.contains(id);
  int get unreadCount => _alerts.where((a) => !isRead(a.id)).length;

  // -- Profile --------------------------------------------------------------
  Future<void> updateProfile({
    required String name,
    required String mobile,
  }) async {
    final normalizedMobile = normalizeMobile(mobile);
    if (validateDriverName(name) != null || normalizedMobile == null) {
      throw const DriverStoreException('Please enter a valid name and mobile number.');
    }
    await Future<void>.delayed(const Duration(milliseconds: 400)); // TODO backend
    _profile = _profile.copyWith(name: name.trim(), mobile: normalizedMobile);
    notifyListeners();
  }

  // -- Plate check ----------------------------------------------------------
  Future<bool> isPlateInUse(String plate) async {
    await Future<void>.delayed(const Duration(milliseconds: 250)); // TODO backend
    return _otherPlates.contains(normalizePlate(plate));
  }

  // -- Renewal flow ---------------------------------------------------------
  RenewalDraft _freshDraft() {
    final last = _renewal;
    // After a rejection the driver starts from what they sent, so they can
    // correct it. Otherwise start from the official vehicle.
    final start = last != null && last.status == RenewalStatus.rejected
        ? last.proposedVehicle
        : _vehicle;
    return RenewalDraft(vehicle: start);
  }

  /// Starts a new renewal (called when the driver taps Renew).
  void beginRenewal() {
    _draft = _freshDraft();
    notifyListeners();
  }

  void setDraftVehicle(VehicleInfo vehicle) {
    draft.vehicle = vehicle;
    notifyListeners();
  }

  void setDraftVisitDate(DateTime date) {
    draft.visitDate = date;
    notifyListeners();
  }

  void setDraftPaymentSelected(bool selected) {
    draft.paymentSelected = selected;
    notifyListeners();
  }

  /// Saves the renewal as Pending. The official vehicle is NOT changed.
  Future<RenewalRequest> submitRenewal() async {
    if (_submitting) {
      throw const DriverStoreException('Your renewal is already being submitted.');
    }
    if (hasPendingRenewal) {
      throw const DriverStoreException('You already have a pending renewal request.');
    }
    final d = draft;
    final visit = d.visitDate;
    if (!d.paymentSelected || visit == null) {
      throw const DriverStoreException('Please complete the previous renewal steps first.');
    }
    if (validatePlate(d.vehicle.plate) != null ||
        validateVehicleType(d.vehicle.type) != null ||
        d.vehicle.color.trim().isEmpty) {
      throw const DriverStoreException('Vehicle information is incomplete or invalid.');
    }

    _submitting = true;
    notifyListeners();
    try {
      if (await isPlateInUse(d.vehicle.plate)) {
        throw const DriverStoreException(
          'That plate number is already registered to another vehicle.',
        );
      }
      await Future<void>.delayed(const Duration(milliseconds: 700)); // TODO backend
      _referenceSeq++;
      final now = DateTime.now();
      final request = RenewalRequest(
        reference: 'RN-${now.year}-${_referenceSeq.toString().padLeft(4, '0')}',
        proposedVehicle: d.vehicle,
        previousVehicle: _vehicle,
        fee: renewalFee,
        paymentMethod: 'At Cashier',
        visitDate: visit,
        status: RenewalStatus.pending,
        submittedAt: now,
      );
      _renewal = request;
      _draft = null;
      _addAlert(
        category: AlertCategory.account,
        icon: Icons.autorenew,
        tone: AlertTone.warning,
        title: 'Renewal Submitted',
        message:
            'Your renewal ${request.reference} is pending verification. Visit the Admin Cashier on ${formatLongDate(visit)}.',
      );
      return request;
    } finally {
      _submitting = false;
      notifyListeners();
    }
  }

  // -- Administrator decisions ---------------------------------------------
  // The driver app has no admin screen. Your admin side (or backend listener)
  // should call these two methods when it approves or rejects a renewal.

  void approveRenewal() {
    final r = _renewal;
    if (r == null || r.status != RenewalStatus.pending) return;
    _vehicle = r.proposedVehicle; // the proposal becomes official
    final v = _pass.validUntil;
    _pass = _pass.copyWith(validUntil: DateTime(v.year + 1, v.month, v.day));
    _renewal = r.decided(RenewalStatus.approved);
    _addAlert(
      category: AlertCategory.account,
      icon: Icons.check_circle_outline,
      tone: AlertTone.success,
      title: 'Renewal Approved',
      message:
          'Your ${_pass.type} is now valid until ${formatLongDate(_pass.validUntil)}.',
    );
    notifyListeners();
  }

  void rejectRenewal(String reason) {
    final r = _renewal;
    if (r == null || r.status != RenewalStatus.pending) return;
    // The official vehicle stays exactly as it was.
    _renewal = r.decided(RenewalStatus.rejected, reason: reason.trim());
    _addAlert(
      category: AlertCategory.account,
      icon: Icons.cancel_outlined,
      tone: AlertTone.danger,
      title: 'Renewal Rejected',
      message: reason.trim(),
    );
    notifyListeners();
  }

  /// Administrators move a driver to another area / slot.
  void updateAssignment({required String areaCode, required String slot}) {
    if (!_areas.any((a) => a.code == areaCode)) return;
    _pass = _pass.copyWith(areaCode: areaCode, slot: slot);
    _addAlert(
      category: AlertCategory.parking,
      icon: Icons.local_parking,
      tone: AlertTone.info,
      title: 'Parking Assignment Updated',
      message: 'You are now assigned to ${assignedArea.longName}, slot $slot.',
    );
    notifyListeners();
  }

  // -- Parking availability -------------------------------------------------
  Future<void> refreshParking() async {
    await Future<void>.delayed(const Duration(milliseconds: 500)); // TODO backend
    _areas = List.of(_areas); // replace with the freshly fetched areas
    notifyListeners();
  }

  // -- Notifications --------------------------------------------------------
  void markAlertRead(String id) {
    if (_readIds.add(id)) notifyListeners();
  }

  void markAllAlertsRead() {
    _readIds.addAll(_alerts.map((a) => a.id));
    notifyListeners();
  }

  void _addAlert({
    required AlertCategory category,
    required IconData icon,
    required AlertTone tone,
    required String title,
    required String message,
  }) {
    _alertSeq++;
    _alerts.insert(
      0,
      DriverAlert(
        id: 'n$_alertSeq',
        category: category,
        icon: icon,
        tone: tone,
        title: title,
        message: message,
        time: DateTime.now(),
      ),
    );
  }
}
