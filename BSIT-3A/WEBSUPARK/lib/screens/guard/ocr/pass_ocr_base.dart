import 'package:camera/camera.dart' show XFile;

/// Reads printed text from a photo of a vehicle pass.
/// Two implementations exist (chosen automatically, see pass_ocr_service.dart):
///  - phones/tablets: Google ML Kit text recognition
///  - web browser:    Tesseract.js (loaded in web/index.html)
abstract class PassOcrService {
  /// Returns all text found in [image] (may be empty).
  Future<String> recognize(XFile image);

  Future<void> dispose();
}

/// Letters that OCR often confuses with digits (only used INSIDE the number).
const Map<String, String> _lookAlike = {
  'O': '0',
  'Q': '0',
  'D': '0',
  'I': '1',
  'L': '1',
  '|': '1',
  'S': '5',
  'B': '8',
  'Z': '2',
};

/// Anything that may sit between the parts of a pass number:
/// spaces, line breaks, dashes (also long ones), underscores, dots.
const String _gap = r'[\s\-\u2010-\u2015_.\u00B7]*';

/// A character that is a digit or a letter that looks like one.
const String _digitLike = r'[0-9OQDILSBZ|]';

/// "O2|" -> "021", but only if at least 2 of the 3 are real digits
/// (so ordinary words are never turned into numbers).
String? _toThreeDigits(String chars) {
  final clean = chars.replaceAll(RegExp(_gap), '');
  if (clean.length != 3) return null;

  final out = StringBuffer();
  var realDigits = 0;
  for (final ch in clean.split('')) {
    if (RegExp(r'\d').hasMatch(ch)) {
      out.write(ch);
      realDigits++;
    } else {
      out.write(_lookAlike[ch] ?? '');
    }
  }
  return realDigits >= 2 && out.length == 3 ? out.toString() : null;
}

/// Finds every possible pass number in the OCR text, best guesses first,
/// without duplicates:
///   1) a letter + 3 digits  (S124, S-124, S 124, S 1 2 4 ...)  -> "S124"
///   2) 3 digits on their own (Yellow pass: 124, 1 2 4)          -> "124"
/// It does not matter whether there is a space, a dash or nothing between
/// the letter and the digits, or between the digits themselves.
List<String> extractPassNumbers(String raw) {
  final text = raw.toUpperCase();
  final found = <String>[];

  // 1) Letter + 3 digits. The letter must stand alone (not be the end of a
  //    word such as the S in PASS) and nothing may follow the digits.
  final withLetter = RegExp(
    '(?<![A-Z0-9])([A-Z])$_gap'
    '($_digitLike)$_gap($_digitLike)$_gap($_digitLike)'
    '(?![A-Z0-9])',
  );
  for (final m in withLetter.allMatches(text)) {
    final digits = _toThreeDigits('${m[2]}${m[3]}${m[4]}');
    if (digits == null) continue;
    final number = '${m[1]}$digits';
    if (!found.contains(number)) found.add(number);
  }

  // 2) Three digits alone (Yellow pass). Skipped when the same digits were
  //    already found with a letter in front of them.
  final plain = RegExp(
    r'(?<![A-Z0-9])(\d)' + _gap + r'(\d)' + _gap + r'(\d)(?![A-Z0-9])',
  );
  for (final m in plain.allMatches(text)) {
    final digits = '${m[1]}${m[2]}${m[3]}';
    final alreadyWithLetter = found.any((f) => f.endsWith(digits));
    if (!alreadyWithLetter && !found.contains(digits)) found.add(digits);
  }

  return found;
}