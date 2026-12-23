import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../services/classifier_service.dart';
import '../services/model_config.dart';

class BenchmarkScreen extends StatefulWidget {
  const BenchmarkScreen({super.key, required this.classifier});

  final ClassifierService classifier;

  @override
  State<BenchmarkScreen> createState() => _BenchmarkScreenState();
}

class _BenchmarkScreenState extends State<BenchmarkScreen> {
  static const _device = 'Samsung Galaxy A71';
  static const _os = 'Android 12';
  static const _runtime = 'ONNX Runtime 1.4.1';
  static const _warmups = 20;
  static const _runs = 200;

  final _picker = ImagePicker();
  XFile? _sampleImage;
  bool _running = false;
  String? _status;
  final Map<String, Map<String, dynamic>> _results = {};

  Future<void> _chooseImage() async {
    final picked = await _picker.pickImage(source: ImageSource.gallery);
    if (picked == null || !mounted) return;
    setState(() {
      _sampleImage = picked;
      _results.clear();
      _status = null;
    });
  }

  Future<void> _runAll() async {
    final sample = _sampleImage;
    if (sample == null || _running) return;

    setState(() {
      _running = true;
      _results.clear();
      _status = 'Preparing benchmark...';
    });

    final classifier = widget.classifier;
    final originalConfig = classifier.config;
    try {
      final imageBytes = await sample.readAsBytes();
      for (final config in kModelConfigs) {
        if (!mounted) break;
        setState(() => _status = 'Testing ${config.id}...');

        try {
          await classifier.reloadModel(config);
          final loadMs = classifier.lastModelLoadTime.inMicroseconds / 1000.0;
          final sizeMb = classifier.lastModelSizeBytes / (1024 * 1024);
          final stats = await classifier.benchmarkInference(
            imageBytes,
            warmupRuns: _warmups,
            timedRuns: _runs,
          );

          if (!mounted) break;
          setState(() {
            _results[config.id] = {
              'load_ms': loadMs,
              'size_mb': sizeMb,
              'mean_ms': stats.meanMs,
              'median_ms': stats.medianMs,
              'p95_ms': stats.p95Ms,
              'runs': stats.runs,
              'status': 'Completed',
            };
          });
        } catch (error) {
          if (!mounted) break;
          setState(() {
            _results[config.id] = {
              'status': 'Failed: $error',
            };
          });
        }
      }
      if (mounted) setState(() => _status = 'Benchmark finished.');
    } catch (error) {
      if (mounted) setState(() => _status = 'Benchmark error: $error');
    } finally {
      // Restore the app's original model so normal food scanning still works.
      try {
        await classifier.reloadModel(originalConfig);
      } catch (restoreError) {
        if (mounted) setState(() => _status = 'Benchmark ended, but restoring the app model failed: $restoreError');
      }
      if (mounted) setState(() => _running = false);
    }
  }

  String _csv() {
    final rows = <List<String>>[
      ['Device', _device],
      ['OS', _os],
      ['Runtime', _runtime],
      ['Warm-up runs', '$_warmups'],
      ['Timed runs', '$_runs'],
      [],
      ['Model', 'Status', 'Load time (ms)', 'File size (MB)', 'Mean (ms)', 'Median (ms)', 'P95 (ms)'],
    ];
    for (final config in kModelConfigs) {
      final r = _results[config.id];
      rows.add([
        config.id,
        '${r?['status'] ?? 'Not tested'}',
        '${r?['load_ms'] ?? ''}',
        '${r?['size_mb'] ?? ''}',
        '${r?['mean_ms'] ?? ''}',
        '${r?['median_ms'] ?? ''}',
        '${r?['p95_ms'] ?? ''}',
      ]);
    }
    return rows.map((row) => row.map((v) => '"${v.replaceAll('"', '""')}"').join(',')).join('\n');
  }

  Future<void> _copyCsv() async {
    await Clipboard.setData(ClipboardData(text: _csv()));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Benchmark CSV copied to clipboard.')),
    );
  }

  String _fmt(dynamic value) => value is num ? value.toStringAsFixed(2) : '—';

  @override
  Widget build(BuildContext context) {
    final completed = _results.values.where((r) => r['status'] == 'Completed').length;
    return Scaffold(
      appBar: AppBar(title: const Text('Model Benchmark')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            _infoCard(),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Test image', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                    const SizedBox(height: 6),
                    Text(
                      _sampleImage?.name ?? 'Choose one image to use as the same input for all four models.',
                      style: const TextStyle(color: Colors.black54),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _running ? null : _chooseImage,
                      icon: const Icon(Icons.image_outlined),
                      label: const Text('Choose test image'),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: (_running || _sampleImage == null) ? null : _runAll,
                        icon: _running
                            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.play_arrow_rounded),
                        label: Text(_running ? 'Benchmark running...' : 'Run all 4 models'),
                      ),
                    ),
                    if (_status != null) ...[
                      const SizedBox(height: 12),
                      Text(_status!, style: const TextStyle(color: Color(0xFF285F53))),
                    ],
                    if (_running) ...[
                      const SizedBox(height: 8),
                      LinearProgressIndicator(value: _results.length / kModelConfigs.length),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Results', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                Text('$completed/${kModelConfigs.length} completed', style: const TextStyle(color: Colors.black54)),
              ],
            ),
            const SizedBox(height: 10),
            for (final config in kModelConfigs) _resultCard(config.id, _results[config.id]),
            if (_results.isNotEmpty) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _running ? null : _copyCsv,
                icon: const Icon(Icons.copy_rounded),
                label: const Text('Copy results as CSV'),
              ),
              const SizedBox(height: 8),
              const Text(
                'Latency measures ONNX inference only. Image decoding and preprocessing are excluded. Accuracy and macro-F1 must be evaluated separately using a labeled test dataset.',
                style: TextStyle(fontSize: 12, color: Colors.black54),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _infoCard() {
    return Card(
      color: const Color(0xFFEAF0E7),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: const [
            Text('Benchmark device', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            SizedBox(height: 10),
            _InfoLine(label: 'Device', value: _device),
            _InfoLine(label: 'Operating system', value: _os),
            _InfoLine(label: 'Runtime', value: _runtime),
            _InfoLine(label: 'Warm-up / timed', value: '20 / 200 runs per model'),
          ],
        ),
      ),
    );
  }

  Widget _resultCard(String name, Map<String, dynamic>? result) {
    final ok = result?['status'] == 'Completed';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(name, style: const TextStyle(fontWeight: FontWeight.w800)),
                Text(
                  '${result?['status'] ?? 'Not tested'}',
                  style: TextStyle(fontSize: 11, color: ok ? Colors.green.shade700 : Colors.black54),
                ),
              ],
            ),
            if (ok) ...[
              const Divider(height: 18),
              _MetricLine(label: 'Model load', value: '${_fmt(result!['load_ms'])} ms'),
              _MetricLine(label: 'File size', value: '${_fmt(result['size_mb'])} MB'),
              _MetricLine(label: 'Mean latency', value: '${_fmt(result['mean_ms'])} ms'),
              _MetricLine(label: 'Median latency', value: '${_fmt(result['median_ms'])} ms'),
              _MetricLine(label: 'P95 latency', value: '${_fmt(result['p95_ms'])} ms'),
            ] else if (result != null) ...[
              const SizedBox(height: 6),
              Text('${result['status']}', style: const TextStyle(fontSize: 12, color: Colors.red)),
            ],
          ],
        ),
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(label), Text(value, style: const TextStyle(fontWeight: FontWeight.w600))]),
  );
}

class _MetricLine extends StatelessWidget {
  const _MetricLine({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(label, style: const TextStyle(color: Colors.black54)), Text(value, style: const TextStyle(fontWeight: FontWeight.w600))]),
  );
}
