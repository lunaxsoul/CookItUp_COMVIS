import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Input size of the MobileNetV4 ONNX model: [1, 3, 256, 256].
const int kModelInputSize = 256;

const List<double> _mean = [0.485, 0.456, 0.406];
const List<double> _std = [0.229, 0.224, 0.225];

/// Top-level function so it can run in a background isolate via `compute`.
///
/// Returns a Float32List in NCHW layout (R plane, G plane, B plane),
/// values normalized with (pixel / 255 - mean) / std.
Float32List preprocessImageBytes(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    throw const FormatException('Gambar tidak bisa dibaca.');
  }

  final oriented = img.bakeOrientation(decoded);

  final side = math.min(oriented.width, oriented.height);
  final square = img.copyCrop(
    oriented,
    x: (oriented.width - side) ~/ 2,
    y: (oriented.height - side) ~/ 2,
    width: side,
    height: side,
  );

  final resized = img.copyResize(
    square,
    width: kModelInputSize,
    height: kModelInputSize,
    interpolation: img.Interpolation.linear,
  );

  const plane = kModelInputSize * kModelInputSize;
  final data = Float32List(3 * plane);

  for (var y = 0; y < kModelInputSize; y++) {
    for (var x = 0; x < kModelInputSize; x++) {
      final p = resized.getPixel(x, y);
      final i = y * kModelInputSize + x;
      data[i] = (p.r / 255.0 - _mean[0]) / _std[0];
      data[plane + i] = (p.g / 255.0 - _mean[1]) / _std[1];
      data[2 * plane + i] = (p.b / 255.0 - _mean[2]) / _std[2];
    }
  }
  return data;
}