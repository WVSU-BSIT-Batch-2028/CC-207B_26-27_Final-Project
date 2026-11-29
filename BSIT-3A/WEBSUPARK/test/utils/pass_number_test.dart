import 'package:flutter_test/flutter_test.dart';
import 'package:websupark/models/pass_type.dart';
import 'package:websupark/utils/pass_number.dart';

void main() {
  test('a parking pass is one letter and 3 digits', () {
    expect(validatePassNumberInput('S124'), isNull);
    expect(parsePassNumber('S124'), 'S124');
  });

  test('a Yellow pass is 3 digits only', () {
    expect(validatePassNumberInput('124'), isNull);
    expect(parsePassNumber('124'), '124');
  });

  test('spaces, dashes and lower case are ignored', () {
    for (final text in ['S124', 's124', 'S-124', 'S 124', ' s - 124 ', 'S.124']) {
      expect(parsePassNumber(text), 'S124', reason: text);
    }
    expect(parsePassNumber('1 2 4'), '124');
    expect(parsePassNumber('1-24'), '124');
  });

  test('rejects wrong formats', () {
    expect(validatePassNumberInput(null), isNotNull);
    expect(validatePassNumberInput(''), isNotNull);
    expect(validatePassNumberInput('12'), isNotNull);
    expect(validatePassNumberInput('1234'), isNotNull);
    expect(validatePassNumberInput('S12'), isNotNull);
    expect(validatePassNumberInput('S1234'), isNotNull);
    expect(validatePassNumberInput('SS124'), isNotNull);
    expect(validatePassNumberInput('124S'), isNotNull);
    expect(validatePassNumberInput('00921'), isNotNull); // old 5-digit format
    expect(parsePassNumber('S12A'), isNull);
  });

  test('the pass type decides whether a letter is required', () {
    expect(
      validatePassNumberForType('S124', PassType.studentWithParking),
      isNull,
    );
    expect(
      validatePassNumberForType('124', PassType.studentWithParking),
      isNotNull,
    );
    expect(validatePassNumberForType('124', PassType.withoutParking), isNull);
    expect(
      validatePassNumberForType('S124', PassType.withoutParking),
      isNotNull,
    );
  });

  test('each pass type has its letter', () {
    expect(passLetterFor(PassType.studentWithParking), 'S');
    expect(passLetterFor(PassType.parentGuardianWithParking), 'P');
    expect(passLetterFor(PassType.facultyStaffWithParking), 'E');
    expect(passLetterFor(PassType.withoutParking), '');
    expect(passNumberExample(PassType.withoutParking), '124');
  });
}