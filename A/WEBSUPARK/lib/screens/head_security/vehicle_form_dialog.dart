import 'package:flutter/material.dart';
import 'package:websupark/data/sample_parking_areas.dart';
import 'package:websupark/models/pass_type.dart';
import 'package:websupark/screens/head_security/head_data.dart';
import 'package:websupark/screens/head_security/head_models.dart';
import 'package:websupark/screens/head_security/head_widgets.dart';
import 'package:websupark/theme/app_colors.dart';
import 'package:websupark/utils/pass_number.dart';
import 'package:websupark/utils/validators.dart';

/// Small label above a form control.
Widget _label(String text) => Padding(
  padding: const EdgeInsets.only(top: 14, bottom: 6),
  child: Text(
    text,
    style: const TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: AppColors.textMuted,
    ),
  ),
);

/// Which kind of pass the form is for. It decides which pass types can be chosen.
/// parking = the three passes WITH a parking privilege (assigned area + slot).
/// yellow  = the Yellow pass, "Without parking privilege" (visitors, drop-off).
enum VehicleKind { parking, yellow }

/// Create / Update form for one registered vehicle
/// (driver + vehicle + pass are saved together).
class VehicleFormDialog extends StatefulWidget {
  const VehicleFormDialog({
    super.key,
    required this.all,
    required this.kind,
    this.existing,
  });

  /// Parking-assignment vehicle or Yellow-pass vehicle.
  final VehicleKind kind;

  /// Every registered vehicle (used to hide slots that are already taken).
  final List<HeadVehicle> all;

  /// null = "Add vehicle", otherwise "Edit vehicle".
  final HeadVehicle? existing;

  @override
  State<VehicleFormDialog> createState() => _VehicleFormDialogState();
}

class _VehicleFormDialogState extends State<VehicleFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _driver;
  late final TextEditingController _mobile;
  late final TextEditingController _plate;
  late final TextEditingController _model;
  late final TextEditingController _color;
  late final TextEditingController _passNumber;
  late final TextEditingController _purpose;

  late PassType _type;
  String? _areaId;
  String? _slotId;
  late DateTime _validUntil;
  bool _saving = false;
  String? _error;

  HeadVehicle? get _existing => widget.existing;

  /// Pass types offered by the form for this kind of vehicle.
  List<PassType> get _allowedTypes => widget.kind == VehicleKind.yellow
      ? const [PassType.withoutParking]
      : [
          for (final t in PassType.values)
            if (t.hasParkingPrivilege) t,
        ];

  /// The pass number is the document ID, so it cannot change once created.
  bool get _passNumberLocked => _existing != null && _existing!.passNumber != '-';

  @override
  void initState() {
    super.initState();
    final v = _existing;
    _driver = TextEditingController(text: v?.driverName ?? '');
    _mobile = TextEditingController(text: v?.mobile ?? '');
    _plate = TextEditingController(text: v?.plate ?? '');
    _model = TextEditingController(text: v?.makeModel ?? '');
    _color = TextEditingController(text: v?.color ?? '');
    _passNumber = TextEditingController(
      text: v == null || v.passNumber == '-' ? '' : v.passNumber,
    );
    _purpose = TextEditingController(text: v?.purpose ?? '');
    _type = (v?.passType != null &&
        _allowedTypes.contains(v?.passType))
    ? v!.passType!
    : _allowedTypes.first;
    _areaId = v?.assignedAreaId;
    _slotId = v?.assignedSlot;
    _validUntil =
        v?.validUntil ?? DateTime.now().add(const Duration(days: 365));
  }

  @override
  void dispose() {
    for (final c in [
      _driver,
      _mobile,
      _plate,
      _model,
      _color,
      _passNumber,
      _purpose,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  // ---------- Area / slot choices ----------

  List<String> get _allowedAreas => [
    for (final a in sampleParkingAreas)
      if (a.allowedPassTypes.contains(_type)) a.id,
  ];

  /// Slots P-6-01 ... P-6-19 of the chosen area that no other pass uses.
  List<String> get _freeSlots {
    if (_areaId == null) return const [];
    final area = sampleParkingAreas.where((a) => a.id == _areaId);
    if (area.isEmpty) return const [];
    final taken = {
      for (final v in widget.all)
        if (v.vehicleId != _existing?.vehicleId && v.assignedSlot != null)
          v.assignedSlot!,
    };
    return [
      for (var n = 1; n <= area.first.capacity; n++)
        if (!taken.contains('$_areaId-${n.toString().padLeft(2, '0')}'))
          '$_areaId-${n.toString().padLeft(2, '0')}',
    ];
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _validUntil,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _validUntil = picked);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final hasParking = _type.hasParkingPrivilege;
    if (hasParking && (_areaId == null || _slotId == null)) {
      setState(() => _error = 'Choose a parking area and a slot for this pass.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await HeadData.saveVehicle(
        VehicleInput(
          driverName: _driver.text.trim(),
          mobile: _mobile.text.trim(),
          plate: _plate.text.trim().toUpperCase(),
          makeModel: _model.text.trim(),
          color: _color.text.trim(),
          // "s - 124" is saved as "S124".
          passNumber: _passNumberLocked
              ? _passNumber.text.trim()
              : normalizePassNumber(_passNumber.text),
          passType: _type,
          validUntil: DateTime(
            _validUntil.year,
            _validUntil.month,
            _validUntil.day,
            23,
            59,
          ),
          areaId: hasParking ? _areaId : null,
          slotId: hasParking ? _slotId : null,
          purpose: hasParking || _purpose.text.trim().isEmpty
              ? null
              : _purpose.text.trim(),
        ),
        existing: _existing,
        all: widget.all,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = friendlyError(e);
        });
      }
    }
  }

  String? _required(String? v, String what) =>
      (v ?? '').trim().isEmpty ? 'Enter $what' : null;

  @override
  Widget build(BuildContext context) {
    final editing = _existing != null;
    final isYellow = widget.kind == VehicleKind.yellow;
    final slots = _freeSlots;

    return AlertDialog(
      title: Text(
        editing
            ? (isYellow ? 'Edit yellow pass vehicle' : 'Edit vehicle')
            : (isYellow ? 'Add yellow pass vehicle' : 'Add vehicle'),
      ),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _label('DRIVER'),
                TextFormField(
                  controller: _driver,
                  decoration: const InputDecoration(hintText: 'Full name'),
                  validator: validateFullName,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _mobile,
                  decoration: const InputDecoration(
                    hintText: 'Mobile number, e.g. +63 917 555 0148',
                  ),
                  validator: (v) => _required(v, 'the mobile number'),
                ),
                _label('VEHICLE'),
                TextFormField(
                  controller: _plate,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    hintText: 'Plate number, e.g. ABC 1234',
                  ),
                  validator: validatePlateNumber,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _model,
                  decoration: const InputDecoration(
                    hintText: 'Make and model, e.g. Toyota Vios',
                  ),
                  validator: (v) => _required(v, 'the make and model'),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _color,
                  decoration: const InputDecoration(hintText: 'Color'),
                  validator: (v) => _required(v, 'the color'),
                ),
                _label('PASS'),
                TextFormField(
                  controller: _passNumber,
                  readOnly: _passNumberLocked,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(
                    hintText: 'Pass number, e.g. ${passNumberExample(_type)}',
                    // Parking passes: letter + 3 digits. Yellow: 3 digits.
                    helperText: _passNumberLocked
                        ? 'The pass number cannot be changed.'
                        : passNumberRule(_type),
                  ),
                  // A pass that already exists keeps its number as it is.
                  validator: _passNumberLocked
                      ? null
                      : (v) => validatePassNumberForType(v, _type),
                ),
                const SizedBox(height: 10),
                HeadDropdown<PassType>(
                  value: _type,
                  width: double.infinity,
                  items: [
                    for (final t in _allowedTypes)
                      DropdownMenuItem(value: t, child: Text(t.label)),
                  ],
                  onChanged: (t) => setState(() {
                    _type = t ?? _type;
                    if (!_allowedAreas.contains(_areaId)) {
                      _areaId = null;
                      _slotId = null;
                    }
                  }),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(Icons.event_outlined, size: 18),
                  label: Text('Valid until ${formatDate(_validUntil)}'),
                ),
                if (_type.hasParkingPrivilege) ...[
                  _label('PARKING ASSIGNMENT'),
                  HeadDropdown<String?>(
                    value: _areaId,
                    width: double.infinity,
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Choose parking area'),
                      ),
                      for (final id in _allowedAreas)
                        DropdownMenuItem<String?>(
                          value: id,
                          child: Text(
                            '$id · ${sampleParkingAreas.firstWhere((a) => a.id == id).name}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (id) => setState(() {
                      _areaId = id;
                      _slotId = null;
                    }),
                  ),
                  const SizedBox(height: 10),
                  HeadDropdown<String?>(
                    value: slots.contains(_slotId) ? _slotId : null,
                    width: double.infinity,
                    items: [
                      DropdownMenuItem<String?>(
                        value: null,
                        child: Text(
                          _areaId == null
                              ? 'Choose an area first'
                              : slots.isEmpty
                              ? 'No free slots in this area'
                              : 'Choose slot',
                        ),
                      ),
                      for (final id in slots)
                        DropdownMenuItem<String?>(value: id, child: Text(id)),
                    ],
                    onChanged: (id) => setState(() => _slotId = id),
                  ),
                ] else ...[
                  _label('PURPOSE OF VISIT (OPTIONAL)'),
                  TextFormField(
                    controller: _purpose,
                    decoration: const InputDecoration(
                      hintText: 'e.g. Student drop-off',
                    ),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  Text(
                    _error!,
                    style: const TextStyle(color: AppColors.danger),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(editing ? 'Save changes' : 'Add vehicle'),
        ),
      ],
    );
  }
}

/// Create / Update form for one outside (temporary) vehicle record.
class OutsideFormDialog extends StatefulWidget {
  const OutsideFormDialog({super.key, this.existing});

  final OutsideRecord? existing;

  @override
  State<OutsideFormDialog> createState() => _OutsideFormDialogState();
}

class _OutsideFormDialogState extends State<OutsideFormDialog> {
  static const _categories = [
    'Delivery rider',
    'Courier',
    'Visitor',
    'Contractor',
    'Other',
  ];

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _plate;
  late final TextEditingController _purpose;
  late final TextEditingController _destination;
  late String _category;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final r = widget.existing;
    _plate = TextEditingController(text: r?.plate ?? '');
    _purpose = TextEditingController(text: r?.purpose ?? '');
    _destination = TextEditingController(text: r?.destination ?? '');
    _category = _categories.contains(r?.category) ? r!.category : _categories.first;
  }

  @override
  void dispose() {
    _plate.dispose();
    _purpose.dispose();
    _destination.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final plate = _plate.text.trim().toUpperCase();
      final purpose = _purpose.text.trim();
      final destination = _destination.text.trim();
      final existing = widget.existing;

      if (existing == null) {
        await HeadData.addOutside(
          plate: plate,
          category: _category,
          purpose: purpose,
          destination: destination,
        );
      } else {
        await HeadData.updateOutside(
          existing.id,
          plate: plate,
          category: _category,
          purpose: purpose,
          destination: destination,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = friendlyError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.existing != null;

    return AlertDialog(
      title: Text(editing ? 'Edit outside vehicle' : 'Add outside vehicle'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  controller: _plate,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(hintText: 'Plate number'),
                  validator: validatePlateNumber,
                ),
                _label('TYPE'),
                HeadDropdown<String>(
                  value: _category,
                  width: double.infinity,
                  items: [
                    for (final c in _categories)
                      DropdownMenuItem(value: c, child: Text(c)),
                  ],
                  onChanged: (c) => setState(() => _category = c ?? _category),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _purpose,
                  decoration: const InputDecoration(hintText: 'Purpose'),
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? 'Enter the purpose' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _destination,
                  decoration: const InputDecoration(hintText: 'Destination'),
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? 'Enter the destination' : null,
                ),
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  Text(
                    _error!,
                    style: const TextStyle(color: AppColors.danger),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(editing ? 'Save changes' : 'Add record'),
        ),
      ],
    );
  }
}