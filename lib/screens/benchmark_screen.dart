// Layar benchmark model (ditaruh di lib/screens/benchmark_screen.dart).
// Dibuka dari dalam app, mis. lewat Navigator.push(... const BenchmarkScreen()).
// Jalankan app dengan --release atau --profile di HP fisik.

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart' show kProfileMode, kReleaseMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:onnxruntime/onnxruntime.dart';

import '../services/model_config.dart';

// ---- Protokol benchmark (samakan dengan yang ditulis di laporan) ----
const int kWarmupRuns = 20;
const int kTimedRuns = 200;
const int kCooldownSeconds = 60; // jeda antar model agar HP tidak thermal throttling
const int kIntraOpThreads = 0; // 0 = default ONNX Runtime (semua core)

class BenchResult {
  BenchResult({
    required this.round,
    required this.model,
    this.sizeMiB = 0,
    this.loadMs = 0,
    this.mean = 0,
    this.median = 0,
    this.p95 = 0,
    this.std = 0,
    this.min = 0,
    this.max = 0,
    this.numClasses = 0,
    this.error,
  });

  final int round;
  final String model;
  final double sizeMiB;
  final double loadMs;
  final double mean, median, p95, std, min, max;
  final int numClasses;
  final String? error;

  static const csvHeader =
      'round,model,file_size_mib,load_ms,mean_ms,median_ms,p95_ms,std_ms,min_ms,max_ms,num_classes,error';

  String _f(double v) => v.toStringAsFixed(2);

  String toCsv() => [
    round,
    model,
    _f(sizeMiB),
    _f(loadMs),
    _f(mean),
    _f(median),
    _f(p95),
    _f(std),
    _f(min),
    _f(max),
    numClasses,
    (error ?? '').replaceAll(RegExp(r'[,\n\r]'), ' '),
  ].join(',');
}

/// Mengukur satu model: waktu load, lalu [kWarmupRuns] warm-up dan
/// [kTimedRuns] run terukur (batch size 1, input acak dengan seed tetap).
/// Yang diukur: durasi `session.runAsync` (inferensi saja, tanpa
/// preprocessing gambar), sama seperti yang dipakai di app.
Future<BenchResult> benchmarkModel(
    ModelConfig c,
    int round,
    void Function(String) onStatus,
    ) async {
  OrtEnv.instance.init();
  OrtSession? session;
  OrtSessionOptions? options;
  OrtValueTensor? input;
  OrtRunOptions? runOptions;

  try {
    onStatus('${c.id}: memuat model...');
    final loadSw = Stopwatch()..start();
    final data = await rootBundle.load(c.asset);
    final bytes = data.buffer.asUint8List();
    options = OrtSessionOptions();
    if (kIntraOpThreads > 0) options.setIntraOpNumThreads(kIntraOpThreads);
    session = OrtSession.fromBuffer(bytes, options);
    loadSw.stop();
    final sizeMiB = bytes.lengthInBytes / (1024 * 1024);

    final rnd = math.Random(42);
    final n = 3 * c.inputSize * c.inputSize;
    final pixels = Float32List(n);
    for (var i = 0; i < n; i++) {
      pixels[i] = rnd.nextDouble() * 2 - 1;
    }
    input = OrtValueTensor.createTensorWithDataList(
      pixels,
      [1, 3, c.inputSize, c.inputSize],
    );
    runOptions = OrtRunOptions();

    var numClasses = 0;
    Future<double> runOnce() async {
      final sw = Stopwatch()..start();
      final outs = await session!.runAsync(runOptions!, {c.inputName: input!});
      sw.stop();
      if (numClasses == 0 && outs != null && outs[0] != null) {
        numClasses = ((outs[0]!.value as List).first as List).length;
      }
      outs?.forEach((e) => e?.release());
      return sw.elapsedMicroseconds / 1000.0;
    }

    for (var i = 0; i < kWarmupRuns; i++) {
      await runOnce();
      if ((i + 1) % 10 == 0) {
        onStatus('${c.id}: warm-up ${i + 1}/$kWarmupRuns');
      }
    }

    final times = <double>[];
    for (var i = 0; i < kTimedRuns; i++) {
      times.add(await runOnce());
      if ((i + 1) % 25 == 0) {
        onStatus('${c.id}: run ${i + 1}/$kTimedRuns');
      }
    }

    final sorted = [...times]..sort();
    final mean = times.reduce((a, b) => a + b) / times.length;
    final median = sorted.length.isOdd
        ? sorted[sorted.length ~/ 2]
        : (sorted[sorted.length ~/ 2 - 1] + sorted[sorted.length ~/ 2]) / 2;
    // P95 metode nearest-rank: elemen ke-ceil(0.95 * n).
    final p95 = sorted[(0.95 * sorted.length).ceil() - 1];
    final variance =
        times.map((t) => (t - mean) * (t - mean)).reduce((a, b) => a + b) /
            (times.length - 1);

    return BenchResult(
      round: round,
      model: c.id,
      sizeMiB: sizeMiB,
      loadMs: loadSw.elapsedMicroseconds / 1000.0,
      mean: mean,
      median: median,
      p95: p95,
      std: math.sqrt(variance),
      min: sorted.first,
      max: sorted.last,
      numClasses: numClasses,
    );
  } finally {
    input?.release();
    runOptions?.release();
    session?.release();
    options?.release();
  }
}

class BenchmarkScreen extends StatefulWidget {
  const BenchmarkScreen({super.key});

  @override
  State<BenchmarkScreen> createState() => _BenchmarkScreenState();
}

class _BenchmarkScreenState extends State<BenchmarkScreen> {
  final _results = <BenchResult>[];
  String _device = 'Membaca info perangkat...';
  String _status = 'Siap.';
  bool _running = false;
  int _round = 0;

  String get _mode =>
      kReleaseMode ? 'release' : (kProfileMode ? 'profile' : 'debug');

  @override
  void initState() {
    super.initState();
    _loadDevice();
  }

  Future<void> _loadDevice() async {
    final plugin = DeviceInfoPlugin();
    String info;
    try {
      if (Platform.isAndroid) {
        final a = await plugin.androidInfo;
        info = '${a.manufacturer} ${a.model} | Android ${a.version.release} '
            '(SDK ${a.version.sdkInt}) | ${a.supportedAbis.first} | ${a.hardware}'
            '${a.isPhysicalDevice ? '' : ' | EMULATOR'}';
      } else if (Platform.isIOS) {
        final i = await plugin.iosInfo;
        info = '${i.name} | ${i.utsname.machine} | iOS ${i.systemVersion}'
            '${i.isPhysicalDevice ? '' : ' | EMULATOR'}';
      } else {
        info = Platform.operatingSystemVersion;
      }
    } catch (e) {
      info = 'Info perangkat gagal dibaca: $e';
    }
    if (mounted) setState(() => _device = info);
  }

  void _setStatus(String s) {
    if (mounted) setState(() => _status = s);
  }

  Future<void> _runAll() async {
    if (_running) return;
    setState(() {
      _running = true;
      _round++;
    });

    for (var i = 0; i < kModelConfigs.length; i++) {
      final c = kModelConfigs[i];
      BenchResult r;
      try {
        r = await benchmarkModel(c, _round, _setStatus);
      } catch (e) {
        r = BenchResult(round: _round, model: c.id, error: e.toString());
      }
      if (!mounted) return;
      setState(() => _results.add(r));

      if (i < kModelConfigs.length - 1) {
        for (var s = kCooldownSeconds; s > 0; s--) {
          _setStatus('Cooldown $s dtk sebelum model berikutnya...');
          await Future<void>.delayed(const Duration(seconds: 1));
        }
      }
    }
    _setStatus('Selesai (ronde $_round). Tekan Salin hasil.');
    if (mounted) setState(() => _running = false);
  }

  Future<void> _copy() async {
    final text = StringBuffer()
      ..writeln('# device: $_device')
      ..writeln('# build mode: $_mode')
      ..writeln('# warmup: $kWarmupRuns, timed: $kTimedRuns, batch: 1, '
          'intra-op threads: ${kIntraOpThreads == 0 ? "default" : kIntraOpThreads}')
      ..writeln(BenchResult.csvHeader);
    for (final r in _results) {
      text.writeln(r.toCsv());
    }
    await Clipboard.setData(ClipboardData(text: text.toString()));
    _setStatus('Hasil disalin ke clipboard (format CSV).');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Model Benchmark')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_device, style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 4),
              Text(
                'Mode: $_mode | $kWarmupRuns warm-up + $kTimedRuns run | batch 1',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (_device.contains('EMULATOR'))
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'EMULATOR: latensi mengikuti CPU komputer, bukan HP. '
                        'Valid untuk cek kompatibilitas saja, jangan digabung '
                        'dengan angka HP fisik.',
                    style: TextStyle(color: Colors.orange),
                  ),
                ),
              if (_mode == 'debug')
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'PERINGATAN: mode debug tidak valid untuk benchmark. '
                        'Jalankan dengan --profile atau --release di HP fisik.',
                    style: TextStyle(color: Colors.red),
                  ),
                ),
              const SizedBox(height: 12),
              Row(
                children: [
                  FilledButton(
                    onPressed: _running ? null : _runAll,
                    child: Text(_running ? 'Berjalan...' : 'Jalankan semua model'),
                  ),
                  const SizedBox(width: 12),
                  OutlinedButton(
                    onPressed: _results.isEmpty ? null : _copy,
                    child: const Text('Salin hasil'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(_status),
              const SizedBox(height: 12),
              Expanded(
                child: SingleChildScrollView(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      columnSpacing: 14,
                      columns: const [
                        DataColumn(label: Text('Rd')),
                        DataColumn(label: Text('Model')),
                        DataColumn(label: Text('MiB')),
                        DataColumn(label: Text('Load ms')),
                        DataColumn(label: Text('Mean')),
                        DataColumn(label: Text('Median')),
                        DataColumn(label: Text('P95')),
                        DataColumn(label: Text('Kelas')),
                      ],
                      rows: [
                        for (final r in _results)
                          DataRow(cells: [
                            DataCell(Text('${r.round}')),
                            DataCell(Text(r.model)),
                            DataCell(Text(r.error != null
                                ? 'ERR'
                                : r.sizeMiB.toStringAsFixed(1))),
                            DataCell(Text(r.loadMs.toStringAsFixed(0))),
                            DataCell(Text(r.mean.toStringAsFixed(1))),
                            DataCell(Text(r.median.toStringAsFixed(1))),
                            DataCell(Text(r.p95.toStringAsFixed(1))),
                            DataCell(Text('${r.numClasses}')),
                          ]),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
