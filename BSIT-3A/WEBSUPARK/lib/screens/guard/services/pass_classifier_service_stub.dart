import 'dart:typed_data';

class PassPrediction {
  final String label;
  final double confidence;

  const PassPrediction(this.label, this.confidence);
}

class PassClassifierService {
  PassClassifierService._();

  static bool get isAvailable => false;

  static Future<List<PassPrediction>> classifyAll(
    Uint8List imageBytes, {
    String mimeType = 'image/jpeg',
  }) async => const [];

  static Future<PassPrediction?> classify(Uint8List imageBytes) async => null;
}
