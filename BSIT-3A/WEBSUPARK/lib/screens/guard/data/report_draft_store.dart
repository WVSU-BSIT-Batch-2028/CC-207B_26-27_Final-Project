import 'dart:convert';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';

/// What the officer has typed so far in a violation report.
class ReportDraft {
  const ReportDraft({
    required this.violationType,
    required this.notes,
    required this.areaId,
    required this.slotId,
    required this.verified,
    required this.photos,
    required this.savedAt,
  });

  final String violationType; // ViolationType.name
  final String notes;
  final String? areaId;
  final String? slotId;
  final bool verified;
  final List<Uint8List> photos;
  final DateTime savedAt;
}

/// Saves report drafts on the device (browser storage on the web), one draft
/// per officer and vehicle, so nothing is lost if the app is closed.
class ReportDraftStore {
  ReportDraftStore._();

  static String _key(String guardUid, String vehicleId) =>
      'report_draft_${guardUid}_$vehicleId';

  static Future<void> save(
    String guardUid,
    String vehicleId,
    ReportDraft draft,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _key(guardUid, vehicleId),
        jsonEncode({
          'type': draft.violationType,
          'notes': draft.notes,
          'areaId': draft.areaId,
          'slotId': draft.slotId,
          'verified': draft.verified,
          'photos': [for (final p in draft.photos) base64Encode(p)],
          'savedAt': draft.savedAt.toIso8601String(),
        }),
      );
    } catch (_) {
      // Storage full or unavailable: the report itself still works.
    }
  }

  static Future<ReportDraft?> load(String guardUid, String vehicleId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key(guardUid, vehicleId));
      if (raw == null) return null;

      final map = jsonDecode(raw) as Map<String, dynamic>;
      return ReportDraft(
        violationType: (map['type'] as String?) ?? '',
        notes: (map['notes'] as String?) ?? '',
        areaId: map['areaId'] as String?,
        slotId: map['slotId'] as String?,
        verified: map['verified'] as bool? ?? false,
        photos: [
          for (final p in (map['photos'] as List<dynamic>? ?? const []))
            base64Decode(p as String),
        ],
        savedAt:
            DateTime.tryParse((map['savedAt'] as String?) ?? '') ??
            DateTime.now(),
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> clear(String guardUid, String vehicleId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_key(guardUid, vehicleId));
    } catch (_) {}
  }
}
