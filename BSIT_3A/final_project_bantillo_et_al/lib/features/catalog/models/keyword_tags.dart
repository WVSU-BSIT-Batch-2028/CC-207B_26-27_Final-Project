// Type (style), color, material and sleeve type for the search filters
// (Figma "Search Results" dropdowns). Items have no such columns, so a tag
// matches when one of its words appears in the item's NAME or DESCRIPTION, at the start
// of a word, ignoring case (e.g. "red" matches "Red gown" and "Redgold",
// but not "tailored").
//
// OWNER: Member 1.

import 'package:orange150_rental/shared/models/item.dart';

/// One choice in a keyword dropdown, e.g. Color "Red".
class KeywordTag {
  /// Creates the tag; [words] default to the label.
  const KeywordTag(this.label, [this.words = const []]);

  /// Text in the dropdown.
  final String label;

  /// Words looked for; the label itself is always looked for too.
  final List<String> words;

  /// True when the item's name or description has one of the words.
  bool matches(Item item) {
    final text = '${item.name} ${item.description}'.toLowerCase();
    for (final word in [label, ...words]) {
      final w = RegExp.escape(word.toLowerCase());
      if (RegExp('(^|[^a-z])$w').hasMatch(text)) return true;
    }
    return false;
  }
}

/// The keyword dropdown lists, built from the words the shop's item names
/// and descriptions use.
abstract final class KeywordTags {
  /// Styles ("Type" dropdown under the search bar).
  static const List<KeywordTag> styles = [
    KeywordTag('Ballgown', ['ball gown']),
    KeywordTag('Long train', ['longtrain', 'train']),
    KeywordTag('Party dress', ['party']),
    KeywordTag('Pageant'),
    KeywordTag('Prince suit', ['prince']),
    KeywordTag('Tuxedo'),
    KeywordTag('Suit jacket / Blazer', ['blazer', 'jacket']),
    KeywordTag('A-line', ['a line']),
    KeywordTag('Caped', ['cape']),
  ];

  /// Colors.
  static const List<KeywordTag> colors = [
    KeywordTag('Red', ['crimson', 'scarlet']),
    KeywordTag('Burgundy', ['maroon', 'wine']),
    KeywordTag('Orange'),
    KeywordTag('Yellow'),
    KeywordTag('Gold', ['golden']),
    KeywordTag('Green', ['emerald']),
    KeywordTag('Teal'),
    KeywordTag('Blue', ['navy']),
    KeywordTag('Purple', ['lavender', 'violet', 'lilac']),
    KeywordTag('Pink', ['blush', 'rose']),
    KeywordTag('White', ['ivory']),
    KeywordTag('Silver'),
    KeywordTag('Black'),
  ];

  /// Materials and finishes.
  static const List<KeywordTag> materials = [
    KeywordTag('Sequin', ['sequence']),
    KeywordTag('Beaded', ['bead']),
    KeywordTag('Embroidered', ['embroider']),
    KeywordTag('Tulle'),
    KeywordTag('Lace'),
    KeywordTag('Satin'),
    KeywordTag('Feather'),
    KeywordTag('Ruffled', ['ruffle']),
  ];

  /// The tags of [tags] that at least one of [items] has, so a dropdown
  /// only offers what the current search (or funnel category) contains.
  /// [selected] is always kept so the current choice stays visible.
  static List<KeywordTag> presentIn(
    List<KeywordTag> tags,
    List<Item> items, {
    KeywordTag? selected,
  }) => [
    for (final t in tags)
      if (t == selected || items.any(t.matches)) t,
  ];

  /// Sleeve types.
  static const List<KeywordTag> sleeves = [
    KeywordTag('Off-shoulder', ['off shoulder', 'offshoulder']),
    KeywordTag('Sleeveless'),
    KeywordTag('Tube', ['strapless']),
    KeywordTag('Filipiniana', ['butterfly sleeve', 'terno']),
    KeywordTag('Puff-sleeve', ['puff sleeve', 'puff']),
  ];
}
