// Options and limits of the staff item form (Figma "ItemEditorModal").
//
// OWNER: Member 1.

import 'package:orange150_rental/shared/models/item.dart';

/// One accessory on the shop's paper form, with its kinds when it has
/// some (e.g. Gloves: Satin / Knitted / Sequin).
class InclusionOption {
  /// Creates the option.
  const InclusionOption(this.label, [this.variants = const []]);

  /// Name shown next to the checkbox and saved in items.inclusions.
  final String label;

  /// Kinds staff pick from; empty when there are none.
  final List<String> variants;

  /// The saved text: "Crown", or "Gloves (Satin)" with a kind.
  String textFor(String? variant) =>
      variant == null ? label : '$label ($variant)';
}

/// Size choices, photo limits and checks for the item form.
abstract final class ItemFormRules {
  /// The accessories on the shop's paper reservation form, as checkboxes.
  /// Shoe and long-sleeve SIZES are given by the customer at checkout.
  static const List<InclusionOption> inclusionOptions = [
    InclusionOption('Earrings & necklace'),
    InclusionOption('Crown'),
    InclusionOption('Gloves', ['Satin', 'Knitted', 'Sequin']),
    InclusionOption('Cape', ['Girl', 'Boy']),
    InclusionOption('Tulle'),
    InclusionOption('Shoes'),
    InclusionOption('Back collar', ['With feathers', 'No feathers']),
    InclusionOption('Ribbon'),
    InclusionOption('Filipiniana sleeves'),
    InclusionOption('Bowtie / Necktie / Brooch', [
      'Bowtie',
      'Necktie',
      'Brooch',
    ]),
    InclusionOption('Long sleeves'),
    InclusionOption('Pillow (bearer)'),
  ];

  /// The option and kind that [text] was saved from, or null for a
  /// custom inclusion. Case-insensitive.
  static (InclusionOption, String?)? matchInclusion(String text) {
    final t = text.trim().toLowerCase();
    for (final option in inclusionOptions) {
      if (t == option.label.toLowerCase()) return (option, null);
      for (final v in option.variants) {
        if (t == option.textFor(v).toLowerCase()) return (option, v);
      }
    }
    return null;
  }

  /// Item type choices, named like the customer Browse tabs (Gowns, Dress,
  /// Suit; see ItemType.tabs).
  static final List<(ItemType, String)> typeOptions = [
    for (final t in ItemType.tabs) (t, t.tabLabel),
  ];

  /// [typeOptions], plus [current] when an older item uses a type that is
  /// no longer offered (Long gown, Bearer), so editing it keeps its type.
  static List<(ItemType, String)> typeOptionsFor(ItemType current) => [
    ...typeOptions,
    if (!typeOptions.any((o) => o.$1 == current)) (current, current.label),
  ];

  /// Sizes offered for adult items.
  static const List<String> adultSizes = [
    'XS',
    'S',
    'M',
    'L',
    'XL',
    'XXL',
    'Free size',
  ];

  /// Sizes offered for kids' items (age ranges).
  static const List<String> kidsSizes = [
    '2-4',
    '4-6',
    '6-8',
    '8-10',
    '10-12',
    '12-14',
  ];

  /// The size list for [group].
  static List<String> sizesFor(AgeGroup group) =>
      group == AgeGroup.kids ? kidsSizes : adultSizes;

  /// True when [size] is one of the listed sizes for [group]; other
  /// non-blank sizes are kept as a custom ("Other") size.
  static bool isListedSize(String size, AgeGroup group) =>
      sizesFor(group).contains(size.trim());

  /// Most photos an item can have.
  static const int maxPhotos = 6;

  /// Largest photo file uploaded, in bytes (3 MB). Bigger photos are
  /// compressed first (PhotoCompressor).
  static const int maxPhotoBytes = 3 * 1024 * 1024;

  /// Longest item name (same as the database check).
  static const int maxNameLength = 120;

  /// Highest rental price accepted.
  static const double maxPrice = 100000;

  /// Error for the price text, or null when valid.
  static String? priceError(String? text) {
    final value = double.tryParse((text ?? '').trim());
    if ((text ?? '').trim().isEmpty) return 'Rental price is required.';
    if (value == null || value <= 0) {
      return 'Enter a price greater than zero.';
    }
    if (value > maxPrice) return 'Enter a price up to ₱100,000.';
    return null;
  }
}
