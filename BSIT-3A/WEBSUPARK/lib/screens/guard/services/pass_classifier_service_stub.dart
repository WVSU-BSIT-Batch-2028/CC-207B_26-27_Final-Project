import 'dart:typed_data';

import 'pass_prediction.dart';

class PassClassifierService {
  PassClassifierService._();

  static bool get isAvailable => false;

  static Future<List<PassPrediction>> classifyAll(
    Uint8List imageBytes,
  ) async {
    return const [];
  }

  static Future<PassPrediction?> classify(Uint8List imageBytes) async {
    return null;
  }
}