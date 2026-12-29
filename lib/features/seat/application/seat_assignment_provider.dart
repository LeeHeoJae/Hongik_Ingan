import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hongik_ingan/core/logging/logger.dart';
import 'package:hongik_ingan/core/time/campus_clock.dart';

import '../../auth/application/session_controller.dart';
import '../../student_card/application/student_card_provider.dart';
import '../data/seat_assignment_service.dart';
import '../data/seat_assignment_store.dart';
import '../data/seat_occupancy_checker.dart';
import '../data/seat_reminder_scheduler.dart';
import '../domain/seat_assignment.dart';

const _reminderLeadTime = Duration(minutes: 30);

final seatAssignmentServiceProvider = Provider<SeatAssignmentService>(
  (ref) => SeatAssignmentService(
    heyoungClient: ref.watch(studentCardClientProvider),
    now: ref.watch(campusClockProvider),
  ),
);

final seatOccupancyCheckerProvider = Provider<SeatOccupancyChecker>(
  (ref) => SeatOccupancyChecker(),
);

final seatAssignmentStoreProvider = Provider<SeatAssignmentStore>(
  (ref) => SeatAssignmentStore(),
);

final seatReminderSchedulerProvider = Provider<SeatReminderScheduler>(
  (ref) => const SeatReminderScheduler(),
);

class SeatAssignmentState {
  const SeatAssignmentState({
    this.assignment,
    this.isLoading = false,
    this.errorMessage,
    this.errorKind,
    this.debugDetail,
    this.reminderEnabled = false,
    this.reminderScheduledAt,
    this.reminderNotice,
  });

  final SeatAssignment? assignment;
  final bool isLoading;
  final String? errorMessage;
  final SeatAssignmentFailureKind? errorKind;
  final String? debugDetail;
  final bool reminderEnabled;
  final DateTime? reminderScheduledAt;
  final String? reminderNotice;

  bool get hasAssignment => assignment != null;
  bool get isStale => assignment != null && errorMessage != null;
}

final seatAssignmentProvider =
    NotifierProvider<SeatAssignmentNotifier, SeatAssignmentState>(
      SeatAssignmentNotifier.new,
    );

final openMySeatRequestProvider =
    NotifierProvider<OpenMySeatRequestNotifier, int>(
      OpenMySeatRequestNotifier.new,
    );

class OpenMySeatRequestNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void request() => state++;
}

class SeatAssignmentNotifier extends Notifier<SeatAssignmentState> {
  static const autoCheckCooldown = Duration(minutes: 5);
  static const qrClosedCooldown = Duration(seconds: 20);

  int _generation = 0;
  DateTime? _lastAutoCheckAt;

  @override
  SeatAssignmentState build() {
    ref.listen(sessionControllerProvider, (previous, next) {
      final previousId = previous?.userId?.toUpperCase();
      final nextId = next.userId?.toUpperCase();
      if (!next.isLoggedIn || previousId != nextId) {
        _generation++;
        _lastAutoCheckAt = null;
        // Session expiry keeps the reminder;
        // SessionController.logout cancels it.
        // Loading the saved ID on startup is not a user switch.
        final switchedUser =
            previousId != nextId && (previousId != null || next.isLoggedIn);
        if (switchedUser) {
          unawaited(ref.read(seatReminderSchedulerProvider).cancel());
        }
        state = const SeatAssignmentState();
      }
    });
    return const SeatAssignmentState();
  }

  /// Automatically refreshes seat assignment on Reading Room tab entry only
  /// when the user has already accepted the Heyoung notice and enabled the
  /// expiry reminder, respecting [cooldown].
  Future<void> autoCheckIfEligible({
    Duration cooldown = autoCheckCooldown,
  }) async {
    if (state.isLoading) return;
    final sessionState = ref.read(sessionControllerProvider);
    final userId = sessionState.userId;
    if (!sessionState.isLoggedIn ||
        !sessionState.rememberMe ||
        userId == null ||
        userId.isEmpty) {
      return;
    }

    final now = ref.read(campusClockProvider)();
    if (_lastAutoCheckAt != null &&
        now.difference(_lastAutoCheckAt!) < cooldown) {
      return;
    }
    final lastFetchedAt = state.assignment?.fetchedAt;
    if (lastFetchedAt != null && now.difference(lastFetchedAt) < cooldown) {
      return;
    }

    final generation = _generation;
    final store = ref.read(seatAssignmentStoreProvider);
    final accepted =
        await store.hasAcceptedNotice(userId) &&
        await ref
            .read(studentCardDeviceStoreProvider)
            .hasAcceptedNotice(userId);
    if (!ref.mounted || generation != _generation || !accepted) return;

    final reminderEnabled = await store.isReminderEnabled(userId);
    if (!ref.mounted || generation != _generation || !reminderEnabled) return;

    final currentNow = ref.read(campusClockProvider)();
    if (_lastAutoCheckAt != null &&
        currentNow.difference(_lastAutoCheckAt!) < cooldown) {
      return;
    }
    _lastAutoCheckAt = currentNow;
    await fetchAssignment();
  }

  /// Checks seat assignment right after the Student Card QR modal closes,
  /// using a short cooldown to avoid repeated requests on quick open/close.
  Future<void> checkAfterQrClosed() =>
      autoCheckIfEligible(cooldown: qrClosedCooldown);

  Future<void> fetchAssignment() async {
    if (state.isLoading) return;
    final sessionState = ref.read(sessionControllerProvider);
    final userId = sessionState.userId;
    if (!sessionState.isLoggedIn || userId == null || userId.isEmpty) {
      state = const SeatAssignmentState();
      return;
    }

    final generation = ++_generation;
    state = SeatAssignmentState(
      assignment: state.assignment,
      isLoading: true,
      reminderEnabled: state.reminderEnabled,
      reminderScheduledAt: state.reminderScheduledAt,
    );

    try {
      final store = ref.read(seatAssignmentStoreProvider);
      final reminderEnabled = await store.isReminderEnabled(userId);
      final dismissedKey = await store.readDismissedAssignmentKey(userId);
      if (!ref.mounted || generation != _generation) return;

      final credentials = await ref
          .read(sessionControllerProvider.notifier)
          .resolveCurrentCredentials();
      if (!ref.mounted || generation != _generation) return;

      if (credentials == null ||
          credentials.$1.toUpperCase() != userId.toUpperCase() ||
          credentials.$2.isEmpty) {
        state = SeatAssignmentState(
          assignment: state.assignment,
          errorMessage: '로그아웃한 뒤 정보 저장을 켜고 다시 로그인해 주세요.',
          errorKind: SeatAssignmentFailureKind.credentialsRequired,
          reminderEnabled: reminderEnabled,
        );
        return;
      }

      final parsed = await ref
          .read(seatAssignmentServiceProvider)
          .fetchAssignment(studentId: credentials.$1, password: credentials.$2);
      if (!ref.mounted || generation != _generation) return;

      final scheduler = ref.read(seatReminderSchedulerProvider);
      if (!parsed.isAssigned) {
        await scheduler.cancel();
        if (!ref.mounted || generation != _generation) return;
        state = SeatAssignmentState(
          assignment: parsed,
          reminderEnabled: reminderEnabled,
        );
        return;
      }

      final current = parsed.current!;
      if (dismissedKey == current.assignmentKey) {
        await scheduler.cancel();
        if (!ref.mounted || generation != _generation) return;
        state = SeatAssignmentState(
          assignment: SeatAssignment.unassigned(
            fetchedAt: parsed.fetchedAt,
            lastRecord: current,
            unassignedReason: SeatUnassignedReason.dismissedByUser,
          ),
          reminderEnabled: reminderEnabled,
        );
        return;
      }

      final occupancyResult = await ref
          .read(seatOccupancyCheckerProvider)
          .checkSeat(
            roomName: current.roomName,
            seatNumber: current.seatNumber,
          );
      if (!ref.mounted || generation != _generation) return;

      if (occupancyResult.status == SeatOccupancy.empty) {
        await scheduler.cancel();
        if (!ref.mounted || generation != _generation) return;
        state = SeatAssignmentState(
          assignment: SeatAssignment.unassigned(
            fetchedAt: parsed.fetchedAt,
            lastRecord: current,
            unassignedReason: SeatUnassignedReason.returnedDetected,
          ),
          reminderEnabled: reminderEnabled,
        );
        return;
      }

      final enriched = current.copyWithRoomMatch(
        serverUrl: occupancyResult.roomMatch?.serverUrl,
        roomNo: occupancyResult.roomMatch?.roomNo,
      );
      final resolvedAssignment = SeatAssignment(
        status: SeatAssignmentStatus.assigned,
        current: enriched,
        fetchedAt: parsed.fetchedAt,
      );

      final sync = await _syncReminder(
        enabled: reminderEnabled,
        record: enriched,
        now: parsed.fetchedAt,
      );
      if (!ref.mounted || generation != _generation) return;

      state = SeatAssignmentState(
        assignment: resolvedAssignment,
        reminderEnabled: reminderEnabled,
        reminderScheduledAt: sync.scheduledAt,
        reminderNotice: sync.notice,
      );
    } on SeatAssignmentException catch (error) {
      logMsg(
        'seat assignment result=failure kind=${error.kind.name}',
        level: LogLevel.warning,
        error: error.debugDetail,
      );
      if (!ref.mounted || generation != _generation) return;
      state = SeatAssignmentState(
        assignment: state.assignment,
        errorMessage: error.message,
        errorKind: error.kind,
        debugDetail: error.debugDetail,
        reminderEnabled: state.reminderEnabled,
        reminderScheduledAt: state.reminderScheduledAt,
      );
    } catch (_) {
      if (!ref.mounted || generation != _generation) return;
      state = SeatAssignmentState(
        assignment: state.assignment,
        errorMessage: '좌석 배정 정보를 확인하지 못했어요.',
        errorKind: SeatAssignmentFailureKind.networkError,
        reminderEnabled: state.reminderEnabled,
        reminderScheduledAt: state.reminderScheduledAt,
      );
    }
  }

  Future<void> setReminderEnabled(bool enabled) async {
    final sessionState = ref.read(sessionControllerProvider);
    final userId = sessionState.userId;
    if (!sessionState.isLoggedIn || userId == null || userId.isEmpty) return;

    final store = ref.read(seatAssignmentStoreProvider);
    final scheduler = ref.read(seatReminderSchedulerProvider);
    final generation = _generation;

    if (enabled) {
      final granted = await scheduler.requestPermission();
      if (!ref.mounted || generation != _generation) return;
      if (!granted) {
        await store.setReminderEnabled(userId, false);
        state = SeatAssignmentState(
          assignment: state.assignment,
          errorMessage: state.errorMessage,
          errorKind: state.errorKind,
          debugDetail: state.debugDetail,
          reminderEnabled: false,
          reminderNotice: '알림 권한을 허용하면 만료 30분 전에 알려드릴 수 있어요.',
        );
        return;
      }
    }

    await store.setReminderEnabled(userId, enabled);
    if (!ref.mounted || generation != _generation) return;

    final assignment = state.assignment;
    final current = assignment?.current;
    if (assignment == null || current == null) {
      if (!enabled) {
        await scheduler.cancel();
      }
      state = SeatAssignmentState(
        assignment: assignment,
        errorMessage: state.errorMessage,
        errorKind: state.errorKind,
        debugDetail: state.debugDetail,
        reminderEnabled: enabled,
      );
      return;
    }

    final sync = await _syncReminder(
      enabled: enabled,
      record: current,
      now: ref.read(campusClockProvider)(),
    );
    if (!ref.mounted || generation != _generation) return;

    state = SeatAssignmentState(
      assignment: assignment,
      errorMessage: state.errorMessage,
      errorKind: state.errorKind,
      debugDetail: state.debugDetail,
      reminderEnabled: enabled,
      reminderScheduledAt: sync.scheduledAt,
      reminderNotice: sync.notice,
    );
  }

  Future<void> markReturned() async {
    final sessionState = ref.read(sessionControllerProvider);
    final userId = sessionState.userId;
    final current = state.assignment?.current;
    if (!sessionState.isLoggedIn ||
        userId == null ||
        userId.isEmpty ||
        current == null) {
      return;
    }

    final generation = _generation;
    await ref
        .read(seatAssignmentStoreProvider)
        .saveDismissedAssignmentKey(userId, current.assignmentKey);
    await ref.read(seatReminderSchedulerProvider).cancel();
    if (!ref.mounted || generation != _generation) return;

    state = SeatAssignmentState(
      assignment: SeatAssignment.unassigned(
        fetchedAt: ref.read(campusClockProvider)(),
        lastRecord: current,
        unassignedReason: SeatUnassignedReason.dismissedByUser,
      ),
      reminderEnabled: state.reminderEnabled,
    );
  }

  Future<void> undoMarkReturned() async {
    final sessionState = ref.read(sessionControllerProvider);
    final userId = sessionState.userId;
    if (!sessionState.isLoggedIn || userId == null || userId.isEmpty) {
      return;
    }

    final generation = _generation;
    await ref
        .read(seatAssignmentStoreProvider)
        .clearDismissedAssignmentKey(userId);
    if (!ref.mounted || generation != _generation) return;

    await fetchAssignment();
  }

  Future<({DateTime? scheduledAt, String? notice})> _syncReminder({
    required bool enabled,
    required SeatAssignmentRecord record,
    required DateTime now,
  }) async {
    final scheduler = ref.read(seatReminderSchedulerProvider);
    if (!enabled) {
      await scheduler.cancel();
      return (scheduledAt: null, notice: null);
    }

    final triggerAt = record.checkOutAt.subtract(_reminderLeadTime);
    final nowKst = DateTime.utc(
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute,
      now.second,
    );
    if (!triggerAt.isAfter(nowKst)) {
      await scheduler.cancel();
      return (scheduledAt: null, notice: '만료까지 30분 미만이라 알림을 예약하지 않았어요.');
    }

    final scheduled = await scheduler.scheduleBeforeExpiry(
      record,
      leadTime: _reminderLeadTime,
    );
    if (!scheduled) {
      return (scheduledAt: null, notice: '알림을 예약하지 못했어요.');
    }
    return (scheduledAt: triggerAt, notice: null);
  }

  /// Debug-only helper to preview the assigned seat UI without waiting for a
  /// live library assignment notification.
  Future<void> debugLoadPreviewAssignment() async {
    if (!kDebugMode) return;
    final sessionState = ref.read(sessionControllerProvider);
    final userId = sessionState.userId;
    final reminderEnabled = userId != null && userId.isNotEmpty
        ? await ref.read(seatAssignmentStoreProvider).isReminderEnabled(userId)
        : state.reminderEnabled;
    if (!ref.mounted) return;

    final now = ref.read(campusClockProvider)();
    final record = SeatAssignmentRecord(
      roomName: '노트북열람실2',
      seatNumber: '147',
      checkInAt: now.subtract(const Duration(hours: 3, minutes: 29)),
      checkOutAt: now.add(const Duration(minutes: 31)),
    );
    state = SeatAssignmentState(
      assignment: SeatAssignment(
        status: SeatAssignmentStatus.assigned,
        current: record,
        fetchedAt: now,
      ),
      reminderEnabled: reminderEnabled,
    );
  }

  /// Debug-only end-to-end alarm test using a live public `RoomStatus.aspx`
  /// seat so both notification delivery and early-return suppression can be
  /// verified on device.
  Future<String> debugScheduleTestReminder({
    required bool expectOccupied,
  }) async {
    if (!kDebugMode) return '';
    final scheduler = ref.read(seatReminderSchedulerProvider);
    final granted = await scheduler.requestPermission();
    if (!granted) {
      return '알림 권한이 거부되어 테스트 알림을 예약하지 못했어요.';
    }

    final sample = await ref
        .read(seatOccupancyCheckerProvider)
        .findSampleSeat(occupied: expectOccupied);
    final now = ref.read(campusClockProvider)();
    final record = SeatAssignmentRecord(
      roomName: sample?.roomDisplayName ?? '테스트 열람실',
      seatNumber: sample?.seatNumber ?? '1',
      checkInAt: now.subtract(const Duration(hours: 3, minutes: 30)),
      checkOutAt: now.add(const Duration(minutes: 30, seconds: 5)),
      serverUrl: sample?.serverUrl,
      roomNo: sample?.roomNo,
    );
    final scheduled = await scheduler.scheduleBeforeExpiry(
      record,
      triggerAtMillisOverride: DateTime.now()
          .add(const Duration(seconds: 5))
          .millisecondsSinceEpoch,
    );
    if (!scheduled) {
      return '테스트 알림을 예약하지 못했어요.';
    }

    final label = '${record.roomName} ${record.seatNumber}번';
    if (sample == null) {
      return '$label (서버 조회 실패 대체)로 5초 뒤 알림을 예약했어요. '
          '앱을 내려 두고 확인해 주세요(절전 정책에 따라 수십 초 지연될 수 있어요).';
    }
    if (expectOccupied) {
      return '실제 사용 중 좌석($label)으로 5초 뒤 알림을 예약했어요. '
          '알림이 도착해야 해요(절전 정책에 따라 수십 초 지연될 수 있어요).';
    }
    return '실제 빈 좌석($label)으로 5초 뒤 억제 테스트를 예약했어요. '
        '알림이 오지 않아야 해요(절전 정책에 따라 수십 초 지연될 수 있어요).';
  }
}
