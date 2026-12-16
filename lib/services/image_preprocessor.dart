import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

class PreprocessArgs {
  final Uint8List bytes;
  final int size;
  final List<double> mean;
  final List<double> std;

  const PreprocessArgs({
    required this.bytes,
    required this.size,
    required this.mean,
    required this.std,
  });
}

/// Top-level function
/// Output: Float32List NCHW (plane R, G, B), (piksel / 255 - mean) / std.
Float32List preprocessImageBytes(PreprocessArgs a) {
  final decoded = img.decodeImage(a.bytes);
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
    width: a.size,
    height: a.size,
    interpolation: img.Interpolation.linear,
  );

  final plane = a.size * a.size;
  final data = Float32List(3 * plane);

  for (var y = 0; y < a.size; y++) {
    for (var x = 0; x < a.size; x++) {
      final p = resized.getPixel(x, y);
      final i = y * a.size + x;
      data[i] = (p.r / 255.0 - a.mean[0]) / a.std[0];
      data[plane + i] = (p.g / 255.0 - a.mean[1]) / a.std[1];
      data[2 * plane + i] = (p.b / 255.0 - a.mean[2]) / a.std[2];
    }
  }
  return data;
}