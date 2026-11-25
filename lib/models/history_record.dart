import 'dart:convert';
import 'dart:io';

import 'food_prediction.dart';

class HistoryRecord {
  const HistoryRecord({
    required this.id,
    required this.imagePath,
    required this.label,
    required this.confidence,
    required this.createdAt,
  });

  final String id;
  final String imagePath;
  final String label;
  final double confidence;
  final DateTime createdAt;

  factory HistoryRecord.fromPrediction(FoodPrediction prediction) {
    return HistoryRecord(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      imagePath: prediction.image.path,
      label: prediction.label,
      confidence: prediction.confidence,
      createdAt: DateTime.now(),
    );
  }

  factory HistoryRecord.fromJson(Map<String, dynamic> json) {
    return HistoryRecord(
      id: json['id'] as String,
      imagePath: json['imagePath'] as String,
      label: json['label'] as String,
      confidence: (json['confidence'] as num).toDouble(),
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        json['createdAt'] as int,
      ),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'imagePath': imagePath,
      'label': label,
      'confidence': confidence,
      'createdAt': createdAt.millisecondsSinceEpoch,
    };
  }

  FoodPrediction toPrediction() {
    return FoodPrediction(
      image: File(imagePath),
      label: label,
      confidence: confidence,
    );
  }

  bool get isImageAvailable => File(imagePath).existsSync();

  String get prettyName {
    final cleaned = label
        .replaceAll('_', ' ')
        .replaceAll('-', ' ')
        .trim();

    if (cleaned.isEmpty) return 'Unknown Food';

    return cleaned
        .split(' ')
        .where((word) => word.isNotEmpty)
        .map(
          (word) => word.length == 1
              ? word.toUpperCase()
              : '${word[0].toUpperCase()}${word.substring(1).toLowerCase()}',
        )
        .join(' ');
  }

  String toJsonString() => jsonEncode(toJson());
}
