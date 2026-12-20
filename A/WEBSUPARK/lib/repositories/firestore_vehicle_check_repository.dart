import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:websupark/repositories/vehicle_check_repository.dart';
import 'package:websupark/screens/guard/models/vehicle_check.dart';

class FirestoreVehicleCheckRepository implements VehicleCheckRepository {
  FirestoreVehicleCheckRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _checks =>
      _firestore.collection('vehicle_checks');

  VehicleCheck _fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    final created = data['createdAt'];

    return VehicleCheck(
      id: doc.id,
      plate: data['plate'] as String,
      time: data['time'] as String,
      location: data['location'] as String,
      status: CheckStatus.values.byName(data['status'] as String),
      incidentRef: data['incidentRef'] as String?,
      driverName: data['driverName'] as String?,
      passTypeLabel: data['passTypeLabel'] as String?,
      createdAt: created is Timestamp ? created.toDate().toLocal() : null,
      passNumber: data['passNumber'] as String?,
      assignedAreaLabel: data['assignedAreaLabel'] as String?,
      guardName: data['guardName'] as String?,
    );
  }

  /// Newest first. A check that was just saved has no server time yet,
  /// so it counts as "now" and stays at the top.
  List<VehicleCheck> _newestFirst(List<VehicleCheck> list) {
    final now = DateTime.now();
    list.sort((a, b) => (b.createdAt ?? now).compareTo(a.createdAt ?? now));
    return list;
  }

  @override
  Future<String> save(
    VehicleCheck check, {
    required String guardUid,
    required String guardName,
  }) async {
    final ref = await _checks.add({
      'plate': check.plate,
      'time': check.time,
      'location': check.location,
      'status': check.status.name,
      'incidentRef': check.incidentRef,
      'driverName': check.driverName,
      'passTypeLabel': check.passTypeLabel,
      'passNumber': check.passNumber,
      'assignedAreaLabel': check.assignedAreaLabel,
      'guardUid': guardUid,
      'guardName': guardName,
      'createdAt': FieldValue.serverTimestamp(),
    });
    return ref.id;
  }

  @override
  Future<void> update(String id, {CheckStatus? status, String? incidentRef}) {
    return _checks.doc(id).update({
      if (status != null) 'status': status.name,
      'incidentRef': ?incidentRef,
    });
  }

  @override
  Stream<List<VehicleCheck>> watchRecent({int limit = 20}) {
    return _checks
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((snapshot) => snapshot.docs.map(_fromDoc).toList());
  }

  @override
  Stream<List<VehicleCheck>> watchSince(DateTime since) {
    return _checks
        .where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(since))
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs.map(_fromDoc).toList());
  }

  @override
  Stream<List<VehicleCheck>> watchForGuard(String guardUid) {
    // One equality filter only (no ordering) so no Firestore index is needed.
    return _checks
        .where('guardUid', isEqualTo: guardUid)
        .snapshots()
        .map((snapshot) => _newestFirst(snapshot.docs.map(_fromDoc).toList()));
  }

  @override
  Future<VehicleCheck?> lastForPlate(String plate) async {
    final snapshot = await _checks.where('plate', isEqualTo: plate).get();
    if (snapshot.docs.isEmpty) return null;
    return _newestFirst(snapshot.docs.map(_fromDoc).toList()).first;
  }

  @override
  Future<List<VehicleCheck>> getAll() async {
    final snapshot = await _checks.orderBy('createdAt', descending: true).get();
    return snapshot.docs.map(_fromDoc).toList();
  }
}
