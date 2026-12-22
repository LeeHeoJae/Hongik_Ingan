import 'package:shared_preferences/shared_preferences.dart';

/// Stores per-user preferences for reading room seat expiry reminders and
/// manually dismissed assignments.
class SeatAssignmentStore {
  static const _reminderPrefix = 'seat_expiry_reminder_enabled_';
  static const _dismissedPrefix = 'seat_assignment_dismissed_key_';

  String _reminderKey(String userId) =>
      '$_reminderPrefix${userId.toUpperCase()}';
  String _dismissedKey(String userId) =>
      '$_dismissedPrefix${userId.toUpperCase()}';

  Future<bool> isReminderEnabled(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_reminderKey(userId)) ?? false;
  }

  Future<void> setReminderEnabled(String userId, bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_reminderKey(userId), enabled);
  }

  Future<String?> readDismissedAssignmentKey(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_dismissedKey(userId));
  }

  Future<void> saveDismissedAssignmentKey(String userId, String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_dismissedKey(userId), key);
  }

  Future<void> clearDismissedAssignmentKey(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_dismissedKey(userId));
  }
}
