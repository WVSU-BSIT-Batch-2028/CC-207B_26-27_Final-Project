import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_litert/flutter_litert.dart';

import '../models/ai_result.dart';
import 'request_parser.dart';
import 'hybrid_suggestions.dart';
export '../models/ai_result.dart';

/// FoodWise on-device hybrid interpreter.
///
/// Initialize once before calling analyze(). Explicit rules remain available
/// if the LiteRT model fails to load. AI outputs are suggestions only.
class FoodWiseAiService {
  static const String _assets = 'assets/ai';

  static const Set<String> _safetyLabels = {
    'allergy_peanuts',
    'allergy_dairy',
    'allergy_seafood',
    'allergy_egg',
    'allergy_gluten',
    'restriction_gluten',
  };

  Interpreter? _interpreter;
  Map<String, int> _wordToIndex = {};
  List<String> _labels = [];
  int _sequenceLength = 32;
  double _threshold = 0.75;
  String? _modelError;

  bool get modelReady => _interpreter != null;
  String? get modelError => _modelError;

  Future<void> initialize() async {
    if (_interpreter != null) return;
    try {
      final vocabularyJson = jsonDecode(
        await rootBundle.loadString('$_assets/vocabulary.json'),
      ) as Map<String, dynamic>;
      final configJson = jsonDecode(
        await rootBundle.loadString('$_assets/model_config.json'),
      ) as Map<String, dynamic>;
      final labelJson = jsonDecode(
        await rootBundle.loadString('$_assets/labels.json'),
      ) as List<dynamic>;

      final vocabulary = (vocabularyJson['vocabulary'] as List<dynamic>)
          .map((word) => word.toString())
          .toList();
      _wordToIndex = {
        for (var i = 0; i < vocabulary.length; i++) vocabulary[i]: i,
      };
      _labels = labelJson.map((label) => label.toString()).toList();
      _sequenceLength = (vocabularyJson['max_sequence_length'] as num).toInt();
      _threshold = (configJson['confidence_threshold'] as num).toDouble();

      // Required for Flutter Web; a no-op on Android/iOS/desktop.
      await initializeWeb().timeout(const Duration(seconds: 15));
      final interpreter = await Interpreter.fromAsset(
        '$_assets/foodwise_intent.tflite',
      );
      final inputShape = interpreter.getInputTensor(0).shape;
      final outputShape = interpreter.getOutputTensor(0).shape;
      if (inputShape.length != 2 ||
          inputShape.last != _sequenceLength ||
          outputShape.length != 2 ||
          outputShape.last != _labels.length) {
        interpreter.close();
        throw StateError(
          'FoodWise model dimensions do not match the JSON assets.',
        );
      }
      _interpreter = interpreter;
      _modelError = null;
    } catch (error) {
      _modelError = error.toString();
      // The explicit parser remains usable without the neural network.
    }
  }

  FoodWiseAiResult analyze(String request) {
    final parsed = FoodWiseRequestParser().parse(request);
    final excludedFoods = parsed.excludedFoods;
    final explicit = parsed.detectedLabels;
    final requestedFoods = parsed.requestedFoods;
    final suggestions = <FoodWiseAiSuggestion>[];

    if (_interpreter != null && request.trim().isNotEmpty) {
      try {
        final tokens = _encodeForModel(request);
        final knownTokens = tokens.where((token) => token > 1).length;
        final wordCount = tokens.where((token) => token != 0).length;
        // Abstain on predominantly unknown input; rules remain available.
        if (wordCount == 0 || knownTokens / wordCount < 0.5) {
          return FoodWiseAiResult(
            request: request,
            detectedLabels: explicit,
            aiSuggestions: const [],
            restrictionsToConfirm: explicit
                .where(_safetyLabels.contains)
                .toList(),
            excludedFoods: excludedFoods,
            requestedFoods: requestedFoods,
            modelError: _modelError,
          );
        }
        final output = [List<double>.filled(_labels.length, 0.0)];
        _interpreter!.run([tokens], output);
        _modelError = null;
        suggestions.addAll(
          HybridSuggestions.select(
            parsed: parsed,
            labels: _labels,
            scores: output[0],
            threshold: _threshold,
          ),
        );
      } catch (error) {
        _modelError = error.toString();
        _interpreter?.close();
        _interpreter = null;
      }
    }

    return FoodWiseAiResult(
      request: request,
      detectedLabels: explicit,
      aiSuggestions: suggestions,
      restrictionsToConfirm: explicit.where(_safetyLabels.contains).toList(),
      excludedFoods: excludedFoods,
      requestedFoods: requestedFoods,
      modelError: _modelError,
    );
  }

  List<int> _encodeForModel(String text) {
    // Exactly matches Python: lowercase, strip ASCII punctuation,
    // normalize whitespace, split into words, pad with zero.
    final normalized = text
        .toLowerCase()
        .replaceAll(RegExp(r'[\x21-\x2F\x3A-\x40\x5B-\x60\x7B-\x7E]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final words = normalized.isEmpty ? <String>[] : normalized.split(' ');
    final ids = words
        .take(_sequenceLength)
        .map((word) => _wordToIndex[word] ?? 1)
        .toList();
    while (ids.length < _sequenceLength) {
      ids.add(0);
    }
    return ids;
  }

  void dispose() {
    _interpreter?.close();
    _interpreter = null;
  }
}
