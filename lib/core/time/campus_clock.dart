import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

DateTime toCampusTime(DateTime instant) =>
    instant.toUtc().add(const Duration(hours: 9));

DateTime currentCampusTime() => toCampusTime(DateTime.now());

String campusDateKey(DateTime date) {
  String twoDigits(int value) => value.toString().padLeft(2, '0');
  return '${date.year}-${twoDigits(date.month)}-${twoDigits(date.day)}';
}

/// 디버그 모드에서 고정할 캠퍼스 시각. null이면 실제 현재 시각을 쓴다.
final debugCampusTimeProvider = NotifierProvider<DebugCampusTime, DateTime?>(
  DebugCampusTime.new,
);

class DebugCampusTime extends Notifier<DateTime?> {
  @override
  DateTime? build() => null;

  void select(DateTime? value) => state = value;
}

final campusClockProvider = Provider<DateTime Function()>((ref) {
  final fixed = kDebugMode ? ref.watch(debugCampusTimeProvider) : null;
  return fixed == null ? currentCampusTime : () => fixed;
});
