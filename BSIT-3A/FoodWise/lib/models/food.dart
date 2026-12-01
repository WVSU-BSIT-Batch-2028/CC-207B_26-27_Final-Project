class Food {
  final int id;
  final String documentId;
  final String name;
  final String description;
  final double price;
  final bool isAvailable;
  final double? caloriesKcal;
  final String? nutritionSource;
  final String? imageUrl;
  final String categoryName;
  final String? categoryImageUrl;
  final String businessName;
  final String businessAddress;

  Food({
    required this.id,
    required this.documentId,
    required this.name,
    required this.description,
    required this.price,
    required this.isAvailable,
    this.caloriesKcal,
    this.nutritionSource,
    this.imageUrl,
    required this.categoryName,
    this.categoryImageUrl,
    required this.businessName,
    required this.businessAddress,
  });

  static Map<String, dynamic> _asMap(dynamic value) {
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }

    return {};
  }

  static String? _categoryPhoto(dynamic value) {
    final uri = Uri.tryParse(value?.toString().trim() ?? '');
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
    // Resize Sanity assets for the 64 logical-pixel category thumbnail.
    if (uri.host == 'cdn.sanity.io') {
      return uri.replace(queryParameters: {
        ...uri.queryParameters,
        'w': '192',
        'auto': 'format',
      }).toString();
    }
    return uri.toString();
  }

  // Stable local numeric identifier for compatibility with
  // existing UI code that expects an integer ID.
  // Always use documentId for database operations.
  static int _stableNumericId(String value) {
    var hash = 0x811c9dc5;

    for (final unit in value.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }

    return hash;
  }

  factory Food.fromSanityJson(Map<String, dynamic> json) {
    final documentId = json['_id']?.toString().trim() ?? '';

    if (documentId.isEmpty) {
      throw const FormatException(
        'Sanity Food Item is missing its document ID.',
      );
    }

    final rawPrice = json['price'];
    if (rawPrice is! num || !rawPrice.isFinite || rawPrice < 0) {
      throw const FormatException('Food listing has an invalid price.');
    }
    final business = _asMap(json['business']);
    final category = _asMap(json['category']);

    final rawImageUrl = json['imageUrl']?.toString().trim();

    final imageUri = rawImageUrl == null || rawImageUrl.isEmpty
        ? null
        : Uri.tryParse(rawImageUrl);

    final validImageUrl =
        imageUri != null &&
            (imageUri.scheme == 'https' || imageUri.scheme == 'http')
        ? imageUri.toString()
        : null;

    return Food(
      id: _stableNumericId(documentId),
      documentId: documentId,
      name: json['name']?.toString() ?? 'Unnamed Food',
      description: json['description']?.toString() ?? '',
      price: rawPrice.toDouble(),
      isAvailable: json['isAvailable'] == true,
      caloriesKcal: (json['caloriesKcal'] as num?)?.toDouble(),
      nutritionSource: json['nutritionSource']?.toString(),
      imageUrl: validImageUrl,
      categoryName: category['name']?.toString() ?? 'Uncategorized',
      categoryImageUrl: _categoryPhoto(category['imageUrl']),
      businessName: business['name']?.toString() ?? 'Unknown Business',
      businessAddress: business['address']?.toString() ?? '',
    );
  }
}
