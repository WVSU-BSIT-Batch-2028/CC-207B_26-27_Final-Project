import 'dart:typed_data';

class PassRecognitionService {
  PassRecognitionService._();

  static bool get isAvailable => false;

  static Future<String> recognizeText(Uint8List imageBytes) async {
    throw UnsupportedError('Pass recognition is only available on web.');
  }
}