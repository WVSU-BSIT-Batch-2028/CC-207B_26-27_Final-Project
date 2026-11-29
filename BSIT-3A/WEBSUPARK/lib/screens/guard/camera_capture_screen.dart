import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:websupark/screens/guard/data/photo_utils.dart';
import 'package:websupark/theme/app_colors.dart';

/// Full-screen camera used to take an evidence photo.
/// Closes with the compressed JPEG bytes (Navigator.pop(bytes)), or with
/// nothing if the officer cancels.
class CameraCaptureScreen extends StatefulWidget {
  const CameraCaptureScreen({super.key});

  @override
  State<CameraCaptureScreen> createState() => _CameraCaptureScreenState();
}

class _CameraCaptureScreenState extends State<CameraCaptureScreen> {
  CameraController? _camera;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _camera?.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        throw CameraException(
          'noCamera',
          'No camera was found on this device.',
        );
      }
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
      setState(() => _camera = controller);
    } on CameraException catch (e) {
      if (mounted) {
        setState(
          () => _error = e.code.toLowerCase().contains('denied')
              ? 'Camera permission was denied. Allow camera access, or choose a photo from the gallery instead.'
              : (e.description ?? 'The camera could not be started.'),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'The camera could not be started: $e');
      }
    }
  }

  Future<void> _shoot() async {
    final camera = _camera;
    if (camera == null || _busy) return;
    setState(() => _busy = true);

    try {
      final shot = await camera.takePicture();
      final Uint8List bytes = await compressPhoto(await shot.readAsBytes());
      if (mounted) Navigator.pop(context, bytes);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not take the photo: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final camera = _camera;

    Widget preview;
    if (_error != null) {
      preview = Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            _error!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70, height: 1.4),
          ),
        ),
      );
    } else if (camera == null || !camera.value.isInitialized) {
      preview = const Center(child: CircularProgressIndicator());
    } else {
      final ratio = camera.value.aspectRatio;
      final portrait =
          MediaQuery.orientationOf(context) == Orientation.portrait;
      final display = kIsWeb || !portrait ? ratio : 1 / ratio;
      preview = ClipRect(
        child: FittedBox(
          fit: BoxFit.cover,
          child: SizedBox(
            width: 400,
            height: 400 / display,
            child: CameraPreview(camera),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.sidebar,
      body: Stack(
        fit: StackFit.expand,
        children: [
          preview,
          SafeArea(
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: IconButton.filled(
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.black54,
                      ),
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close, color: Colors.white),
                    ),
                  ),
                ),
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.only(bottom: 28),
                  child: GestureDetector(
                    onTap: camera == null ? null : _shoot,
                    child: Container(
                      width: 76,
                      height: 76,
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 4),
                      ),
                      child: _busy
                          ? const CircularProgressIndicator(color: Colors.white)
                          : Container(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: camera == null
                                    ? Colors.white30
                                    : Colors.white,
                              ),
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
