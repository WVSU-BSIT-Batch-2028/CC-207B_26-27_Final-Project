import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:websupark/models/pass_type.dart';
import 'package:websupark/routes/app_routes.dart';
import 'package:websupark/screens/guard/guard_vehicle.dart';
import 'package:websupark/screens/guard/models/past_violation.dart';
import 'package:websupark/screens/guard/models/violation_type.dart';
import 'package:websupark/screens/guard/ocr/pass_ocr_service.dart';
import 'package:websupark/screens/guard/services/pass_classifier_service.dart';
import 'package:websupark/screens/guard/utils/time_format.dart';
import 'package:websupark/screens/guard/widgets/dashed_rrect_painter.dart';
import 'package:websupark/services/app_services.dart';
import 'package:websupark/theme/app_colors.dart';
import 'package:websupark/utils/pass_number.dart';

const double _minimumColorConfidence = 0.70;

enum _CameraState { starting, ready, unavailable }

Color _passColor(PassType type) => switch (type) {
  PassType.studentWithParking => const Color(0xFF5B7CFF),
  PassType.parentGuardianWithParking => Colors.white,
  PassType.facultyStaffWithParking => const Color(0xFF38BDF8),
  PassType.withoutParking => const Color(0xFFFFC53D),
};

class ScanVehiclePassScreen extends StatefulWidget {
  const ScanVehiclePassScreen({super.key});

  @override
  State<ScanVehiclePassScreen> createState() => _ScanVehiclePassScreenState();
}

class _ScanVehiclePassScreenState extends State<ScanVehiclePassScreen>
    with WidgetsBindingObserver {
  final PassOcrService _ocr = createPassOcrService();
  final ImagePicker _picker = ImagePicker();

  CameraController? _camera;
  _CameraState _cameraState = _CameraState.starting;

  // Feedback line in the bottom panel.
  String _feedback = 'Starting camera...';
  bool _feedbackIsError = false;

  bool _reading = false; // OCR is running
  bool _opening = false; // loading the vehicle record
  bool _torchOn = false;
  PassType? _detectedType;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _camera?.dispose();
    _ocr.dispose();
    super.dispose();
  }

  /// Release the camera when the app goes to the background.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final camera = _camera;
    if (camera == null || !camera.value.isInitialized) return;

    if (state == AppLifecycleState.inactive) {
      camera.dispose();
      _camera = null;
      if (mounted) setState(() => _cameraState = _CameraState.starting);
    } else if (state == AppLifecycleState.resumed) {
      _startCamera();
    }
  }

  // ---------- Camera ----------

  Future<void> _startCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        throw CameraException(
          'noCamera',
          'No camera was found on this device.',
        );
      }

      // Prefer the back camera (the pass is read from outside the car).
      final description = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );

      final controller = CameraController(
        description,
        ResolutionPreset.high,
        enableAudio: false,
      );
      await controller.initialize();

      if (!mounted) {
        await controller.dispose();
        return;
      }

      setState(() {
        _camera = controller;
        _cameraState = _CameraState.ready;
        _setFeedback('Align the pass inside the frame, then tap Capture.');
      });
    } on CameraException catch (e) {
      _cameraFailed(_describeCameraError(e));
    } catch (e) {
      _cameraFailed('The camera could not be started: $e');
    }
  }

  String _describeCameraError(CameraException e) {
    final code = e.code.toLowerCase();
    if (code.contains('denied') || code.contains('permission')) {
      return 'Camera permission was denied. Allow camera access for this '
          'site/app, or use a photo or manual entry instead.';
    }
    if (code.contains('nocamera') || code.contains('notfound')) {
      return 'No camera was found. Use a photo or enter the number manually.';
    }
    return e.description ?? 'The camera could not be started.';
  }

  void _cameraFailed(String message) {
    if (!mounted) return;
    setState(() {
      _cameraState = _CameraState.unavailable;
      _setFeedback(message, error: true);
    });
  }

  void _setFeedback(String text, {bool error = false}) {
    _feedback = text;
    _feedbackIsError = error;
  }

  Future<void> _toggleTorch() async {
    final camera = _camera;
    if (camera == null || !camera.value.isInitialized) return;
    try {
      await camera.setFlashMode(_torchOn ? FlashMode.off : FlashMode.torch);
      setState(() => _torchOn = !_torchOn);
    } catch (_) {
      if (!mounted) return;
      setState(
        () =>
            _setFeedback('Flash is not available on this device.', error: true),
      );
    }
  }

  // ---------- Reading a pass ----------

  Future<void> _captureAndRead() async {
    final camera = _camera;
    if (camera == null || !camera.value.isInitialized || _reading) return;

    setState(() {
      _reading = true;
      _setFeedback('Capturing...');
    });

    try {
      final shot = await camera.takePicture();
      await _readImage(shot);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _reading = false;
        _setFeedback('Could not take the picture: $e', error: true);
      });
    }
  }

  Future<void> _pickPhoto() async {
    if (_reading) return;
    try {
      final picked = await _picker.pickImage(source: ImageSource.gallery);
      if (picked == null) return;
      setState(() => _reading = true);
      await _readImage(picked);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _reading = false;
        _setFeedback('Could not open that photo: $e', error: true);
      });
    }
  }

  /// OCR the image, then ask the officer to confirm what was read.
  Future<void> _readImage(XFile image) async {
    if (mounted) {
      setState(() {
        _reading = true;
        _detectedType = null;
        _setFeedback('Reading the pass number...');
      });
    }

    List<String> numbers;
    final colorFuture = _readPassColor(image);
    try {
      final text = await _ocr.recognize(image);
      numbers = extractPassNumbers(text);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _reading = false;
        _setFeedback('Text recognition failed: $e', error: true);
      });
      return;
    }

    final detectedType = await colorFuture;
    if (!mounted) return;
    setState(() {
      _reading = false;
      _detectedType = detectedType;
    });

    if (numbers.isEmpty) {
      setState(
        () => _setFeedback(
          detectedType == null
              ? 'No pass number recognized and the pass color could not be '
                    'confirmed. Hold the pass 15-25 cm away, avoid glare, '
                    'keep it steady and try again, or enter the number manually.'
              : 'Detected a ${detectedType.colorName} pass, but no pass number '
                    'was recognized. Try again or enter the number manually.',
          error: true,
        ),
      );
      return;
    }

    final colorFeedback = detectedType == null
        ? 'Pass color could not be confirmed. Verify it manually. '
        : 'Detected ${detectedType.colorName} pass. ';
    setState(
      () => _setFeedback(
        '$colorFeedback${numbers.length == 1 ? 'Recognized ${numbers.first}. Please confirm.' : 'Recognized ${numbers.length} possible numbers. Please choose one.'}',
      ),
    );
    await _askForPassNumber(candidates: numbers, detectedType: detectedType);
  }

  Future<PassType?> _readPassColor(XFile image) async {
    if (!kIsWeb) return null;

    try {
      if (!PassClassifierService.isAvailable) return null;

      final predictions = await PassClassifierService.classifyAll(
        await image.readAsBytes(),
        mimeType: image.mimeType ?? 'image/jpeg',
      ).timeout(const Duration(seconds: 10));

      final totals = <PassType, double>{};
      for (final prediction in predictions) {
        final label = prediction.label.toLowerCase();
        final type = switch (label) {
          _ when label.contains('yellow') || label.contains('without') =>
            PassType.withoutParking,
          _ when label.contains('navy') || label.contains('student') =>
            PassType.studentWithParking,
          _
              when label.contains('white') ||
                  label.contains('parent') ||
                  label.contains('guardian') =>
            PassType.parentGuardianWithParking,
          _
              when label.contains('wvsu') ||
                  label.contains('faculty') ||
                  label.contains('staff') ||
                  label.contains('light blue') =>
            PassType.facultyStaffWithParking,
          _ => null,
        };
        if (type != null) {
          totals[type] = (totals[type] ?? 0) + prediction.confidence;
        }
      }

      PassType? bestType;
      var bestConfidence = 0.0;
      for (final entry in totals.entries) {
        if (entry.value > bestConfidence) {
          bestType = entry.key;
          bestConfidence = entry.value;
        }
      }
      return bestConfidence >= _minimumColorConfidence ? bestType : null;
    } catch (error) {
      debugPrint('Pass color recognition failed: $error');
      return null;
    }
  }

  /// Bottom sheet used for BOTH "confirm what was read" and manual entry.
  Future<void> _askForPassNumber({
    List<String> candidates = const [],
    PassType? detectedType,
  }) async {
    if (candidates.isEmpty && detectedType == null && _detectedType != null) {
      setState(() => _detectedType = null);
    }

    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) =>
          _PassNumberSheet(candidates: candidates, detectedType: detectedType),
    );

    if (result == null) {
      if (candidates.isNotEmpty && mounted) {
        setState(() => _setFeedback('Ready. Tap Capture to scan again.'));
      }
      return;
    }
    await _openRecord(result, detectedType: detectedType);
  }

  // ---------- Opening the vehicle record ----------

  Future<void> _openRecord(String passNumber, {PassType? detectedType}) async {
    if (!mounted || _opening) return;
    setState(() {
      _opening = true;
      _setFeedback('Opening pass $passNumber...');
    });

    try {
      final found = await AppServices.vehicles.findByPassNumber(passNumber);
      if (!mounted) return;

      if (found == null) {
        setState(
          () => _setFeedback(
            'No vehicle pass found for $passNumber. Check the number and try again.',
            error: true,
          ),
        );
        return;
      }

      if (detectedType != null && found.pass.passType != detectedType) {
        final proceed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Pass color mismatch'),
            content: Text(
              'The pass looks ${detectedType.colorName}, but pass '
              '$passNumber is registered as ${found.pass.passType.colorName}. '
              'Check the printed pass before continuing.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Check pass'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Open record anyway'),
              ),
            ],
          ),
        );
        if (!mounted) return;
        if (proceed != true) {
          setState(
            () => _setFeedback(
              'Check the printed pass and scan again.',
              error: true,
            ),
          );
          return;
        }
      }

      // The vehicle's earlier violations decide the offense number.
      final history = await AppServices.incidents.forPlate(
        found.vehicle.plateNumber,
      );
      if (!mounted) return;

      final record = GuardVehicle(
        base: found,
        pastViolations: [
          for (final v in history)
            PastViolation(
              type:
                  ViolationType.values.asNameMap()[v.type] ??
                  ViolationType.unauthorizedParking,
              date: formatDate(v.reportedAt ?? DateTime.now()),
            ),
        ],
      );

      setState(() => _setFeedback('Ready. Tap Capture to scan another pass.'));
      await Navigator.pushNamed(
        context,
        AppRoutes.guardVehicleRecord,
        arguments: record,
      );
    } catch (error) {
      if (!mounted) return;
      setState(
        () => _setFeedback(
          'Could not load pass $passNumber: $error',
          error: true,
        ),
      );
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  // ---------- UI ----------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.sidebar,
      body: Stack(
        fit: StackFit.expand,
        children: [
          _buildPreview(),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withValues(alpha: 0.55),
                  Colors.transparent,
                  Colors.transparent,
                  Colors.black.withValues(alpha: 0.65),
                ],
                stops: const [0, 0.25, 0.7, 1],
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                _buildTopBar(context),
                const SizedBox(height: 8),
                _buildHintBanner(),
                const Spacer(),
                _buildScanFrame(),
                const Spacer(flex: 2),
                _buildBottomPanel(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Live camera, scaled to fill the screen. Dark placeholder otherwise.
  Widget _buildPreview() {
    final camera = _camera;
    if (camera == null || !camera.value.isInitialized) {
      return const _CameraPlaceholder();
    }

    // On phones the sensor is landscape but shown in portrait, so flip the ratio.
    final sensorRatio = camera.value.aspectRatio;
    final portrait = MediaQuery.orientationOf(context) == Orientation.portrait;
    final displayRatio = kIsWeb || !portrait ? sensorRatio : 1 / sensorRatio;

    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: 400,
          height: 400 / displayRatio,
          child: CameraPreview(camera),
        ),
      ),
    );
  }

  Widget _buildTopBar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Row(
        children: [
          _GlassIconButton(
            icon: Icons.arrow_back,
            onTap: () => Navigator.of(context).maybePop(),
          ),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'LIVE CAMERA',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: Colors.white70,
                  ),
                ),
                Text(
                  'Scan Vehicle Pass',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w500,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
          _GlassIconButton(
            icon: _torchOn ? Icons.flash_on : Icons.flash_off,
            onTap: _toggleTorch,
          ),
        ],
      ),
    );
  }

  Widget _buildHintBanner() {
    final (label, color) = switch (_cameraState) {
      _CameraState.starting => ('STARTING', AppColors.warning),
      _CameraState.ready => (_reading ? 'READING' : 'READY', AppColors.success),
      _CameraState.unavailable => ('NO CAMERA', AppColors.danger),
    };

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.sidebar.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.center_focus_strong_outlined,
            color: Colors.white,
            size: 18,
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Align the complete pass inside the frame',
              style: TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScanFrame() {
    final frameColor = _detectedType == null
        ? AppColors.warning
        : _passColor(_detectedType!);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 22),
      child: AspectRatio(
        aspectRatio: 300 / 220,
        child: CustomPaint(
          painter: DashedRRectPainter(
            color: frameColor,
            strokeWidth: 4,
            dash: 14,
            gap: 9,
          ),
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Positioned(
                top: -14,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: frameColor,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    _detectedType?.colorName.toUpperCase() ??
                        'VEHICLE PASS AREA',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.4,
                      color: AppColors.sidebar,
                    ),
                  ),
                ),
              ),
              if (_reading)
                const CircularProgressIndicator(color: Colors.white)
              else
                Icon(Icons.crop_free, color: frameColor, size: 38),
              const Positioned(
                bottom: 16,
                child: Text(
                  'Hold steady · 15–25 cm away',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBottomPanel() {
    final busy = _reading || _opening;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.sidebar.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Scanning feedback / error message.
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: _feedbackIsError
                  ? AppColors.danger.withValues(alpha: 0.2)
                  : Colors.white.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  _feedbackIsError
                      ? Icons.error_outline
                      : Icons.document_scanner_outlined,
                  color: _feedbackIsError ? Colors.white : Colors.white70,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _feedback,
                    style: TextStyle(
                      color: _feedbackIsError ? Colors.white : Colors.white70,
                      fontSize: 12.5,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: busy || _cameraState != _CameraState.ready
                ? null
                : _captureAndRead,
            icon: const Icon(Icons.photo_camera_outlined, size: 20),
            label: const Text(
              'Capture & Read Pass',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            style: ElevatedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: busy ? null : _pickPhoto,
                  icon: const Icon(Icons.photo_library_outlined, size: 18),
                  label: const Text('From photo'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white38),
                    minimumSize: const Size.fromHeight(48),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: busy ? null : () => _askForPassNumber(),
                  icon: const Icon(Icons.keyboard_outlined, size: 18),
                  label: const Text('Enter manually'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white38),
                    minimumSize: const Size.fromHeight(48),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CameraPlaceholder extends StatelessWidget {
  const _CameraPlaceholder();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF3A3F47), AppColors.sidebar],
        ),
      ),
    );
  }
}

class _GlassIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _GlassIconButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.sidebar.withValues(alpha: 0.85),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(icon, color: Colors.white, size: 22),
        ),
      ),
    );
  }
}

/// Bottom sheet for typing or confirming a pass number.
/// A pass number is a letter + 3 digits (S124) or, for a Yellow pass, 3 digits
/// (124). Spaces and dashes are ignored: S124, S-124 and S 124 are the same.
/// With [candidates] it is the CONFIRM step after OCR: the officer can pick
/// one of the recognized numbers, fix a digit, or scan again.
class _PassNumberSheet extends StatefulWidget {
  const _PassNumberSheet({this.candidates = const [], this.detectedType});

  final List<String> candidates;
  final PassType? detectedType;

  @override
  State<_PassNumberSheet> createState() => _PassNumberSheetState();
}

class _PassNumberSheetState extends State<_PassNumberSheet> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.candidates.isEmpty ? '' : widget.candidates.first,
  );
  String? _error;

  bool get _isConfirm => widget.candidates.isNotEmpty;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    // "s - 124" becomes "S124" before it is checked and looked up.
    final value = normalizePassNumber(_controller.text);
    if (!isValidPassNumber(value)) {
      setState(
        () => _error = 'Use a letter and 3 digits (e.g. S124), or 3 digits for a Yellow pass (e.g. 124).',
      );
      return;
    }
    Navigator.pop(context, value);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _isConfirm ? 'Confirm pass number' : 'Enter pass number',
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          if (_isConfirm) ...[
            const SizedBox(height: 4),
            const Text(
              'The camera read this number from the pass. Check it against '
              'the printed pass before opening the record.',
              style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
            ),
            if (widget.candidates.length > 1) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  for (final c in widget.candidates)
                    ChoiceChip(
                      label: Text(c),
                      selected: _controller.text == c,
                      onSelected: (_) => setState(() {
                        _controller.text = c;
                        _error = null;
                      }),
                    ),
                ],
              ),
            ],
          ],
          if (widget.detectedType != null) ...[
            const SizedBox(height: 10),
            Text(
              'Detected pass color: ${widget.detectedType!.colorName}',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            autofocus: !_isConfirm,
            keyboardType: TextInputType.text,
            textCapitalization: TextCapitalization.characters,
            style: const TextStyle(
              fontSize: 24,
              letterSpacing: 4,
              fontWeight: FontWeight.w600,
            ),
            inputFormatters: [
              // Letters, digits, spaces and dashes are all accepted.
              FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9 \-]')),
              LengthLimitingTextInputFormatter(10),
            ],
            decoration: InputDecoration(
              hintText: 'e.g. S124 or 124',
              helperText: _isConfirm
                  ? 'Tap the number to correct it if needed'
                  : 'Letter + 3 digits (S124), or 3 digits for a Yellow pass',
              errorText: _error,
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: _submit,
            child: Text(_isConfirm ? 'Confirm & Open Record' : 'Verify'),
          ),
          if (_isConfirm) ...[
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Scan Again'),
            ),
          ],
        ],
      ),
    );
  }
}
