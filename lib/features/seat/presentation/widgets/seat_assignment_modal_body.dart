import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:hongik_ingan/core/presentation/widgets/app_notice_transition.dart';
import 'package:hongik_ingan/core/presentation/widgets/compact_warning_icon.dart';
import 'package:hongik_ingan/core/presentation/widgets/keep_words_text.dart';
import 'package:hongik_ingan/core/presentation/widgets/press_scale.dart';
import 'package:hongik_ingan/core/theme/color.dart';

import '../../application/seat_assignment_provider.dart';
import '../../domain/seat_assignment.dart';

String seatAssignmentModalBodyKey(SeatAssignmentState state) {
  final assignment = state.assignment;
  if (assignment == null && state.isLoading) return 'loading';
  if (assignment == null && state.errorMessage != null) return 'error';
  if (assignment == null) return 'empty';
  return assignment.isAssigned ? 'assigned' : 'unassigned';
}

class SeatAssignmentModalBody extends ConsumerWidget {
  const SeatAssignmentModalBody({
    super.key,
    required this.authBusy,
    required this.state,
    required this.onCheck,
  });

  final bool authBusy;
  final SeatAssignmentState state;
  final VoidCallback onCheck;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final palette = theme.extension<HongikPalette>() ?? HongikPalette.light;
    final assignment = state.assignment;
    final checkCallback = authBusy || state.isLoading ? null : onCheck;

    final seatIcon = Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(Icons.event_seat_rounded, size: 20, color: palette.seatIcon),
    );

    final header = Row(
      children: [
        seatIcon,
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      '내 좌석',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (state.isStale) ...[
                    const SizedBox(width: 2),
                    CompactWarningIcon(
                      message: '새 정보를 불러오지 못해 이전 배정을 보여드려요. 눌러서 다시 시도해요.',
                      semanticLabel: '새 정보를 불러오지 못해 이전 배정을 보여드려요. 다시 시도',
                      onRetry: checkCallback,
                    ),
                  ],
                ],
              ),
              if (assignment != null)
                Text(
                  _formatTime(assignment.fetchedAt),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: palette.textSecondary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
            ],
          ),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (assignment != null)
              SizedBox(
                width: 44,
                height: 44,
                child: state.isLoading
                    ? const Center(
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : IconButton(
                        key: const ValueKey('refresh-my-seat-button'),
                        onPressed: checkCallback,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 44,
                          minHeight: 44,
                        ),
                        color: palette.textSecondary,
                        icon: const Icon(
                          Icons.refresh_rounded,
                          size: 22,
                          semanticLabel: '내 좌석 새로고침',
                        ),
                      ),
              ),
            IconButton(
              onPressed: () => Navigator.of(context).pop(),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              color: palette.textSecondary,
              icon: const Icon(
                Icons.close_rounded,
                size: 22,
                semanticLabel: '닫기',
              ),
            ),
          ],
        ),
      ],
    );

    final Widget detail;
    if (assignment == null && state.isLoading) {
      detail = Row(
        children: [
          const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: KeepWordsText(
              '좌석 배정 정보를 확인하고 있어요.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: palette.textSecondary,
              ),
            ),
          ),
        ],
      );
    } else if (assignment == null && state.errorMessage != null) {
      final canRetry =
          state.errorKind != SeatAssignmentFailureKind.credentialsRequired;
      detail = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.error_outline_rounded,
                size: 18,
                color: theme.colorScheme.error,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: KeepWordsText(
                  state.errorMessage!,
                  style: theme.textTheme.bodySmall?.copyWith(height: 1.45),
                ),
              ),
            ],
          ),
          if (kDebugMode &&
              state.debugDetail != null &&
              state.debugDetail!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.only(left: 26),
              child: Text(
                '진단: ${state.debugDetail}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: palette.textSecondary,
                  height: 1.4,
                ),
              ),
            ),
          ],
          if (canRetry) ...[
            const SizedBox(height: 16),
            PressScale(
              child: FilledButton(
                onPressed: checkCallback,
                child: const Text('다시 시도'),
              ),
            ),
          ],
        ],
      );
    } else if (assignment == null) {
      detail = PressScale(
        child: FilledButton(
          key: const ValueKey('check-my-seat-button'),
          onPressed: checkCallback,
          child: const Text('내 좌석 확인'),
        ),
      );
    } else {
      detail = assignment.isAssigned
          ? _buildAssignedDetails(ref, theme, palette, assignment, state)
          : _buildUnassignedDetails(ref, theme, palette, assignment, state);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [header, const SizedBox(height: 16), detail],
    );
  }

  Widget _buildAssignedDetails(
    WidgetRef ref,
    ThemeData theme,
    HongikPalette palette,
    SeatAssignment assignment,
    SeatAssignmentState state,
  ) {
    final record = assignment.current!;
    final expiryText = formatSeatRecordTime(
      record.checkOutAt,
      reference: assignment.fetchedAt,
    );
    final remainingText = formatSeatRemaining(
      record.checkOutAt,
      now: assignment.fetchedAt,
    );
    final nowKst = DateTime.utc(
      assignment.fetchedAt.year,
      assignment.fetchedAt.month,
      assignment.fetchedAt.day,
      assignment.fetchedAt.hour,
      assignment.fetchedAt.minute,
      assignment.fetchedAt.second,
    );
    final isExpiringSoon =
        record.checkOutAt.difference(nowKst) < const Duration(minutes: 30);
    final helperText = state.reminderScheduledAt != null
        ? '${formatSeatRecordTime(state.reminderScheduledAt!, reference: assignment.fetchedAt)}에 좌석 확인 후 알림'
        : state.reminderNotice;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: palette.cardSurfaceMuted,
            borderRadius: BorderRadius.circular(14),
          ),
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: palette.mutedCardOutline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                record.roomName,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: palette.textSecondary,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${record.seatNumber}번',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '$expiryText까지 ($remainingText)',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: isExpiringSoon ? palette.warning : palette.brandBlue,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '입실 ${formatSeatRecordTime(record.checkInAt, reference: assignment.fetchedAt)}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: palette.textSecondary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _buildReminderSwitch(
          ref,
          theme,
          palette,
          state,
          helperText: helperText,
        ),
        const SizedBox(height: 16),
        PressScale(
          child: OutlinedButton(
            key: const ValueKey('mark-seat-returned-button'),
            onPressed: state.isLoading
                ? null
                : () => unawaited(
                    ref.read(seatAssignmentProvider.notifier).markReturned(),
                  ),
            child: const Text('반납했어요'),
          ),
        ),
      ],
    );
  }

  Widget _buildUnassignedDetails(
    WidgetRef ref,
    ThemeData theme,
    HongikPalette palette,
    SeatAssignment assignment,
    SeatAssignmentState state,
  ) {
    final last = assignment.lastRecord;
    final message = switch (assignment.unassignedReason) {
      SeatUnassignedReason.returnedDetected => '이미 반납된 좌석으로 보여요',
      SeatUnassignedReason.dismissedByUser => '반납 처리했어요',
      _ => '현재 배정된 열람실 좌석이 없어요',
    };
    final helperText =
        state.reminderNotice ??
        (state.reminderEnabled ? '배정 중일 때 만료 30분 전에 알려드려요.' : null);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KeepWordsText(
          message,
          style: theme.textTheme.bodyLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        if (last != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: palette.cardSurfaceMuted,
              borderRadius: BorderRadius.circular(14),
            ),
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: palette.mutedCardOutline),
            ),
            child: KeepWordsText(
              '최근 기록 · ${last.roomName} ${last.seatNumber}번 (${_formatRecordRange(last)})',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: palette.textSecondary,
                fontFeatures: const [FontFeature.tabularFigures()],
                height: 1.45,
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        _buildReminderSwitch(
          ref,
          theme,
          palette,
          state,
          helperText: helperText,
        ),
        if (assignment.unassignedReason ==
            SeatUnassignedReason.dismissedByUser) ...[
          const SizedBox(height: 16),
          PressScale(
            child: OutlinedButton(
              key: const ValueKey('undo-mark-seat-returned-button'),
              onPressed: state.isLoading
                  ? null
                  : () => unawaited(
                      ref
                          .read(seatAssignmentProvider.notifier)
                          .undoMarkReturned(),
                    ),
              child: const Text('반납 처리 취소'),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildReminderSwitch(
    WidgetRef ref,
    ThemeData theme,
    HongikPalette palette,
    SeatAssignmentState state, {
    String? helperText,
  }) {
    // 스크린 리더가 스위치와 이름을 함께 읽게 한다.
    return MergeSemantics(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '만료 30분 전 알림',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  AppNoticeTransition(
                    child: helperText == null || helperText.isEmpty
                        ? null
                        : Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: KeepWordsText(
                              helperText,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: palette.textSecondary,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                                height: 1.4,
                              ),
                            ),
                          ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Switch(
              key: const ValueKey('seat-reminder-switch'),
              value: state.reminderEnabled,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              onChanged: state.isLoading
                  ? null
                  : (enabled) => unawaited(
                      ref
                          .read(seatAssignmentProvider.notifier)
                          .setReminderEnabled(enabled),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatTime(DateTime time) {
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    return '$hour:$minute 기준';
  }

  String _formatRecordRange(SeatAssignmentRecord record) {
    String two(int value) => value.toString().padLeft(2, '0');
    final start = record.checkInAt;
    final end = record.checkOutAt;
    final startText =
        '${start.month}월 ${start.day}일 ${two(start.hour)}:${two(start.minute)}';
    final sameDay =
        start.year == end.year &&
        start.month == end.month &&
        start.day == end.day;
    final endText = sameDay
        ? '${two(end.hour)}:${two(end.minute)}'
        : '${end.month}월 ${end.day}일 ${two(end.hour)}:${two(end.minute)}';
    return '$startText~$endText';
  }
}

String formatSeatRemaining(DateTime checkOutAt, {required DateTime now}) {
  final nowKst = DateTime.utc(
    now.year,
    now.month,
    now.day,
    now.hour,
    now.minute,
    now.second,
  );
  final diff = checkOutAt.difference(nowKst);
  final totalMinutes = diff.inMinutes;
  if (totalMinutes < 1) return '1분 미만 남음';
  final hours = totalMinutes ~/ 60;
  final minutes = totalMinutes % 60;
  if (hours > 0 && minutes > 0) return '$hours시간 $minutes분 남음';
  if (hours > 0) return '$hours시간 남음';
  return '$minutes분 남음';
}

String formatSeatRecordTime(DateTime time, {required DateTime reference}) {
  final hh = time.hour.toString().padLeft(2, '0');
  final mm = time.minute.toString().padLeft(2, '0');
  final isSameDate =
      time.year == reference.year &&
      time.month == reference.month &&
      time.day == reference.day;
  if (isSameDate) return '$hh:$mm';
  return '${time.month}월 ${time.day}일 $hh:$mm';
}
