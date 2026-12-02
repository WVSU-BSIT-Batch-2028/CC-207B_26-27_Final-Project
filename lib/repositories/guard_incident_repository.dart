import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:websupark/repositories/firestore_parking_repository.dart';

/// One reported violation with everything the Incident Details page shows.
class IncidentRecord {
  const IncidentRecord({
    required this.id,
    required this.plate,
    required this.passNumber,
    required this.passType,
    required this.assignedAreaId,
    required this.assignedSlot,
    required this.observedAreaId,
    required this.observedSlotId,
    required this.violationType,
    required this.guardName,
    required this.guardUnit,
    required this.notes,
    required this.status,
    required this.reportedAt,
    required this.offenseNumber,
    required this.photoCount,
  });

  final String id; // the incident reference, e.g. INC-2026-1128-003
  final String plate;
  final String? passNumber;
  final String? passType;
  final String? assignedAreaId;
  final String? assignedSlot;
  final String observedAreaId;
  final String? observedSlotId;
  final String violationType; // enum name, e.g. unauthorizedParking
  final String? guardName;
  final String? guardUnit;
  final String? notes;
  final String status; // pending, inReview, resolved
  final DateTime? reportedAt; // server time (null for a few ms after saving)
  final int? offenseNumber;
  final int? photoCount;

  factory IncidentRecord.fromMap(String id, Map<String, dynamic> d) {
    final stamp = d['reportedAt'];
    return IncidentRecord(
      id: id,
      plate: (d['plate'] as String?) ?? '-',
      passNumber: d['passNumber'] as String?,
      passType: d['passType'] as String?,
      assignedAreaId: d['assignedAreaId'] as String?,
      assignedSlot: d['assignedSlot'] as String?,
      observedAreaId: (d['observedAreaId'] as String?) ?? '-',
      observedSlotId: d['observedSlotId'] as String?,
      violationType: (d['violationType'] as String?) ?? '',
      guardName: d['guardName'] as String?,
      guardUnit: d['guardUnit'] as String?,
      notes: d['notes'] as String?,
      status: (d['status'] as String?) ?? 'pending',
      reportedAt: stamp is Timestamp ? stamp.toDate().toLocal() : null,
      offenseNumber: (d['offenseNumber'] as num?)?.toInt(),
      photoCount: (d['photoCount'] as num?)?.toInt(),
    );
  }
}

/// Everything the guard app needs from the `violations` collection
/// (history, incident numbers, evidence photos) in one place.
class GuardIncidentRepository {
  GuardIncidentRepository({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _violations =>
      _db.collection('violations');

  /// Every violation reported by one guard (live). The page filters by shift.
  Stream<List<ParkingViolationRecord>> watchByGuard(String guardUid) {
    return _violations
        .where('guardUid', isEqualTo: guardUid)
        .snapshots()
        .map(
          (s) => s.docs.map(ParkingViolationRecord.fromDocument).toList(),
        );
  }

  /// All violations of one plate, oldest first (used for the vehicle's
  /// history and for the offense number).
  Future<List<ParkingViolationRecord>> forPlate(String plate) async {
    final snapshot = await _violations.where('plate', isEqualTo: plate).get();
    final list = snapshot.docs
        .map(ParkingViolationRecord.fromDocument)
        .toList();
    final now = DateTime.now();
    list.sort(
      (a, b) => (a.reportedAt ?? now).compareTo(b.reportedAt ?? now),
    );
    return list;
  }

  /// "INC-2026-1129-053912": date + the time of day to the second.
  /// It is built on the device, so it needs NO database read (the earlier
  /// version counted today's violations first, which was one more thing that
  /// could fail), and two reports are never filed in the same second by the
  /// same officer.
  Future<String> nextIncidentRef() async {
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');

    return 'INC-${now.year}-${two(now.month)}${two(now.day)}-'
        '${two(now.hour)}${two(now.minute)}${two(now.second)}';
  }

  /// Saves the evidence photos under violations/{ref}/evidence/photo_N.
  /// Same ids every time, so a retry simply overwrites.
  Future<void> saveEvidence(
    String incidentRef,
    List<Uint8List> photos, {
    required String guardUid,
  }) async {
    final collection = _violations.doc(incidentRef).collection('evidence');
    final batch = _db.batch();

    for (var i = 0; i < photos.length; i++) {
      batch.set(collection.doc('photo_${i + 1}'), {
        'index': i,
        'mime': 'image/jpeg',
        'data': base64Encode(photos[i]),
        'guardUid': guardUid,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
  }

  Future<List<Uint8List>> loadEvidence(String incidentRef) async {
    final snapshot = await _violations
        .doc(incidentRef)
        .collection('evidence')
        .get();

    final docs = snapshot.docs.toList()
      ..sort(
        (a, b) => ((a.data()['index'] as num?) ?? 0).compareTo(
          (b.data()['index'] as num?) ?? 0,
        ),
      );

    return [
      for (final d in docs) base64Decode(d.data()['data'] as String),
    ];
  }

  /// Live copy of one incident (status changes when Head Security reviews it).
  Stream<IncidentRecord?> watchIncident(String incidentRef) {
    return _violations.doc(incidentRef).snapshots().map((doc) {
      final data = doc.data();
      return data == null ? null : IncidentRecord.fromMap(doc.id, data);
    });
  }

  Future<IncidentRecord?> fetchIncident(String incidentRef) async {
    final doc = await _violations.doc(incidentRef).get();
    final data = doc.data();
    return data == null ? null : IncidentRecord.fromMap(doc.id, data);
  }
}