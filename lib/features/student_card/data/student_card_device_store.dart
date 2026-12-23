import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

class StudentCardDeviceStore {
  StudentCardDeviceStore({
    FlutterSecureStorage? secureStorage,
    Future<SharedPreferences> Function()? loadPreferences,
  }) : _secureStorage = secureStorage ?? const FlutterSecureStorage(),
       _loadPreferences = loadPreferences ?? SharedPreferences.getInstance;

  static const _deviceUuidKey = 'heyoung_device_uuid';
  static const _noticePrefix = 'student_card_notice_accepted:';

  final FlutterSecureStorage _secureStorage;
  final Future<SharedPreferences> Function() _loadPreferences;

  Future<String> readOrCreateDeviceUuid() async {
    final existing = await _secureStorage.read(key: _deviceUuidKey);
    if (existing != null && existing.isNotEmpty) {
      return existing;
    }
    final generated = _generateUuidV4();
    await _secureStorage.write(key: _deviceUuidKey, value: generated);
    return generated;
  }

  Future<bool> hasAcceptedNotice(String userId) async {
    final prefs = await _loadPreferences();
    return prefs.getBool('$_noticePrefix${userId.toUpperCase()}') ?? false;
  }

  Future<void> acceptNotice(String userId) async {
    final prefs = await _loadPreferences();
    await prefs.setBool('$_noticePrefix${userId.toUpperCase()}', true);
  }

  Future<void> clearNotice(String userId) async {
    final prefs = await _loadPreferences();
    await prefs.remove('$_noticePrefix${userId.toUpperCase()}');
  }

  static String _generateUuidV4() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-'
        '${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-'
        '${hex.substring(16, 20)}-'
        '${hex.substring(20, 32)}';
  }
}
