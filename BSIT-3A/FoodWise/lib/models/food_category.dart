class FoodCategory {
  final String id;
  final String name;
  final String? description;
  final String? imageUrl;
  final String? alt;

  const FoodCategory({
    required this.id,
    required this.name,
    this.description,
    this.imageUrl,
    this.alt,
  });

  factory FoodCategory.fromJson(Map<String, dynamic> json) {
    final rawImageUrl = json['imageUrl']?.toString().trim();
    final rawAlt = json['alt']?.toString().trim();
    final rawDescription = json['description']?.toString().trim();

    return FoodCategory(
      id: json['_id']?.toString() ?? '',
      name: (json['name'] ?? '').toString().trim(),
      description: rawDescription == null || rawDescription.isEmpty
          ? null
          : rawDescription,
      imageUrl: rawImageUrl == null || rawImageUrl.isEmpty
          ? null
          : rawImageUrl,
      alt: rawAlt == null || rawAlt.isEmpty ? null : rawAlt,
    );
  }
}
