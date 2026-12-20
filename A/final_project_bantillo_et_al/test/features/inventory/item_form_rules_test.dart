// Item form rules (Figma item editor): sizes, photo limits and price.
// Run with: flutter test test/features/inventory

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'package:orange150_rental/features/inventory/models/item_form_rules.dart';
import 'package:orange150_rental/features/inventory/services/photo_compressor.dart';
import 'package:orange150_rental/shared/models/item.dart';

void main() {
  test('item types are the Browse tabs; older types stay editable', () {
    expect(ItemFormRules.typeOptionsFor(ItemType.gown).map((o) => o.$2), [
      'Gowns',
      'Dress',
      'Suit',
    ]);
    expect(ItemFormRules.typeOptionsFor(ItemType.bearer).map((o) => o.$1), [
      ItemType.gown,
      ItemType.dress,
      ItemType.suit,
      ItemType.bearer,
    ]);
  });

  test('inclusions: saved text maps back to its checkbox and kind', () {
    final gloves = ItemFormRules.inclusionOptions.firstWhere(
      (o) => o.label == 'Gloves',
    );
    expect(gloves.textFor('Satin'), 'Gloves (Satin)');
    expect(ItemFormRules.matchInclusion('gloves (satin)'), (gloves, 'Satin'));
    expect(ItemFormRules.matchInclusion('Crown')?.$2, isNull);
    expect(ItemFormRules.matchInclusion('Crown')?.$1.label, 'Crown');
    expect(ItemFormRules.matchInclusion('Veil'), isNull); // custom
  });

  test('size list follows the age group; other sizes are custom', () {
    expect(ItemFormRules.sizesFor(AgeGroup.adult), contains('M'));
    expect(ItemFormRules.sizesFor(AgeGroup.kids), contains('6-8'));
    expect(ItemFormRules.isListedSize(' M ', AgeGroup.adult), isTrue);
    expect(ItemFormRules.isListedSize('M', AgeGroup.kids), isFalse);
    expect(ItemFormRules.isListedSize('40R', AgeGroup.adult), isFalse);
  });

  group('PhotoCompressor', () {
    test('a small JPG is kept as it is', () {
      final jpg = img.encodeJpg(img.Image(width: 40, height: 30));
      final out = PhotoCompressor.prepare(jpg)!;
      expect(out.extension, 'jpg');
      expect(out.bytes, same(jpg));
    });

    test('a photo over the limit is compressed to a JPEG under it', () {
      // A noisy 400 x 400 PNG (about 480 KB) with a 300 KB limit.
      final big = img.Image(width: 400, height: 400);
      var seed = 7;
      for (final p in big) {
        seed = (seed * 1103515245 + 12345) & 0x7fffffff;
        p.setRgb(seed % 256, (seed >> 8) % 256, (seed >> 16) % 256);
      }
      final png = img.encodePng(big);
      const limit = 300 * 1024;
      expect(png.length, greaterThan(limit));
      final out = PhotoCompressor.prepare(png, maxBytes: limit)!;
      expect(out.extension, 'jpg');
      expect(out.bytes.length, lessThanOrEqualTo(limit));
    });

    test('a file that is not a picture is refused', () {
      final junk = Uint8List.fromList(List.filled(64, 7));
      expect(PhotoCompressor.prepare(junk), isNull);
      expect(PhotoCompressor.sniffType(junk), isNull);
    });
  });

  test('price must be above zero and at most 100,000', () {
    expect(ItemFormRules.priceError(''), 'Rental price is required.');
    expect(ItemFormRules.priceError('0'), isNotNull);
    expect(ItemFormRules.priceError('100001'), isNotNull);
    expect(ItemFormRules.priceError('2500.50'), isNull);
  });
}
