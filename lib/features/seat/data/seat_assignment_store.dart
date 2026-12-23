import 'package:shared_preferences/shared_preferences.dart';

/// Stores per-user preferences for reading room seat assignment consent,
/// expiry reminders, and manually dismissed assignments.
class SeatAssignmentStore {
  static const _noticePrefix = 'seat_assignment_notice_accepted_';
  static const _reminderPrefix = 'seat_expiry_reminder_enabled_';
  static const _dismissedPrefix = 'seat_assignment_dismissed_key_';

  String _noticeKey(String userId) => '$_noticePrefix${userId.toUpperCase()}';
  String _reminderKey(String userId) =>
      '$_reminderPrefix${userId.toUpperCase()}';
  String _dismissedKey(String userId) =>
      '$_dismissedPrefix${userId.toUpperCase()}';

  Future<bool> hasAcceptedNotice(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_noticeKey(userId)) ?? false;
  }

  Future<void> acceptNotice(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_noticeKey(userId), true);
  }

  Future<void> clearNotice(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_noticeKey(userId));
  }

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
