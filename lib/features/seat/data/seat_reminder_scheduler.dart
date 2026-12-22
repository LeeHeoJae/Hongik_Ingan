import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../domain/seat_assignment.dart';

/// Converts a KST wall-clock [DateTime] into the UTC epoch milliseconds
/// [leadTime] before expiry.
int computeReminderTriggerEpochMillis(
  DateTime checkOutKst, {
  Duration leadTime = const Duration(minutes: 30),
}) {
  final checkOutUtc = DateTime.utc(
    checkOutKst.year,
    checkOutKst.month,
    checkOutKst.day,
    checkOutKst.hour,
    checkOutKst.minute,
    checkOutKst.second,
  ).subtract(const Duration(hours: 9));
  return checkOutUtc.subtract(leadTime).millisecondsSinceEpoch;
}

class SeatReminderScheduler {
  const SeatReminderScheduler();

  static const _channel = MethodChannel('hongik_ingan/seat_reminder');

  bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<bool> hasPermission() async {
    if (!isSupported) return false;
    try {
      final result = await _channel.invokeMethod<bool>(
        'hasNotificationPermission',
      );
      return result ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> requestPermission() async {
    if (!isSupported) return false;
    try {
      final result = await _channel.invokeMethod<bool>(
        'requestNotificationPermission',
      );
      return result ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> scheduleBeforeExpiry(
    SeatAssignmentRecord record, {
    Duration leadTime = const Duration(minutes: 30),
    int? triggerAtMillisOverride,
  }) async {
    if (!isSupported) return false;
    final triggerAtMillis =
        triggerAtMillisOverride ??
        computeReminderTriggerEpochMillis(
          record.checkOutAt,
          leadTime: leadTime,
        );
    final checkOutTimeText =
        '${record.checkOutAt.hour.toString().padLeft(2, '0')}:'
        '${record.checkOutAt.minute.toString().padLeft(2, '0')}';

    try {
      final scheduled = await _channel.invokeMethod<bool>('scheduleReminder', {
        'triggerAtMillis': triggerAtMillis,
        'checkOutTimeText': checkOutTimeText,
        'roomName': record.roomName,
        'seatNumber': record.seatNumber,
        'serverUrl': record.serverUrl,
        'roomNo': record.roomNo,
        'assignmentKey': record.assignmentKey,
      });
      return scheduled ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> cancel() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('cancelReminder');
    } on PlatformException {
      // Ignore cancel errors on unsupported devices.
    } on MissingPluginException {
      // Ignore in widget tests / non-Android runtimes.
    }
  }

  Future<bool> consumePendingOpenMySeat() async {
    if (!isSupported) return false;
    try {
      final result = await _channel.invokeMethod<bool>(
        'consumePendingOpenMySeat',
      );
      return result ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  void setOpenMySeatHandler(VoidCallback? handler) {
    if (!isSupported) return;
    _channel.setMethodCallHandler(
      handler == null
          ? null
          : (call) async {
              if (call.method == 'openMySeat') {
                handler();
              }
            },
    );
  }
}
