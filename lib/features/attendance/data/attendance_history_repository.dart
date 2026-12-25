import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:hongik_ingan/features/attendance/domain/attendance_request_record.dart';

class AttendanceHistoryRepository {
  static const maxRecords = 20;

  Future<void> _writes = Future.value();

  String _key(String userId) =>
      'attendance_history_v1:${Uri.encodeComponent(userId.toUpperCase())}';

  /// 예전 버전이 소문자로 입력한 학번을 그대로 쓴 키.
  String _legacyKey(String userId) =>
      'attendance_history_v1:${Uri.encodeComponent(userId.toLowerCase())}';

  Future<List<AttendanceRequestRecord>> load(String userId) async {
    await _writes;
    return _read(await SharedPreferences.getInstance(), userId);
  }

  List<AttendanceRequestRecord> _read(SharedPreferences prefs, String userId) {
    final records = [
      for (final key in {_key(userId), _legacyKey(userId)})
        ..._decode(prefs.getString(key)),
    ]..sort((a, b) => b.requestedAt.compareTo(a.requestedAt));
    return records.take(maxRecords).toList();
  }

  List<AttendanceRequestRecord> _decode(String? encoded) {
    if (encoded == null) return [];
    final Object? decoded;
    try {
      decoded = jsonDecode(encoded);
    } on FormatException {
      return [];
    }
    if (decoded is! List) return [];
    final records = <AttendanceRequestRecord>[];
    for (final row in decoded) {
      if (row is! Map) continue;
      try {
        records.add(
          AttendanceRequestRecord.fromJson(Map<String, dynamic>.from(row)),
        );
      } on Object {
        continue;
      }
    }
    return records;
  }

  Future<void> save(String userId, AttendanceRequestRecord record) {
    // Serialize writes so the initial request cannot overwrite its final result.
    final write = _writes.then((_) async {
      final prefs = await SharedPreferences.getInstance();
      final records = _read(prefs, userId)
        ..removeWhere((previous) => previous.id == record.id)
        ..insert(0, record);
      records.sort((a, b) => b.requestedAt.compareTo(a.requestedAt));
      final saved = await prefs.setString(
        _key(userId),
        jsonEncode(
          records.take(maxRecords).map((row) => row.toJson()).toList(),
        ),
      );
      if (!saved) throw StateError('Attendance history could not be saved.');
      if (_legacyKey(userId) != _key(userId)) {
        await prefs.remove(_legacyKey(userId));
      }
    });
    // A failed write must not prevent the next request from being saved.
    _writes = write.catchError((Object _) {});
    return write;
  }
}
