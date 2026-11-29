import 'package:camera/camera.dart' show XFile;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import 'pass_ocr_base.dart';

/// Android / iOS: Google ML Kit runs on the device (works offline).
class _MlKitOcr implements PassOcrService {
  final TextRecognizer _recognizer = TextRecognizer(
    script: TextRecognitionScript.latin,
  );

  @override
  Future<String> recognize(XFile image) async {
    final result = await _recognizer.processImage(
      InputImage.fromFilePath(image.path),
    );
    return result.text;
  }

  @override
  Future<void> dispose() => _recognizer.close();
}

PassOcrService createPlatformOcr() => _MlKitOcr();
