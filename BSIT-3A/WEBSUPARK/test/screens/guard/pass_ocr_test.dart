import 'package:flutter_test/flutter_test.dart';
import 'package:websupark/screens/guard/ocr/pass_ocr_base.dart';

void main() {
  test('finds a letter and 3 digits however they are spaced', () {
    for (final text in ['S124', 'S-124', 'S 124', 's  124', 'S - 1 2 4', 'S\n124']) {
      expect(extractPassNumbers(text), contains('S124'), reason: text);
    }
  });

  test('finds the number inside other printed text', () {
    const text = 'WVSU VEHICLE PASS\nSTUDENT\nValid until 31 Mar 2027\nS-124\nABC 1234';
    expect(extractPassNumbers(text).first, 'S124');
  });

  test('finds a Yellow pass (3 digits only)', () {
    expect(extractPassNumbers('YELLOW PASS 124'), contains('124'));
    expect(extractPassNumbers('1 2 4'), contains('124'));
  });

  test('fixes letters that look like digits', () {
    expect(extractPassNumbers('S12O'), contains('S120'));
    expect(extractPassNumbers('P l24'), contains('P124'));
  });

  test('does not invent numbers from words or long numbers', () {
    expect(extractPassNumbers('PARKING SOLID'), isEmpty);
    expect(extractPassNumbers('Valid until 2027'), isEmpty);
    expect(extractPassNumbers(''), isEmpty);
  });

  test('a lettered number is preferred over the same digits alone', () {
    final found = extractPassNumbers('S 124');
    expect(found.first, 'S124');
    expect(found.contains('124'), isFalse);
  });
}