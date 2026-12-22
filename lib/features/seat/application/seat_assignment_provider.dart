import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hongik_ingan/core/time/campus_clock.dart';

import '../../home/application/home_controller.dart';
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

class SeatAssignmentNotifier extends Notifier<SeatAssignmentState> {
  int _generation = 0;

  @override
  SeatAssignmentState build() {
    ref.listen(homeControllerProvider, (previous, next) {
      final previousId = previous?.userId?.toUpperCase();
      final nextId = next.userId?.toUpperCase();
      if (!next.isLoggedIn || previousId != nextId) {
        _generation++;
        unawaited(ref.read(seatReminderSchedulerProvider).cancel());
        state = const SeatAssignmentState();
      }
    });
    return const SeatAssignmentState();
  }

  Future<void> fetchAssignment() async {
    if (state.isLoading) return;
    final homeState = ref.read(homeControllerProvider);
    final userId = homeState.userId;
    if (!homeState.isLoggedIn || userId == null || userId.isEmpty) {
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
          .read(homeControllerProvider.notifier)
          .resolveCurrentCredentials();
      if (!ref.mounted || generation != _generation) return;

      if (credentials == null ||
          credentials.$1.toUpperCase() != userId.toUpperCase() ||
          credentials.$2.isEmpty) {
        state = SeatAssignmentState(
          assignment: state.assignment,
          errorMessage: '정보 저장을 켜고 다시 로그인해 주세요.',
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
    final homeState = ref.read(homeControllerProvider);
    final userId = homeState.userId;
    if (!homeState.isLoggedIn || userId == null || userId.isEmpty) return;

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
    final homeState = ref.read(homeControllerProvider);
    final userId = homeState.userId;
    final current = state.assignment?.current;
    if (!homeState.isLoggedIn ||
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
}
