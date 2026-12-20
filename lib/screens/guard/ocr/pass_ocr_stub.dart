import 'package:camera/camera.dart' show XFile;

import 'pass_ocr_base.dart';

/// Used only on platforms that have neither a browser nor a phone.
class _UnsupportedOcr implements PassOcrService {
  @override
  Future<String> recognize(XFile image) =>
      throw UnsupportedError('Text recognition is not available here.');

  @override
  Future<void> dispose() async {}
}

PassOcrService createPlatformOcr() => _UnsupportedOcr();
