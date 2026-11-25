import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/food_prediction.dart';
import '../models/history_record.dart';

class HistoryService {
  static const String _storageKey = 'food_scan_history';
  static const int _maxHistoryItems = 50;

  final SharedPreferencesAsync _preferences = SharedPreferencesAsync();

  Future<List<HistoryRecord>> getHistory() async {
    final raw = await _preferences.getString(_storageKey);

    if (raw == null || raw.isEmpty) {
      return const [];
    }

    try {
      final decoded = jsonDecode(raw);

      if (decoded is! List) {
        return const [];
      }

      final records = <HistoryRecord>[];

      for (final item in decoded) {
        if (item is! Map) continue;

        try {
          final record = HistoryRecord.fromJson(
            Map<String, dynamic>.from(item),
          );

          if (record.isImageAvailable) {
            records.add(record);
          }
        } catch (_) {
          // Ignore one corrupted history item and keep the others.
        }
      }

      records.sort(
        (a, b) => b.createdAt.compareTo(a.createdAt),
      );

      return records;
    } catch (_) {
      return const [];
    }
  }

  Future<HistoryRecord> add(FoodPrediction prediction) async {
    final records = await getHistory();
    final savedImagePath = await _copyImageToHistoryFolder(
      prediction.image,
    );

    final newRecord = HistoryRecord(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      imagePath: savedImagePath,
      label: prediction.label,
      confidence: prediction.confidence,
      createdAt: DateTime.now(),
    );

    final updated = <HistoryRecord>[newRecord, ...records];

    final removed = updated.length > _maxHistoryItems
        ? updated.sublist(_maxHistoryItems)
        : <HistoryRecord>[];

    final kept = updated.length > _maxHistoryItems
        ? updated.sublist(0, _maxHistoryItems)
        : updated;

    await _saveHistory(kept);

    for (final oldRecord in removed) {
      await _deleteImage(oldRecord.imagePath);
    }

    return newRecord;
  }

  Future<void> delete(String id) async {
    final records = await getHistory();

    HistoryRecord? target;
    for (final record in records) {
      if (record.id == id) {
        target = record;
        break;
      }
    }

    if (target == null) return;

    final updated = records.where((record) => record.id != id).toList();
    await _saveHistory(updated);
    await _deleteImage(target.imagePath);
  }

  Future<void> clear() async {
    final records = await getHistory();
    await _preferences.remove(_storageKey);

    for (final record in records) {
      await _deleteImage(record.imagePath);
    }
  }

  Future<String> _copyImageToHistoryFolder(File image) async {
    if (!await image.exists()) {
      throw Exception('Scan image no longer exists.');
    }

    final appDirectory = await getApplicationDocumentsDirectory();
    final historyDirectory = Directory(
      '${appDirectory.path}/history_images',
    );

    if (!await historyDirectory.exists()) {
      await historyDirectory.create(recursive: true);
    }

    final extension = _extensionOf(image.path);
    final filename =
        'scan_${DateTime.now().microsecondsSinceEpoch}$extension';
    final destination = File('${historyDirectory.path}/$filename');

    await image.copy(destination.path);

    return destination.path;
  }

  Future<void> _saveHistory(List<HistoryRecord> records) async {
    final encoded = jsonEncode(
      records.map((record) => record.toJson()).toList(),
    );

    await _preferences.setString(_storageKey, encoded);
  }

  Future<void> _deleteImage(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // History metadata should still be cleared even if an image
      // cannot be deleted.
    }
  }

  String _extensionOf(String path) {
    final dotIndex = path.lastIndexOf('.');

    if (dotIndex == -1) {
      return '.jpg';
    }

    return path.substring(dotIndex).toLowerCase();
  }
}
