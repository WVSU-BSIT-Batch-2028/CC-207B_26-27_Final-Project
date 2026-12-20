import 'pass_ocr_base.dart';
import 'pass_ocr_stub.dart'
    if (dart.library.js_interop) 'pass_ocr_web.dart'
    if (dart.library.io) 'pass_ocr_native.dart'
    as platform;

export 'pass_ocr_base.dart';

/// Creates the OCR engine that fits the current platform.
/// (The conditional import above picks the right file at build time, so the
/// phone-only plugin is never compiled into the web app and vice versa.)
PassOcrService createPassOcrService() => platform.createPlatformOcr();
