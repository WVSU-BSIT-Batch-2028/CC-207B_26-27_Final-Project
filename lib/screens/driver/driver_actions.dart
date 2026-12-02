import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:websupark/screens/driver/driver_common.dart';
import 'package:websupark/screens/driver/driver_store.dart';
import 'package:websupark/theme/app_colors.dart';
import 'package:websupark/widgets/status_chip.dart';

// Shared feedback, dialogs and edit sheets for the driver screens.

// ---------------------------------------------------------------------------
// RENEWAL STATUS -> LABEL / CHIP COLOR (one place, so every screen agrees)
// ---------------------------------------------------------------------------
String renewalLabel(RenewalStatus status) => switch (status) {
      RenewalStatus.pending => 'Pending',
      RenewalStatus.approved => 'Approved',
      RenewalStatus.rejected => 'Rejected',
    };

StatusKind renewalKind(RenewalStatus status) => switch (status) {
      RenewalStatus.pending => StatusKind.warning,
      RenewalStatus.approved => StatusKind.success,
      RenewalStatus.rejected => StatusKind.danger,
    };

Color renewalColor(RenewalStatus status) => switch (status) {
      RenewalStatus.pending => AppColors.warning,
      RenewalStatus.approved => AppColors.success,
      RenewalStatus.rejected => AppColors.danger,
    };

// ---------------------------------------------------------------------------
// FEEDBACK
// ---------------------------------------------------------------------------
void showDriverSnack(BuildContext context, String message,
    {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: error ? AppColors.danger : null,
        behavior: SnackBarBehavior.floating,
      ),
    );
}

Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'Cancel',
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(cancelLabel),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

Future<void> showInfoDialog(
  BuildContext context, {
  required String title,
  required String message,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}

// ---------------------------------------------------------------------------
// EDIT SHEETS
// ---------------------------------------------------------------------------
const List<String> driverVehicleColors = [
  'White', 'Black', 'Silver', 'Gray', 'Red', 'Blue', 'Green', 'Yellow',
  'Brown', 'Orange', 'Other',
];

Future<T?> _showSheet<T>(BuildContext context, Widget sheet) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: AppColors.surface,
    builder: (_) => DriverTextScale(child: sheet),
  );
}

/// Opens the vehicle editor. Returns the corrected vehicle, or null when the
/// driver cancelled (nothing is changed in that case).
Future<VehicleInfo?> showVehicleEditor(
  BuildContext context, {
  required VehicleInfo initial,
}) =>
    _showSheet<VehicleInfo>(context, _VehicleEditorSheet(initial: initial));

/// Opens the personal-information editor. Returns true when saved.
Future<bool> showProfileEditor(BuildContext context) async {
  final saved = await _showSheet<bool>(context, const _ProfileEditorSheet());
  return saved ?? false;
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
      ),
    );
  }
}

class _SheetFrame extends StatelessWidget {
  const _SheetFrame({
    required this.title,
    required this.note,
    required this.fields,
    required this.saving,
    required this.onCancel,
    required this.onSave,
    required this.saveLabel,
  });

  final String title;
  final String note;
  final List<Widget> fields;
  final bool saving;
  final VoidCallback onCancel;
  final VoidCallback onSave;
  final String saveLabel;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        4,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.info_outline,
                    size: 18, color: AppColors.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    note,
                    style: const TextStyle(
                      fontSize: 12,
                      height: 1.3,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          ...fields,
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: saving ? null : onCancel,
                  child: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  onPressed: saving ? null : onSave,
                  child: saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(saveLabel),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _VehicleEditorSheet extends StatefulWidget {
  const _VehicleEditorSheet({required this.initial});

  final VehicleInfo initial;

  @override
  State<_VehicleEditorSheet> createState() => _VehicleEditorSheetState();
}

class _VehicleEditorSheetState extends State<_VehicleEditorSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _plate =
      TextEditingController(text: widget.initial.plate);
  late final TextEditingController _type =
      TextEditingController(text: widget.initial.type);
  late String _color = widget.initial.color;
  late final List<String> _colorChoices = [
    ...driverVehicleColors,
    if (!driverVehicleColors.contains(widget.initial.color)) widget.initial.color,
  ];

  String? _plateError; // "already registered" message from the check
  bool _saving = false;

  VehicleInfo get _current => VehicleInfo(
        plate: normalizePlate(_plate.text),
        type: _type.text.trim(),
        color: _color,
      );

  bool get _changed => _current != widget.initial;

  @override
  void dispose() {
    _plate.dispose();
    _type.dispose();
    super.dispose();
  }

  Future<void> _cancel() async {
    if (_changed) {
      final discard = await confirmDialog(
        context,
        title: 'Discard changes?',
        message: 'Your edits to the vehicle information will be lost.',
        confirmLabel: 'Discard',
        cancelLabel: 'Keep editing',
      );
      if (!discard || !mounted) return;
    }
    Navigator.pop(context);
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      final taken = await DriverStore.instance.isPlateInUse(_plate.text);
      if (!mounted) return;
      if (taken) {
        setState(() {
          _saving = false;
          _plateError = 'This plate number is already registered to another vehicle.';
        });
        _formKey.currentState?.validate();
        return;
      }
      Navigator.pop(context, _current);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      showDriverSnack(
        context,
        'Could not check the plate number. Please try again.',
        error: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      child: _SheetFrame(
        title: 'Edit Vehicle Information',
        note:
            'Your changes are sent with your renewal and only replace your registered vehicle after Parking Services approves them. Pass number, parking area and slot are managed by Parking Services.',
        saving: _saving,
        onCancel: _cancel,
        onSave: _save,
        saveLabel: 'Save changes',
        fields: [
          const _FieldLabel('Plate number'),
          TextFormField(
            controller: _plate,
            enabled: !_saving,
            textCapitalization: TextCapitalization.characters,
            inputFormatters: [LengthLimitingTextInputFormatter(10)],
            decoration: const InputDecoration(hintText: 'ABC-1234'),
            validator: (v) => validatePlate(v) ?? _plateError,
            onChanged: (_) {
              if (_plateError != null) setState(() => _plateError = null);
            },
          ),
          const SizedBox(height: 14),
          const _FieldLabel('Vehicle type / model'),
          TextFormField(
            controller: _type,
            enabled: !_saving,
            textCapitalization: TextCapitalization.words,
            inputFormatters: [LengthLimitingTextInputFormatter(40)],
            decoration: const InputDecoration(hintText: 'Toyota Vios'),
            validator: validateVehicleType,
          ),
          const SizedBox(height: 14),
          const _FieldLabel('Vehicle color'),
          DropdownButtonFormField<String>(
            // ignore: deprecated_member_use
            value: _color,
            isExpanded: true,
            items: [
              for (final c in _colorChoices)
                DropdownMenuItem(value: c, child: Text(c)),
            ],
            onChanged: _saving
                ? null
                : (v) => setState(() => _color = v ?? _color),
            validator: (v) => (v == null || v.isEmpty) ? 'Choose a color.' : null,
          ),
          const SizedBox(height: 18),
        ],
      ),
    );
  }
}

class _ProfileEditorSheet extends StatefulWidget {
  const _ProfileEditorSheet();

  @override
  State<_ProfileEditorSheet> createState() => _ProfileEditorSheetState();
}

class _ProfileEditorSheetState extends State<_ProfileEditorSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _name =
      TextEditingController(text: DriverStore.instance.profile.name);
  late final TextEditingController _mobile =
      TextEditingController(text: DriverStore.instance.profile.mobile);
  bool _saving = false;

  bool get _changed {
    final p = DriverStore.instance.profile;
    return _name.text.trim() != p.name ||
        (normalizeMobile(_mobile.text) ?? _mobile.text.trim()) != p.mobile;
  }

  @override
  void dispose() {
    _name.dispose();
    _mobile.dispose();
    super.dispose();
  }

  Future<void> _cancel() async {
    if (_changed) {
      final discard = await confirmDialog(
        context,
        title: 'Discard changes?',
        message: 'Your edits to your personal information will be lost.',
        confirmLabel: 'Discard',
        cancelLabel: 'Keep editing',
      );
      if (!discard || !mounted) return;
    }
    Navigator.pop(context, false);
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      await DriverStore.instance.updateProfile(
        name: _name.text,
        mobile: _mobile.text,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } on DriverStoreException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showDriverSnack(context, e.message, error: true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      showDriverSnack(
        context,
        'Could not save your information. Please try again.',
        error: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      child: _SheetFrame(
        title: 'Edit Personal Information',
        note: 'Your name and mobile number are updated everywhere in the app as soon as you save.',
        saving: _saving,
        onCancel: _cancel,
        onSave: _save,
        saveLabel: 'Save',
        fields: [
          const _FieldLabel('Name'),
          TextFormField(
            controller: _name,
            enabled: !_saving,
            textCapitalization: TextCapitalization.words,
            inputFormatters: [LengthLimitingTextInputFormatter(60)],
            validator: validateDriverName,
          ),
          const SizedBox(height: 14),
          const _FieldLabel('Mobile number'),
          TextFormField(
            controller: _mobile,
            enabled: !_saving,
            keyboardType: TextInputType.phone,
            inputFormatters: [LengthLimitingTextInputFormatter(16)],
            decoration: const InputDecoration(hintText: '0917 555 0148'),
            validator: validateMobile,
          ),
          const SizedBox(height: 18),
        ],
      ),
    );
  }
}
