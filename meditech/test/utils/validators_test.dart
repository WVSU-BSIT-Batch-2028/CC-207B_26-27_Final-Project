import 'package:flutter_test/flutter_test.dart';
import 'package:meditech/utils/validators.dart';

void main() {
  // Mobile numbers
  test('mobile number rules', () {
    expect(Validators.mobile('09171234567'), isNull);
    expect(Validators.mobile('9171234567'), isNotNull);
    expect(Validators.mobile(''), 'Required.');
  });

  // Names allow ñ, hyphens, and apostrophes
  test('name rules', () {
    expect(Validators.name('Dela Cruz'), isNull);
    expect(Validators.name("Peña-O'Neil"), isNull);
    expect(Validators.name('J'), isNotNull);
    expect(Validators.name('', optional: true), isNull);
  });

  test('FDA LTO digit rules', () {
    expect(Validators.ltoDigits('1234567890123'), isNull);
    expect(Validators.ltoDigits('123456789012'), isNotNull);
    expect(Validators.ltoDigits(''), 'Required.');
    expect(Validators.ltoFullNumber('1234567890123'), 'LTO-1234567890123');
    expect(Validators.ltoDigitsFromStored('LTO-1234567890123'), '1234567890123');
  });

  // Passwords need a letter and a number
  test('password rules', () {
    expect(Validators.password('Test1234'), isNull);
    expect(Validators.password('testtest'), isNotNull);
    expect(Validators.confirmPassword('Test1234', 'Test1234'), isNull);
    expect(Validators.confirmPassword('Test123', 'Test1234'), 'Passwords do not match.');
  });
}