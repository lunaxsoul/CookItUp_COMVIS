import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart' show rootBundle;
import 'package:onnxruntime/onnxruntime.dart';

import '../models/food_prediction.dart';
import 'image_preprocessor.dart';

/// Model: custom MobileNetV4 (fine-tuned, 21 food classes), exported to ONNX.
/// - Input : float32 [1, 3, 256, 256] (NCHW, RGB), tensor name `image`.
/// - Output: float32 [1, 21] logits, tensor name `logits` (softmax applied here).
///
class ClassifierService {
  static const _modelAsset = 'assets/models/model.onnx';
  static const _labelsAsset = 'assets/models/labels.json';
  static const _inputName = 'image';

  OrtSession? _session;
  OrtSessionOptions? _sessionOptions;
  List<String> _labels = const [];
  Future<void>? _loading;

  bool get isReady => _session != null;

  Future<void> loadModel() {
    if (isReady) return Future.value();
    return _loading ??= _load().whenComplete(() => _loading = null);
  }

  Future<void> _load() async {
    OrtEnv.instance.init();

    final modelData = await rootBundle.load(_modelAsset);
    final options = OrtSessionOptions();
    final session = OrtSession.fromBuffer(
      modelData.buffer.asUint8List(),
      options,
    );

    final rawLabels = await rootBundle.loadString(_labelsAsset);
    final labels = (jsonDecode(rawLabels) as List).cast<String>();

    _sessionOptions = options;
    _session = session;
    _labels = List.unmodifiable(labels);
  }

  Future<FoodPrediction> classify(File imageFile) async {
    if (!isReady) {
      await loadModel();
    }

    final fileBytes = await imageFile.readAsBytes();
    final pixels = await compute(preprocessImageBytes, fileBytes);

    final input = OrtValueTensor.createTensorWithDataList(
      pixels,
      [1, 3, kModelInputSize, kModelInputSize],
    );
    final runOptions = OrtRunOptions();
    List<OrtValue?>? outputs;

    try {
      outputs = await _session!.runAsync(runOptions, {_inputName: input});
      final raw = (outputs![0]!.value as List).first as List;
      final logits = raw.map((e) => (e as num).toDouble()).toList();

      final probs = _softmax(logits);
      var bestIndex = 0;
      for (var i = 1; i < probs.length; i++) {
        if (probs[i] > probs[bestIndex]) bestIndex = i;
      }

      final label = bestIndex < _labels.length ? _labels[bestIndex] : 'Unknown';
      return FoodPrediction(
        image: imageFile,
        label: label,
        confidence: probs[bestIndex].clamp(0.0, 1.0).toDouble(),
      );
    } finally {
      input.release();
      runOptions.release();
      outputs?.forEach((e) => e?.release());
    }
  }

  List<double> _softmax(List<double> logits) {
    final maxLogit = logits.reduce(math.max);
    final exps = logits.map((l) => math.exp(l - maxLogit)).toList();
    final sum = exps.reduce((a, b) => a + b);
    return exps.map((e) => e / sum).toList();
  }

  void dispose() {
    _session?.release();
    _sessionOptions?.release();
    _session = null;
    _sessionOptions = null;
    OrtEnv.instance.release();
  }
}