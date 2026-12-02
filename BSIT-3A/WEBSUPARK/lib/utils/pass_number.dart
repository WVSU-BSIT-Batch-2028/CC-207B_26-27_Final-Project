import 'package:websupark/models/pass_type.dart';

/// Every vehicle pass number has exactly 3 digits.
///
///  - Passes WITH parking (student, parent/guardian, faculty/staff):
///    one letter before the digits  ->  S124
///  - Yellow pass (without parking privilege): the digits only  ->  124
///
/// People write them in many ways (S124, S-124, S 124, s 124 ...). The app
/// always STORES and compares the clean form: capital letter, then digits,
/// no spaces or dashes.
const int passNumberDigits = 3;

/// Spaces, dashes (also the long ones), underscores, dots and middle dots.
final RegExp _separators = RegExp(r'[\s\-\u2010-\u2015_.\u00B7]');

final RegExp _parkingPattern = RegExp(r'^[A-Z]\d{3}$');
final RegExp _yellowPattern = RegExp(r'^\d{3}$');

/// "s - 124" -> "S124", " 124 " -> "124". Does not check the format.
String normalizePassNumber(String? raw) =>
    (raw ?? '').toUpperCase().replaceAll(_separators, '');

/// Letter + 3 digits (S124).
bool isParkingPassNumber(String? raw) =>
    _parkingPattern.hasMatch(normalizePassNumber(raw));

/// 3 digits only (124).
bool isYellowPassNumber(String? raw) =>
    _yellowPattern.hasMatch(normalizePassNumber(raw));

/// Either valid format.
bool isValidPassNumber(String? raw) =>
    isParkingPassNumber(raw) || isYellowPassNumber(raw);

/// The letter printed before the number of each pass type.
/// ONLY PLACE to change if the school uses different letters.
String passLetterFor(PassType type) => switch (type) {
  PassType.studentWithParking => 'S',
  PassType.parentGuardianWithParking => 'P',
  PassType.facultyStaffWithParking => 'E',
  PassType.withoutParking => '',
};

/// "S124" for a student pass, "124" for a Yellow pass.
String passNumberExample(PassType type) => '${passLetterFor(type)}124';

/// Short rule text for forms.
String passNumberRule(PassType type) => type.hasParkingPrivilege
    ? 'A letter and 3 digits, e.g. ${passNumberExample(type)}'
    : '3 digits only, e.g. 124';

/// General check (any pass type). Used where the pass type is not known yet,
/// such as sign-up and the scanner's manual entry.
String? validatePassNumberInput(String? value) {
  final text = (value ?? '').trim();
  if (text.isEmpty) return 'Enter the pass number';
  if (!isValidPassNumber(text)) {
    return 'Use a letter and 3 digits (S124), or 3 digits for a Yellow pass (124)';
  }
  return null;
}

/// Check against a pass type: parking passes need the letter, Yellow passes
/// must not have one.
String? validatePassNumberForType(String? value, PassType type) {
  final text = (value ?? '').trim();
  if (text.isEmpty) return 'Enter the pass number';

  final ok = type.hasParkingPrivilege
      ? isParkingPassNumber(text)
      : isYellowPassNumber(text);
  return ok ? null : passNumberRule(type);
}

/// The clean pass number, or null if the text is not a valid pass number.
String? parsePassNumber(String? raw) =>
    isValidPassNumber(raw) ? normalizePassNumber(raw) : null;