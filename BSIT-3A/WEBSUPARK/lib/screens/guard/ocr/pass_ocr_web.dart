import 'dart:convert';
import 'dart:js_interop';

import 'package:camera/camera.dart' show XFile;

import 'pass_ocr_base.dart';

// ----- Tesseract.js, loaded by a <script> tag in web/index.html -----

@JS('Tesseract.recognize')
external JSPromise<_TesseractResult> _tesseractRecognize(
  JSString image,
  JSString language,
);

extension type _TesseractResult._(JSObject _) implements JSObject {
  external _TesseractData get data;
}

extension type _TesseractData._(JSObject _) implements JSObject {
  external JSString get text;
}

/// Web browser: Tesseract.js reads the text (needs internet the first time,
/// to download its English language data).
class _TesseractOcr implements PassOcrService {
  @override
  Future<String> recognize(XFile image) async {
    final bytes = await image.readAsBytes();
    final mime = image.mimeType ?? 'image/png';
    final dataUrl = 'data:$mime;base64,${base64Encode(bytes)}';

    try {
      final result = await _tesseractRecognize(dataUrl.toJS, 'eng'.toJS).toDart;
      return result.data.text.toDart;
    } catch (_) {
      throw StateError(
        'The text-recognition engine could not run. Check your internet '
        'connection and that Tesseract.js is added to web/index.html.',
      );
    }
  }

  @override
  Future<void> dispose() async {}
}

PassOcrService createPlatformOcr() => _TesseractOcr();
