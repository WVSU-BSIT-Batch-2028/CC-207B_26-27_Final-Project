
import 'package:websupark/models/renewal_request.dart';

abstract class RenewalRepository {
  Future<RenewalRequest?> findPendingByPassNumber(String passNumber);

  Future<void> submitRenewal({
    required String driverId,
    required String vehicleId,
    required String passNumber,
    required String academicYear,
    required DateTime visitDate,
  });
}
