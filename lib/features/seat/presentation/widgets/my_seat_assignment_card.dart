import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:hongik_ingan/core/presentation/widgets/app_dialog.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:hongik_ingan/features/home/application/home_controller.dart';
import 'package:hongik_ingan/features/student_card/application/student_card_provider.dart';
import 'package:hongik_ingan/features/student_card/data/heyoung_student_card_client.dart';

import '../../application/seat_assignment_provider.dart';
import '../../domain/seat_assignment.dart';
import 'seat_assignment_debug_panel.dart';

class MySeatAssignmentCard extends ConsumerStatefulWidget {
  const MySeatAssignmentCard({super.key, this.autoCheckEnabled = false});

  final bool autoCheckEnabled;

  @override
  ConsumerState<MySeatAssignmentCard> createState() =>
      _MySeatAssignmentCardState();
}

class _MySeatAssignmentCardState extends ConsumerState<MySeatAssignmentCard>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.autoCheckEnabled) {
      _scheduleAutoCheck();
    }
  }

  @override
  void didUpdateWidget(covariant MySeatAssignmentCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.autoCheckEnabled && widget.autoCheckEnabled) {
      _scheduleAutoCheck();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && widget.autoCheckEnabled) {
      _scheduleAutoCheck();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _scheduleAutoCheck() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.autoCheckEnabled) return;
      unawaited(
        ref.read(seatAssignmentProvider.notifier).autoCheckIfEligible(),
      );
    });
  }

  Future<bool> _ensureNoticeAccepted(
    BuildContext context,
    WidgetRef ref,
    String userId,
  ) async {
    final store = ref.read(studentCardDeviceStoreProvider);
    final accepted = await store.hasAcceptedNotice(userId);
    if (!context.mounted) return false;
    if (accepted) return true;
    final agreed = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        constraints: const BoxConstraints(maxWidth: 400),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('내 좌석 배정 정보'),
        content: const SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppDialogInfoRow(
                icon: Icons.info_outline_rounded,
                title: '비공식 연동 기능이에요',
                description:
                    '학교나 신한은행이 제공하지 않는 기능이라 예고 없이 중단될 수 있어요. '
                    '사용하면 공식 헤이영 앱의 로그인이 풀릴 수 있어요.',
              ),
              SizedBox(height: 14),
              AppDialogInfoRow(
                icon: Icons.lock_outline_rounded,
                title: '기기에서 바로 요청해요',
                description:
                    '학번과 비밀번호는 별도 중계 서버를 거치지 않고 기기에서 헤이영 서버로 직접 보내요. '
                    '학생증 QR과 같은 동의를 공유해요.',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('닫기'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: const Text('동의하고 확인'),
          ),
        ],
      ),
    );
    if (agreed != true || !context.mounted) return false;
    await store.acceptNotice(userId);
    return context.mounted;
  }

  Future<void> _handleCheck(
    BuildContext context,
    WidgetRef ref,
    String userId,
  ) async {
    final accepted = await _ensureNoticeAccepted(context, ref, userId);
    if (!accepted || !context.mounted) return;
    await ref.read(seatAssignmentProvider.notifier).fetchAssignment();
  }

  String _formatTime(DateTime time) {
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    return '$hour:$minute 기준';
  }

  @override
  Widget build(BuildContext context) {
    if (!isStudentCardSupported) return const SizedBox.shrink();

    ref.listen(homeControllerProvider, (previous, next) {
      if (!widget.autoCheckEnabled) return;
      final previousId = previous?.userId?.toUpperCase();
      final nextId = next.userId?.toUpperCase();
      final becameSignedIn = previous?.isLoggedIn != true && next.isLoggedIn;
      final switchedUser = next.isLoggedIn && previousId != nextId;
      if (becameSignedIn || switchedUser) {
        _scheduleAutoCheck();
      }
    });

    final auth = ref.watch(
      homeControllerProvider.select(
        (state) => (
          isLoggedIn: state.isLoggedIn,
          userId: state.userId,
          isBusy: state.isLoading,
        ),
      ),
    );
    final userId = auth.userId;
    if (!auth.isLoggedIn || userId == null || userId.isEmpty) {
      return const SizedBox.shrink();
    }

    final state = ref.watch(seatAssignmentProvider);
    final theme = Theme.of(context);
    final palette = theme.extension<HongikPalette>() ?? HongikPalette.light;
    final isDark = theme.brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Container(
        key: const ValueKey('my-seat-assignment-card'),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: palette.cardSurfaceMuted,
          borderRadius: BorderRadius.circular(12),
        ),
        foregroundDecoration: isDark
            ? BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: palette.cardOutline),
              )
            : null,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildBody(
              context: context,
              ref: ref,
              theme: theme,
              palette: palette,
              userId: userId,
              authBusy: auth.isBusy,
              state: state,
            ),
            if (kDebugMode) const SeatAssignmentDebugPanel(),
          ],
        ),
      ),
    );
  }

  Widget _buildBody({
    required BuildContext context,
    required WidgetRef ref,
    required ThemeData theme,
    required HongikPalette palette,
    required String userId,
    required bool authBusy,
    required SeatAssignmentState state,
  }) {
    final assignment = state.assignment;
    final onCheck = authBusy || state.isLoading
        ? null
        : () => unawaited(_handleCheck(context, ref, userId));

    if (assignment == null && state.isLoading) {
      return Row(
        children: [
          const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '좌석 배정 정보를 확인하고 있어요.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: palette.textSecondary,
              ),
            ),
          ),
        ],
      );
    }

    if (assignment == null && state.errorMessage != null) {
      final canRetry =
          state.errorKind != SeatAssignmentFailureKind.credentialsRequired;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.error_outline_rounded,
                size: 18,
                color: palette.brandRed,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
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
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: SelectionContainer.disabled(
                child: OutlinedButton(
                  onPressed: onCheck,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(76, 36),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    foregroundColor: palette.textSecondary,
                    side: BorderSide(color: palette.controlOutline),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  child: const Text('다시 시도'),
                ),
              ),
            ),
          ],
        ],
      );
    }

    if (assignment == null) {
      return Row(
        children: [
          Icon(Icons.event_seat_rounded, size: 18, color: palette.brandBlue),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '내 좌석 배정 정보',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 8),
          SelectionContainer.disabled(
            child: TextButton(
              key: const ValueKey('check-my-seat-button'),
              onPressed: onCheck,
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 36),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                textStyle: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: const Text('확인'),
            ),
          ),
        ],
      );
    }

    final header = Row(
      children: [
        Icon(Icons.event_seat_rounded, size: 18, color: palette.brandBlue),
        const SizedBox(width: 8),
        Expanded(
          child: Wrap(
            spacing: 8,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                assignment.isAssigned ? '내 배정 좌석' : '내 좌석 배정 정보',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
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
        SelectionContainer.disabled(
          child: SizedBox(
            width: 36,
            height: 36,
            child: state.isLoading
                ? const Center(
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : IconButton(
                    key: const ValueKey('refresh-my-seat-button'),
                    tooltip: '내 좌석 새로고침',
                    onPressed: onCheck,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 36,
                      minHeight: 36,
                    ),
                    color: palette.textSecondary,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                  ),
          ),
        ),
      ],
    );

    final detail = assignment.isAssigned
        ? _buildAssignedDetails(ref, theme, palette, assignment, state)
        : _buildUnassignedDetails(ref, theme, palette, assignment, state);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        const SizedBox(height: 6),
        detail,
        if (state.isStale) ...[
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.warning_amber_rounded,
                size: 15,
                color: palette.warning,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '새 정보를 불러오지 못해 이전 배정을 보여드려요.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: palette.warning,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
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
    final timeStyle = theme.textTheme.bodySmall?.copyWith(
      color: palette.textSecondary,
      fontFeatures: const [FontFeature.tabularFigures()],
      height: 1.4,
    );
    final expiryText = _formatRecordTime(
      record.checkOutAt,
      reference: assignment.fetchedAt,
    );
    final remainingText = _formatRemaining(
      record.checkOutAt,
      now: assignment.fetchedAt,
    );
    final helperText = state.reminderScheduledAt != null
        ? '${_formatRecordTime(state.reminderScheduledAt!, reference: assignment.fetchedAt)}에 좌석 확인 후 알림'
        : state.reminderNotice;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${record.roomName} · ${record.seatNumber}번',
          style: theme.textTheme.bodyLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          '$expiryText까지 ($remainingText)',
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 2),
        Text(
          '입실 ${_formatRecordTime(record.checkInAt, reference: assignment.fetchedAt)} · 퇴실 $expiryText',
          style: timeStyle,
        ),
        const SizedBox(height: 8),
        SelectionContainer.disabled(
          child: Wrap(
            spacing: 12,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _buildReminderSwitch(ref, theme, state),
              OutlinedButton(
                key: const ValueKey('mark-seat-returned-button'),
                onPressed: state.isLoading
                    ? null
                    : () => unawaited(
                        ref
                            .read(seatAssignmentProvider.notifier)
                            .markReturned(),
                      ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(76, 36),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  foregroundColor: palette.textSecondary,
                  side: BorderSide(color: palette.controlOutline),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  textStyle: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                child: const Text('반납했어요'),
              ),
            ],
          ),
        ),
        if (helperText != null && helperText.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            helperText,
            style: theme.textTheme.bodySmall?.copyWith(
              color: palette.textSecondary,
              fontFeatures: const [FontFeature.tabularFigures()],
              height: 1.4,
            ),
          ),
        ],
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
      SeatUnassignedReason.returnedDetected => '이미 반납된 좌석으로 보여요.',
      SeatUnassignedReason.dismissedByUser => '반납 처리했어요.',
      _ => '현재 배정된 열람실 좌석이 없어요.',
    };
    final helperText =
        state.reminderNotice ??
        (state.reminderEnabled ? '배정 중일 때 만료 30분 전에 알려드려요.' : null);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          message,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: palette.textSecondary,
          ),
        ),
        if (last != null) ...[
          const SizedBox(height: 4),
          Text(
            '최근 기록 · ${last.roomName} ${last.seatNumber}번 (${_formatRecordRange(last)})',
            style: theme.textTheme.bodySmall?.copyWith(
              color: palette.textSecondary,
              fontFeatures: const [FontFeature.tabularFigures()],
              height: 1.4,
            ),
          ),
        ],
        const SizedBox(height: 6),
        SelectionContainer.disabled(
          child: _buildReminderSwitch(ref, theme, state),
        ),
        if (helperText != null && helperText.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            helperText,
            style: theme.textTheme.bodySmall?.copyWith(
              color: palette.textSecondary,
              height: 1.4,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildReminderSwitch(
    WidgetRef ref,
    ThemeData theme,
    SeatAssignmentState state,
  ) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(
            '만료 30분 전 알림',
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: 6),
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
    );
  }

  String _formatRemaining(DateTime checkOutAt, {required DateTime now}) {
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

  String _formatRecordTime(DateTime time, {required DateTime reference}) {
    final hh = time.hour.toString().padLeft(2, '0');
    final mm = time.minute.toString().padLeft(2, '0');
    final isSameDate =
        time.year == reference.year &&
        time.month == reference.month &&
        time.day == reference.day;
    if (isSameDate) return '$hh:$mm';
    final month = time.month.toString().padLeft(2, '0');
    final day = time.day.toString().padLeft(2, '0');
    return '$month.$day $hh:$mm';
  }

  String _formatRecordRange(SeatAssignmentRecord record) {
    String two(int value) => value.toString().padLeft(2, '0');
    final start = record.checkInAt;
    final end = record.checkOutAt;
    final startText =
        '${two(start.month)}.${two(start.day)} ${two(start.hour)}:${two(start.minute)}';
    final sameDay =
        start.year == end.year &&
        start.month == end.month &&
        start.day == end.day;
    final endText = sameDay
        ? '${two(end.hour)}:${two(end.minute)}'
        : '${two(end.month)}.${two(end.day)} ${two(end.hour)}:${two(end.minute)}';
    return '$startText~$endText';
  }
}
