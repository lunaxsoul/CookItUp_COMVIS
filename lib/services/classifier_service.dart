import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart' show rootBundle;
import 'package:onnxruntime/onnxruntime.dart';

import '../models/food_prediction.dart';
import 'image_preprocessor.dart';
import 'model_config.dart';

/// Classifier ONNX
class ClassifierService {
  ClassifierService([ModelConfig? config])
      : _config = config ?? kModelConfigs.first;

  ModelConfig _config;
  OrtSession? _session;
  OrtSessionOptions? _sessionOptions;
  List<String> _labels = const [];
  Future<void>? _loading;

  Duration lastInferenceTime = Duration.zero;
  Duration lastModelLoadTime = Duration.zero;
  int lastModelSizeBytes = 0;

  ModelConfig get config => _config;
  bool get isReady => _session != null;

  Future<void> useModel(ModelConfig next) async {
    if (next.id == _config.id && isReady) return;
    _releaseSession();
    _config = next;
    await loadModel();
  }

  Future<void> reloadModel(ModelConfig next) async {
    _releaseSession();
    _config = next;
    await loadModel();
  }

  Future<void> loadModel() {
    if (isReady) return Future.value();
    return _loading ??= _load().whenComplete(() => _loading = null);
  }

  Future<void> _load() async {
    final loadWatch = Stopwatch()..start();
    OrtEnv.instance.init();

    final modelData = await rootBundle.load(_config.asset);
    final bytes = modelData.buffer.asUint8List(
      modelData.offsetInBytes,
      modelData.lengthInBytes,
    );
    final options = OrtSessionOptions();
    final session = OrtSession.fromBuffer(bytes, options);

    final raw = await rootBundle.loadString(_config.labelsAsset);
    final labels = (jsonDecode(raw) as List).cast<String>();

    _sessionOptions = options;
    _session = session;
    _labels = List.unmodifiable(labels);
    lastModelSizeBytes = bytes.length;
    loadWatch.stop();
    lastModelLoadTime = loadWatch.elapsed;
  }

  /// Benchmark inference only. Image decoding and preprocessing are excluded
  /// from timed runs so each model is measured on the same prepared input.
  Future<InferenceBenchmarkStats> benchmarkInference(
    Uint8List imageBytes, {
    int warmupRuns = 20,
    int timedRuns = 200,
  }) async {
    if (!isReady) await loadModel();
    if (timedRuns < 1) {
      throw ArgumentError.value(timedRuns, 'timedRuns', 'Must be at least 1');
    }

    final cfg = _config;
    final pixels = await compute(
      preprocessImageBytes,
      PreprocessArgs(
        bytes: imageBytes,
        size: cfg.inputSize,
        mean: cfg.mean,
        std: cfg.std,
      ),
    );

    final input = OrtValueTensor.createTensorWithDataList(
      pixels,
      [1, 3, cfg.inputSize, cfg.inputSize],
    );
    final runOptions = OrtRunOptions();
    final durationsMs = <double>[];

    Future<void> runOnce({required bool record}) async {
      List<OrtValue?>? outputs;
      final watch = Stopwatch()..start();
      try {
        outputs = await _session!.runAsync(runOptions, {cfg.inputName: input});
        watch.stop();
        if (outputs == null || outputs.isEmpty || outputs.first == null) {
          throw StateError('Model ${cfg.id} returned no output tensor.');
        }
        if (record) {
          durationsMs.add(watch.elapsedMicroseconds / 1000.0);
        }
      } finally {
        outputs?.forEach((value) => value?.release());
      }
    }

    try {
      for (var i = 0; i < warmupRuns; i++) {
        await runOnce(record: false);
      }
      for (var i = 0; i < timedRuns; i++) {
        await runOnce(record: true);
      }
    } finally {
      input.release();
      runOptions.release();
    }

    durationsMs.sort();
    final mean = durationsMs.reduce((a, b) => a + b) / durationsMs.length;
    final middle = durationsMs.length ~/ 2;
    final median = durationsMs.length.isOdd
        ? durationsMs[middle]
        : (durationsMs[middle - 1] + durationsMs[middle]) / 2.0;
    final p95Index = ((0.95 * durationsMs.length).ceil() - 1)
        .clamp(0, durationsMs.length - 1);

    return InferenceBenchmarkStats(
      meanMs: mean,
      medianMs: median,
      p95Ms: durationsMs[p95Index],
      runs: durationsMs.length,
    );
  }

  /// Releases this model session without shutting down the shared OrtEnv.
  void disposeSessionOnly() {
    _releaseSession();
  }

  Future<FoodPrediction> classify(File imageFile) async {
    if (!isReady) await loadModel();
    final cfg = _config;

    final bytes = await imageFile.readAsBytes();
    final pixels = await compute(
      preprocessImageBytes,
      PreprocessArgs(
        bytes: bytes,
        size: cfg.inputSize,
        mean: cfg.mean,
        std: cfg.std,
      ),
    );

    final input = OrtValueTensor.createTensorWithDataList(
      pixels,
      [1, 3, cfg.inputSize, cfg.inputSize],
    );
    final runOptions = OrtRunOptions();
    List<OrtValue?>? outputs;

    try {
      final sw = Stopwatch()..start();
      outputs = await _session!.runAsync(runOptions, {cfg.inputName: input});
      sw.stop();
      lastInferenceTime = sw.elapsed;

      final raw = (outputs![0]!.value as List).first as List;
      final logits = raw.map((e) => (e as num).toDouble()).toList();

      if (logits.length != _labels.length) {
        throw StateError(
          'Model ${cfg.id} mengeluarkan ${logits.length} kelas, '
              'tapi labels berisi ${_labels.length}.',
        );
      }

      final probs = _softmax(logits);
      var best = 0;
      for (var i = 1; i < probs.length; i++) {
        if (probs[i] > probs[best]) best = i;
      }

      return FoodPrediction(
        image: imageFile,
        label: _labels[best],
        confidence: probs[best].clamp(0.0, 1.0).toDouble(),
      );
    } finally {
      input.release();
      runOptions.release();
      outputs?.forEach((e) => e?.release());
    }
  }

  List<double> _softmax(List<double> logits) {
    final m = logits.reduce(math.max);
    final exps = logits.map((l) => math.exp(l - m)).toList();
    final sum = exps.reduce((a, b) => a + b);
    return exps.map((e) => e / sum).toList();
  }

  void _releaseSession() {
    _session?.release();
    _sessionOptions?.release();
    _session = null;
    _sessionOptions = null;
  }

  void dispose() {
    _releaseSession();
    OrtEnv.instance.release();
  }
}

/// Summary of measured inference latency in milliseconds.
class InferenceBenchmarkStats {
  final double meanMs;
  final double medianMs;
  final double p95Ms;
  final int runs;

  const InferenceBenchmarkStats({
    required this.meanMs,
    required this.medianMs,
    required this.p95Ms,
    required this.runs,
  });
}
