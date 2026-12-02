// One notification for the signed-in person
class AppNotification {
  final String id;
  final String title;
  final String body;
  final String type;
  final String? reservationId;
  final String? catalogueMedicineId;
  final String? branchId;
  final DateTime? readAt;
  final DateTime createdAt;

  const AppNotification({
    required this.id,
    required this.title,
    required this.body,
    this.type = '',
    this.reservationId,
    this.catalogueMedicineId,
    this.branchId,
    required this.readAt,
    required this.createdAt,
  });

  bool get isUnread => readAt == null;

  AppNotification copyWith({DateTime? readAt}) {
    return AppNotification(
      id: id,
      title: title,
      body: body,
      type: type,
      reservationId: reservationId,
      catalogueMedicineId: catalogueMedicineId,
      branchId: branchId,
      readAt: readAt ?? this.readAt,
      createdAt: createdAt,
    );
  }

  static String? _branchIdFromDedupe(String type, String? dedupeKey) {
    if (dedupeKey == null || dedupeKey.isEmpty) return null;
    if (type == 'lto_renewal' || type == 'prc_renewal_pending') {
      final parts = dedupeKey.split(':');
      if (parts.length >= 2 && parts[0] == 'lto_renewal') return parts[1];
      if (parts.length >= 2 && parts[0] == 'prc_renewal') return parts[1];
    }
    return null;
  }

  static String? _catalogueMedicineIdFromDedupe(String type, String? dedupeKey) {
    if (dedupeKey == null || dedupeKey.isEmpty) return null;
    if (type != 'catalogue_medicine_active' && type != 'catalogue_medicine_added') {
      return null;
    }
    final parts = dedupeKey.split(':');
    if (parts.length < 2) return null;
    return parts[1];
  }

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    final type = json['type'] as String? ?? '';
    return AppNotification(
      id: json['id'] as String,
      title: json['title'] as String,
      body: json['body'] as String,
      type: type,
      reservationId: json['reservation_id'] as String?,
      catalogueMedicineId: _catalogueMedicineIdFromDedupe(
        type,
        json['dedupe_key'] as String?,
      ),
      branchId: _branchIdFromDedupe(type, json['dedupe_key'] as String?),
      readAt: json['read_at'] == null ? null : DateTime.parse(json['read_at'] as String),
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}