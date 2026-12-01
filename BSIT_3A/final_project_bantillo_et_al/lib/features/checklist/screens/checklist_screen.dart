// The release / return checklist form, shared by ReleaseChecklistScreen
// and ReturnChecklistScreen (the [kind] decides the differences).
//
// Release (pickup day, booking must be Reserved):
//   * tick every garment and inclusion, condition notes, photos
//   * balance-due banner with a button to Record Payment
//   * "Release items" stays disabled until everything is ticked and the
//     balance is 0. Saving moves the booking to Rented Out.
// Return (return day, booking must be Rented Out):
//   * same checklist, but missing items may stay unticked
//   * condition notes, photos, damage notes, penalty (0 or more)
//   * "Mark returned" moves the booking to Returned and the items to
//     Cleaning / Repair.
//
// Saving: photos are uploaded one by one (with progress), then
// save_checklist is called. If anything fails, an error with Retry is
// shown; photos already uploaded are not uploaded again.
//
// Shop-side redesign (Phase 2): light grey page under the white section
// cards, and the sticky bar shows the balance (release) or the penalty
// (return) on the left and the main action on the right (H1, H4).
//
// Shop settings (0016): the return checklist's late fee uses the owner's
// late fee per day (ShopSettingsService) instead of a fixed ₱200.
//
// Return penalties (0019): the single Penalty field became two money
// fields, "Late fee" (pre-filled from the late fee rule, editable, with
// the explanation under it) and "Damage charge" (starts at 0). The sticky
// bar shows the live "Total penalty". A damage charge above 0 makes the
// damage notes required. save_checklist stores both parts and sets the
// booking's penalty_total.
//
// OWNER: Member 3.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import 'package:orange150_rental/core/router/route_names.dart';
import 'package:orange150_rental/core/services/shop_settings_service.dart';
import 'package:orange150_rental/core/theme/app_colors.dart';
import 'package:orange150_rental/core/utils/formatters.dart';
import 'package:orange150_rental/core/utils/validators.dart';
import 'package:orange150_rental/core/widgets/error_view.dart';
import 'package:orange150_rental/core/widgets/loading_view.dart';
import 'package:orange150_rental/core/widgets/shop_modal.dart';
import 'package:orange150_rental/features/checklist/models/checklist_booking.dart';
import 'package:orange150_rental/features/checklist/models/checklist_kind.dart';
import 'package:orange150_rental/features/checklist/models/checklist_photo.dart';
import 'package:orange150_rental/features/checklist/models/checklist_rules.dart';
import 'package:orange150_rental/features/checklist/services/checklist_service.dart';
import 'package:orange150_rental/features/checklist/widgets/checklist_notice.dart';
import 'package:orange150_rental/features/checklist/widgets/inclusion_checklist.dart';
import 'package:orange150_rental/features/checklist/widgets/photo_picker_grid.dart';
import 'package:orange150_rental/shared/models/booking_status.dart';
import 'package:orange150_rental/core/widgets/staff_form.dart';

/// Release or return checklist for one booking.
class ChecklistScreen extends StatefulWidget {
  /// Creates the screen for [bookingId] (from the route path).
  const ChecklistScreen({
    super.key,
    required this.bookingId,
    required this.kind,
  });

  /// Path parameter from the route (see checklist_routes.dart).
  final String bookingId;

  /// Release or return.
  final ChecklistKind kind;

  /// Content width from which the form uses two columns.
  static const double twoColumnBreakpoint = 840;

  /// Most photos per checklist.
  static const int maxPhotos = 10;

  @override
  State<ChecklistScreen> createState() => _ChecklistScreenState();
}

/// State for [ChecklistScreen]: loads the booking and saves the release or return checklist.
class _ChecklistScreenState extends State<ChecklistScreen> {
  final ChecklistService _service = ChecklistService();
  final ImagePicker _picker = ImagePicker();
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _conditionNotes = TextEditingController();
  final TextEditingController _damageNotes = TextEditingController();
  // Return penalties (0019): two fields instead of one Penalty field.
  final TextEditingController _lateFee = TextEditingController(text: '0');
  final TextEditingController _damageCharge = TextEditingController(text: '0');

  /// True once the late fee was put in the late fee field (Phase 3).
  bool _penaltyPrefilled = false;

  /// Late fee + damage charge, for the sticky bar (0019).
  double get _totalPenalty => ChecklistRules.totalPenalty(
    lateFee: ChecklistRules.parsePenalty(_lateFee.text),
    damageCharge: ChecklistRules.parsePenalty(_damageCharge.text),
  );

  /// Shop settings (0016): the late fee per day set by the owner (the
  /// shop_contact / rental_terms default ₱200 if the settings cannot load).
  double _lateFeePerDay = ShopSettingsService.instance.current.lateFeePerDay;

  // Loading the booking.
  ChecklistBooking? _booking;
  List<InclusionLine> _lines = const [];
  String? _loadError;
  bool _loading = true;

  // The form.
  final Set<String> _ticked = {};
  final List<ChecklistPhoto> _photos = [];

  // Saving.
  bool _saving = false;
  String _progress = '';
  String? _saveError;

  /// True for the release (pick-up) checklist, false for the return one.
  bool get _isRelease => widget.kind == ChecklistKind.release;

  /// The status the booking must have for this checklist.
  BookingStatus get _requiredStatus =>
      _isRelease ? BookingStatus.reserved : BookingStatus.rentedOut;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  @override
  void dispose() {
    _conditionNotes.dispose();
    _damageNotes.dispose();
    _lateFee.dispose();
    _damageCharge.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Loading
  // ---------------------------------------------------------------------------

  /// Retry button: show the spinner and load again.
  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    await _fetch();
  }

  /// Loads the booking and builds the checkbox lines. Ticks are kept for
  /// lines that still exist (e.g. after coming back from Record Payment).
  Future<void> _fetch() async {
    try {
      final booking = await _service.loadBooking(widget.bookingId);
      // Shop settings: never throws (falls back to the default fee).
      final settings = await ShopSettingsService.instance.load();
      if (!mounted) return;
      final lines = ChecklistRules.buildLines(booking.items);
      setState(() {
        _booking = booking;
        _lines = lines;
        _ticked.retainAll(lines.map((l) => l.key));
        _loading = false;
        _lateFeePerDay = settings.lateFeePerDay;
        // Phase 3: pre-fill the late fee ONCE (the shop's fee per day after
        // the return date, from shop settings; was a fixed ₱200). Staff may
        // still edit it; a reload keeps their edit. 0019: into the Late fee
        // field (the damage charge starts at 0).
        if (!_isRelease && !_penaltyPrefilled) {
          _penaltyPrefilled = true;
          _lateFee.text = ChecklistRules.penaltyText(
            ChecklistRules.lateFee(
              returnDate: booking.booking.returnDate,
              returnedOn: DateTime.now(),
              perDay: _lateFeePerDay,
            ),
          );
        }
      });
    } on ChecklistException catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e.message;
        _loading = false;
      });
    }
  }

  /// Opens Record Payment (shop_bookings feature, by path), then reloads
  /// the balance.
  Future<void> _openRecordPayment() async {
    await context.push<Object?>(
      '${RoutePaths.shopBookings}/${widget.bookingId}/payment',
    );
    if (mounted) await _fetch();
  }

  // ---------------------------------------------------------------------------
  // Photos
  // ---------------------------------------------------------------------------

  /// Takes one photo with the camera.
  Future<void> _pickFromCamera() async {
    try {
      final file = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1600,
        imageQuality: 75,
      );
      if (file != null) await _addFiles([file]);
    } catch (error) {
      _showSnack('Could not open the camera. Try Gallery instead.');
    }
  }

  /// Picks one or more photos from the gallery / files.
  Future<void> _pickFromGallery() async {
    try {
      final files = await _picker.pickMultiImage(
        maxWidth: 1600,
        imageQuality: 75,
      );
      await _addFiles(files);
    } catch (error) {
      _showSnack('Could not open the gallery.');
    }
  }

  /// Reads the picked files and adds them, up to the photo limit.
  Future<void> _addFiles(List<XFile> files) async {
    final room = ChecklistScreen.maxPhotos - _photos.length;
    if (files.length > room) {
      _showSnack('Only ${ChecklistScreen.maxPhotos} photos are allowed.');
    }
    final added = <ChecklistPhoto>[];
    for (final file in files.take(room)) {
      added.add(
        ChecklistPhoto(
          bytes: await file.readAsBytes(),
          mimeType: file.mimeType,
        ),
      );
    }
    if (!mounted || added.isEmpty) return;
    setState(() => _photos.addAll(added));
  }

  /// Removes the photo at [index].
  void _removePhoto(int index) => setState(() => _photos.removeAt(index));

  /// Shows [message] in a snack bar if still on screen.
  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  // ---------------------------------------------------------------------------
  // Saving
  // ---------------------------------------------------------------------------

  /// Uploads the photos that are not uploaded yet, then saves the
  /// checklist. Also used by the Retry button.
  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final booking = _booking!;
    if (_isRelease &&
        !ChecklistRules.canRelease(
          lines: _lines,
          ticked: _ticked,
          balance: booking.booking.balance,
        )) {
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    setState(() {
      _saving = true;
      _saveError = null;
    });

    try {
      // 1. Upload photos one at a time so staff can see progress.
      final toUpload = _photos.where((p) => !p.isUploaded).toList();
      for (var i = 0; i < toUpload.length; i++) {
        if (!mounted) return;
        setState(
          () => _progress = 'Uploading photo ${i + 1} of ${toUpload.length}...',
        );
        toUpload[i].storagePath = await _service.uploadPhoto(
          bookingId: widget.bookingId,
          kind: widget.kind,
          bytes: toUpload[i].bytes,
          mimeType: toUpload[i].mimeType,
        );
      }

      // 2. Save the checklist and change the status.
      if (!mounted) return;
      setState(() => _progress = 'Saving checklist...');
      await _service.saveChecklist(
        bookingId: widget.bookingId,
        kind: widget.kind,
        inclusionsChecked: ChecklistRules.checkedMap(_lines, _ticked),
        conditionNotes: _conditionNotes.text.trim(),
        photoPaths: [for (final p in _photos) p.storagePath!],
        damageNotes: _isRelease ? null : _damageNotes.text.trim(),
        // 0019: the two parts separately (0 on release).
        lateFee: _isRelease ? 0 : ChecklistRules.parsePenalty(_lateFee.text),
        damageCharge: _isRelease
            ? 0
            : ChecklistRules.parsePenalty(_damageCharge.text),
      );
      if (!mounted) return;

      messenger.showSnackBar(
        SnackBar(
          content: Text(
            _isRelease
                ? 'Items released. ${booking.booking.referenceNo} is now '
                      'Rented Out.'
                : '${booking.booking.referenceNo} marked as returned. '
                      'Items moved to Cleaning / Repair.',
          ),
        ),
      );
      // Back to the booking details (it reloads when we return).
      if (router.canPop()) {
        router.pop(true);
      } else {
        router.go('${RoutePaths.shopBookings}/${widget.bookingId}');
      }
    } on ChecklistException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveError = e.message;
      });
    }
  }

  // ---------------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: staffFormTheme(Theme.of(context)),
      // Figma "Release Checklist" / "Returned Checklist": a modal
      // (ShopModalPage) with one card and a footer.
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: ShopModalHeader(
          title: _isRelease ? 'Release Checklist' : 'Returned Checklist',
        ),
        body: _buildBody(),
        bottomNavigationBar: _bottomBar(),
      ),
    );
  }

  /// Loading, error, or the checklist form.
  Widget _buildBody() {
    if (_loading) return const LoadingView(message: 'Loading booking...');
    final booking = _booking;
    if (_loadError != null || booking == null) {
      return ErrorView(
        message: _loadError ?? 'Could not load this booking.',
        onRetry: _reload,
      );
    }

    // Wrong status: e.g. already released, or not yet reserved.
    if (booking.booking.status != _requiredStatus) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            _isRelease
                ? 'Only Reserved bookings can be released. This booking is '
                      '${booking.booking.status.label}.'
                : 'Only Rented Out bookings can be returned. This booking is '
                      '${booking.booking.status.label}.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    // Figma: every section in one card, top to bottom.
    return Form(
      key: _formKey,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ShopModalCard(
                  children: [
                    _summaryCard(booking),
                    _inclusionsCard(),
                    _notesCard(),
                    _photosCard(),
                    if (!_isRelease) _returnCard(),
                  ],
                ),
                const SizedBox(height: 12),
                _saveArea(booking),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Booking reference, customer, date and (for release) the balance.
  Widget _summaryCard(ChecklistBooking booking) {
    final row = booking.booking;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.receipt_long_outlined, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                row.referenceNo,
                style: const TextStyle(fontWeight: FontWeight.w500),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(booking.customerName),
        Text(
          _isRelease
              ? 'Pick-up: ${Formatters.date(row.pickupDate)}'
              : 'Return Due: ${Formatters.date(row.returnDate)}',
        ),
        if (_isRelease && row.balance > 0) ...[
          const SizedBox(height: 12),
          ChecklistNotice(
            icon: Icons.payments_outlined,
            color: AppColors.warningOrange,
            message:
                'Balance due: ${Formatters.peso(row.balance)}. Collect it '
                'before releasing the items.',
            actionLabel: 'Record payment',
            actionIcon: Icons.add_card,
            onAction: _saving ? null : _openRecordPayment,
          ),
        ],
        if (_isRelease && row.balance <= 0)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Row(
              children: [
                Icon(Icons.check_circle_outline, color: AppColors.success),
                SizedBox(width: 8),
                Text('Paid in full'),
              ],
            ),
          ),
        const Divider(height: 20, color: Colors.black54),
      ],
    );
  }

  /// The checkbox list.
  Widget _inclusionsCard() {
    final total = _lines.length;
    final done = _lines.where((l) => _ticked.contains(l.key)).length;
    return _card(
      title: 'Inclusions ($done of $total)',
      icon: Icons.checklist,
      children: [
        Text(
          _isRelease
              ? 'Tick each item as you hand it to the customer.'
              : 'Tick each item the customer brought back. Leave missing '
                    'items unticked.',
        ),
        InclusionChecklist(
          lines: _lines,
          ticked: _ticked,
          enabled: !_saving,
          uncheckedHint: _isRelease ? null : 'Missing',
          onChanged: (key, value) => setState(() {
            value ? _ticked.add(key) : _ticked.remove(key);
          }),
        ),
      ],
    );
  }

  /// Condition notes.
  Widget _notesCard() {
    return _card(
      title: 'Condition',
      icon: Icons.edit_note,
      children: [
        TextFormField(
          controller: _conditionNotes,
          enabled: !_saving,
          maxLines: 3,
          maxLength: 1000,
          decoration: InputDecoration(
            labelText: 'Condition Notes (Optional)',
            hintText: _isRelease
                ? 'e.g. Clean, no stains, zipper OK'
                : 'e.g. Hem dirty, small tear on sleeve',
          ),
        ),
      ],
    );
  }

  /// Photo thumbnails and pickers.
  Widget _photosCard() {
    return _card(
      title: 'Photos',
      icon: Icons.photo_camera_outlined,
      children: [
        PhotoPickerGrid(
          photos: _photos,
          enabled: !_saving,
          maxPhotos: ChecklistScreen.maxPhotos,
          onCamera: _pickFromCamera,
          onGallery: _pickFromGallery,
          onRemove: _removePhoto,
        ),
      ],
    );
  }

  /// Return only: damage notes, late fee and damage charge (0019).
  Widget _returnCard() {
    final damageCharge = ChecklistRules.parsePenalty(_damageCharge.text);
    return _card(
      title: 'Damage and Penalty',
      icon: Icons.report_outlined,
      children: [
        TextFormField(
          controller: _damageNotes,
          enabled: !_saving,
          maxLines: 3,
          maxLength: 1000,
          // 0019: re-check while typing once a charge is set.
          autovalidateMode: AutovalidateMode.onUserInteraction,
          decoration: InputDecoration(
            // Required once a damage charge is entered (0019).
            labelText: damageCharge > 0
                ? 'Damage Notes *'
                : 'Damage Notes (Optional)',
            hintText: 'e.g. Gloves not returned, wine stain on skirt',
          ),
          validator: (value) => ChecklistRules.validateDamageNotes(
            value,
            damageCharge: ChecklistRules.parsePenalty(_damageCharge.text),
          ),
        ),
        const SizedBox(height: 8),
        // 0019: the late fee on its own, pre-filled from the late fee rule.
        _moneyField(
          controller: _lateFee,
          label: 'Late fee',
          validator: ChecklistRules.validateLateFee,
        ),
        // Phase 3: how the pre-filled late fee was worked out (under the
        // Late fee field since 0019).
        if (_booking != null) ...[
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.schedule,
                size: 18,
                color: AppColors.textSecondary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Late fee: ${ChecklistRules.lateFeeExplanation(returnDate: _booking!.booking.returnDate, returnedOn: DateTime.now(), perDay: _lateFeePerDay)}',
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        // 0019: damage or missing accessories, starts at 0.
        _moneyField(
          controller: _damageCharge,
          label: 'Damage charge',
          helper: ChecklistRules.damageChargeHelper,
          validator: ChecklistRules.validateDamageCharge,
        ),
      ],
    );
  }

  /// A ₱ money field (late fee / damage charge, 0019). Rebuilds on every
  /// change so the sticky bar's total and the damage notes rule follow.
  Widget _moneyField({
    required TextEditingController controller,
    required String label,
    required FormFieldValidator<String> validator,
    String? helper,
  }) {
    return TextFormField(
      controller: controller,
      enabled: !_saving,
      onChanged: (_) => setState(() {}),
      // UI audit #16: digits and one decimal point (max 2 decimals).
      inputFormatters: Validators.moneyFormatters,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      autovalidateMode: AutovalidateMode.onUserInteraction,
      decoration: InputDecoration(
        labelText: label,
        prefixText: '₱ ',
        hintText: 'e.g. 300.00',
        helperText: helper,
        helperMaxLines: 2,
      ),
      validator: validator,
    );
  }

  /// Error with Retry, progress while saving, and the main button.
  /// Save error (with Retry) and upload progress, at the end of the form.
  /// The button itself is in the sticky bottom bar (_bottomBar).
  Widget _saveArea(ChecklistBooking booking) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_saveError != null) ...[
          ChecklistNotice(
            icon: Icons.error_outline,
            color: AppColors.deepRed,
            message: _saveError!,
            actionLabel: 'Retry',
            actionIcon: Icons.refresh,
            onAction: _saving ? null : _save,
          ),
          const SizedBox(height: 12),
        ],
        if (_saving) const LinearProgressIndicator(),
      ],
    );
  }

  /// One titled section inside the modal's card (Figma).
  Widget _card({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ShopModalHeading(title, icon: icon),
        ...children,
      ],
    );
  }

  /// Sticky bottom bar with "Release items" / "Mark returned" (shared
  /// StickyActionBar). Above the button it says why it is disabled.
  Widget? _bottomBar() {
    final booking = _booking;
    if (_loading || _loadError != null || booking == null) return null;
    if (booking.booking.status != _requiredStatus) return null;
    final blockedReason = _isRelease
        ? ChecklistRules.releaseBlockedReason(
            lines: _lines,
            ticked: _ticked,
            balance: booking.booking.balance,
          )
        : null;
    // Shop-side redesign (Phase 2): the amount that matters on the left,
    // like Record payment and the customer checkout (H1, H4): the balance
    // still owed at release, or the penalty being charged at return.
    // 0019: on return, the live total of the late fee and damage charge.
    final amount = _isRelease ? booking.booking.balance : _totalPenalty;
    return ShopModalFooter(
      message: _saving ? _progress : blockedReason,
      label: _isRelease ? 'Balance' : 'Penalty Fee',
      amount: amount,
      amountColor: amount > 0 ? AppColors.deepRed : AppColors.maroon,
      onCancel: _saving ? () {} : null,
      action: FilledButton(
        onPressed: !_saving && blockedReason == null ? _save : null,
        style: ShopModalFooter.primaryStyle,
        child: _saving
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Text(_isRelease ? 'Release Items' : 'Mark Returned'),
      ),
    );
  }
}
