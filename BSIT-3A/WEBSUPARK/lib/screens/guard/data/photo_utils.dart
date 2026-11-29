
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// Shrinks a photo to a JPEG of at most 1280 px wide (usually 100-300 KB).
/// Evidence photos are saved inside Firestore, whose documents are limited
/// to 1 MB, so every photo is compressed before it is attached.
Uint8List _compress(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    throw const FormatException('This file is not a supported image.');
  }

  var image = img.bakeOrientation(decoded); // fixes sideways phone photos
  if (image.width > 1280) {
    image = img.copyResize(image, width: 1280);
  }

  var quality = 78;
  var output = Uint8List.fromList(img.encodeJpg(image, quality: quality));
  while (output.length > 700 * 1024 && quality > 40) {
    quality -= 15;
    output = Uint8List.fromList(img.encodeJpg(image, quality: quality));
  }
  return output;
}

Future<Uint8List> compressPhoto(Uint8List bytes) => compute(_compress, bytes);
