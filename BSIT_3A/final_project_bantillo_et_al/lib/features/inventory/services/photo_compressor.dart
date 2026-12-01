// Prepares item photos for upload: photos up to 3 MB in JPG / PNG / WebP
// are kept as they are; bigger photos (or other readable formats) are
// resized and saved as JPEG until they fit. Pure Dart (package:image), so
// it works on the web and on phones.
//
// OWNER: Member 1.

import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'package:orange150_rental/features/inventory/models/item_form_rules.dart';

/// A photo ready to upload.
class PreparedPhoto {
  /// Creates the photo.
  const PreparedPhoto(this.bytes, this.extension);

  /// File bytes.
  final Uint8List bytes;

  /// "jpg", "png" or "webp".
  final String extension;
}

/// Photo checks and compression.
abstract final class PhotoCompressor {
  /// The type from the file's first bytes ("jpg", "png", "webp"), or null.
  static String? sniffType(Uint8List b) {
    if (b.length >= 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) {
      return 'jpg';
    }
    if (b.length >= 8 &&
        b[0] == 0x89 &&
        b[1] == 0x50 &&
        b[2] == 0x4E &&
        b[3] == 0x47) {
      return 'png';
    }
    if (b.length >= 12 &&
        b[0] == 0x52 && // RIFF
        b[1] == 0x49 &&
        b[2] == 0x46 &&
        b[3] == 0x46 &&
        b[8] == 0x57 && // WEBP
        b[9] == 0x45 &&
        b[10] == 0x42 &&
        b[11] == 0x50) {
      return 'webp';
    }
    return null;
  }

  /// [bytes] as-is when it is a JPG / PNG / WebP of at most
  /// [maxBytes]; otherwise a JPEG made small enough. Null when the file
  /// cannot be read as a picture (e.g. HEIC) or cannot get small enough.
  static PreparedPhoto? prepare(
    Uint8List bytes, {
    int maxBytes = ItemFormRules.maxPhotoBytes,
  }) {
    final type = sniffType(bytes);
    if (type != null && bytes.length <= maxBytes) {
      return PreparedPhoto(bytes, type);
    }
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;
    // Largest side first 2000 px, then smaller; quality steps down too.
    for (final side in const [2000, 1600, 1200, 900, 600]) {
      final longest = decoded.width > decoded.height
          ? decoded.width
          : decoded.height;
      final resized = longest <= side
          ? decoded
          : img.copyResize(
              decoded,
              width: decoded.width >= decoded.height ? side : null,
              height: decoded.height > decoded.width ? side : null,
              interpolation: img.Interpolation.average,
            );
      for (final quality in const [85, 75, 65, 50]) {
        final jpg = img.encodeJpg(resized, quality: quality);
        if (jpg.length <= maxBytes) return PreparedPhoto(jpg, 'jpg');
      }
    }
    return null;
  }
}
