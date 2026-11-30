import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

/// Connects Flutter Web to the Teachable Machine helper in web/tm_helper.js
/// (it defines window.classifyPassImage).
@JS('classifyPassImage')
external JSPromise<JSString> _classifyPassImage(JSString imageDataUrl);

class PassPrediction {
  final String label;
  final double confidence;
  const PassPrediction(this.label, this.confidence);
}

/// Teachable Machine image model: which pass is shown in the photo.
class PassClassifierService {
  PassClassifierService._();

  /// false when web/tm_helper.js is not loaded in web/index.html.
  static bool get isAvailable => globalContext.has('classifyPassImage');

  /// Every class of the model with its probability (empty when the helper
  /// is not available). The scan screen adds them up per pass COLOR.
  static Future<List<PassPrediction>> classifyAll(Uint8List imageBytes) async {
    if (imageBytes.isEmpty || !isAvailable) return const [];

    final dataUrl = 'data:image/jpeg;base64,${base64Encode(imageBytes)}';
    final json = (await _classifyPassImage(dataUrl.toJS).toDart).toDart;

    final result = <PassPrediction>[];
    for (final item in jsonDecode(json) as List) {
      final label = item['label'];
      final probability = item['probability'];

      // Skip anything that is not a real label and number.
      if (label is! String || probability is! num) continue;
      result.add(PassPrediction(label, probability.toDouble()));
    }

    if (result.isEmpty) {
      throw Exception('The color model returned no valid result.');
    }
    return result;
  }

  /// Returns the single most likely class, or null when the helper is not
  /// available.
  static Future<PassPrediction?> classify(Uint8List imageBytes) async {
    final all = await classifyAll(imageBytes);

    PassPrediction? best;
    for (final p in all) {
      if (best == null || p.confidence > best.confidence) best = p;
    }
    return best;
  }
}