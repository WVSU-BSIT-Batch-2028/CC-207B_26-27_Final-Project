import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

@JS('recognizePassImage')
external JSPromise<JSString> _recognizePassImage(JSString imageDataUrl);

class PassRecognitionService {
  PassRecognitionService._();

  static bool get isAvailable => globalContext.has('recognizePassImage');

  static Future<String> recognizeText(Uint8List imageBytes) async {
    if (imageBytes.isEmpty) {
      throw ArgumentError('The captured image is empty.');
    }

    final dataUrl = 'data:image/jpeg;base64,${base64Encode(imageBytes)}';

    try {
      final result = await _recognizePassImage(dataUrl.toJS).toDart;
      return result.toDart;
    } catch (error) {
      throw Exception('OCR recognition failed: $error');
    }
  }
}