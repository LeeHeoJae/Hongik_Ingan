import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hongik_ingan/core/time/campus_clock.dart';

// Use the campus time zone even when the browser is in another time zone.
final homeCampusTimeProvider = Provider.autoDispose<DateTime>((ref) {
  final now = ref.watch(campusClockProvider)();
  final untilNextMinute =
      const Duration(minutes: 1) -
      Duration(
        seconds: now.second,
        milliseconds: now.millisecond,
        microseconds: now.microsecond,
      );
  final timer = Timer(untilNextMinute, ref.invalidateSelf);
  ref.onDispose(timer.cancel);
  return now;
});
