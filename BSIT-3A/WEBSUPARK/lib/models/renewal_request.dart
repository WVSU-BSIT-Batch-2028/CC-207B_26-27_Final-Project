
import 'package:cloud_firestore/cloud_firestore.dart';

class RenewalRequest {
  const RenewalRequest({
    required this.id,
    required this.driverId,
    required this.vehicleId,
    required this.passNumber,
    required this.academicYear,
    required this.visitDate,
    required this.paymentMethod,
    required this.paymentStatus,
    required this.requestStatus,
    required this.submittedAt,
  });

  final String id;
  final String driverId;
  final String vehicleId;
  final String passNumber;
  final String academicYear;
  final DateTime visitDate;
  final String paymentMethod;
  final String paymentStatus;
  final String requestStatus;
  final DateTime submittedAt;

  factory RenewalRequest.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final data = snapshot.data()!;

    return RenewalRequest(
      id: snapshot.id,
      driverId: data['driverId'] as String,
      vehicleId: data['vehicleId'] as String,
      passNumber: data['passNumber'] as String,
      academicYear: data['academicYear'] as String,
      visitDate: (data['visitDate'] as Timestamp).toDate(),
      paymentMethod: data['paymentMethod'] as String,
      paymentStatus: data['paymentStatus'] as String,
      requestStatus: data['requestStatus'] as String,
      submittedAt: (data['submittedAt'] as Timestamp).toDate(),
    );
  }
}
