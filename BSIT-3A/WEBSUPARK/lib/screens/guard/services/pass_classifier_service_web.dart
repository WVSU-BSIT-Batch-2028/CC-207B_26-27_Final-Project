import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

/// Connects Flutter Web to the Teachable Machine helper in web/tm_helper.js.
@JS('classifyPassImage')
external JSPromise<JSString> _classifyPassImage(JSString imageDataUrl);

class PassPrediction {
  final String label;
  final double confidence;

  const PassPrediction(this.label, this.confidence);
}

class PassClassifierService {
  PassClassifierService._();

  static bool get isAvailable => globalContext.has('classifyPassImage');

  static Future<List<PassPrediction>> classifyAll(
    Uint8List imageBytes, {
    String mimeType = 'image/jpeg',
  }) async {
    if (imageBytes.isEmpty || !isAvailable) return const [];

    final dataUrl = 'data:$mimeType;base64,${base64Encode(imageBytes)}';
    final json = (await _classifyPassImage(dataUrl.toJS).toDart).toDart;

    final result = <PassPrediction>[];
    for (final item in jsonDecode(json) as List) {
      final label = item['label'];
      final probability = item['probability'];

      if (label is! String || probability is! num) continue;
      result.add(PassPrediction(label, probability.toDouble()));
    }

    if (result.isEmpty) {
      throw Exception('The color model returned no valid result.');
    }
    return result;
  }

  static Future<PassPrediction?> classify(Uint8List imageBytes) async {
    final all = await classifyAll(imageBytes);

    PassPrediction? best;
    for (final prediction in all) {
      if (best == null || prediction.confidence > best.confidence) {
        best = prediction;
      }
    }
    return best;
  }
}
