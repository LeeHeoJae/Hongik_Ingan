import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_content_fade.dart';
import 'package:hongik_ingan/core/presentation/widgets/content_loading_skeleton.dart';
import 'package:hongik_ingan/core/presentation/widgets/content_state_message.dart';
import 'package:hongik_ingan/core/presentation/widgets/keep_words_text.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:hongik_ingan/core/time/campus_clock.dart';
import 'package:hongik_ingan/features/attendance/application/attendance_history_provider.dart';
import 'package:hongik_ingan/features/attendance/domain/attendance_request_record.dart';
import 'package:hongik_ingan/features/attendance/domain/attendance_submission_result.dart';
import 'package:hongik_ingan/features/auth/application/session_controller.dart';

import '../domain/attendance_overview.dart';

class AttendanceHistoryView extends ConsumerStatefulWidget {
  const AttendanceHistoryView({
    super.key,
    required this.userId,
    this.embedded = false,
    this.courseFilter,
    this.compactSheet = false,
  });

  final String userId;
  final bool embedded;
  final AttendanceCourse? courseFilter;
  final bool compactSheet;

  @override
  ConsumerState<AttendanceHistoryView> createState() =>
      _AttendanceHistoryViewState();
}

class _AttendanceHistoryViewState extends ConsumerState<AttendanceHistoryView> {
  final _scrollController = ScrollController();

  @override
  void didUpdateWidget(covariant AttendanceHistoryView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.courseFilter?.key.id != widget.courseFilter?.key.id) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scrollController.hasClients) {
          _scrollController.jumpTo(0);
        }
      });
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(
      sessionControllerProvider.select(
        (state) => (isLoggedIn: state.isLoggedIn, userId: state.userId),
      ),
    );
    if (!session.isLoggedIn || session.userId != widget.userId) {
      // Hide the old account immediately, even while its storage read is pending.
      final route = ModalRoute.of(context);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || route == null || !route.isActive) return;
        if (route.isCurrent) {
          route.navigator?.pop();
        } else {
          route.navigator?.removeRoute(route);
        }
      });
      return const SizedBox.shrink();
    }
    final history = ref.watch(attendanceHistoryProvider(widget.userId));
    final theme = Theme.of(context);
    final palette = theme.extension<HongikPalette>() ?? HongikPalette.light;

    return Padding(
      padding: widget.embedded
          ? EdgeInsets.zero
          : const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!widget.embedded)
            Row(
              children: [
                Expanded(
                  child: Text(
                    '최근 출결 요청',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  constraints: const BoxConstraints(
                    minWidth: 44,
                    minHeight: 44,
                  ),
                  icon: const Icon(Icons.close_rounded, semanticLabel: '닫기'),
                ),
              ],
            ),
          if (!widget.embedded) const SizedBox(height: 8),
          Expanded(
            child: AppContentFade(
              changeKey: history.hasValue || history.hasError,
              duration: const Duration(milliseconds: 120),
              child: history.when(
                skipLoadingOnRefresh: true,
                loading: () => const ContentLoadingSkeleton(itemCount: 2),
                error: (_, _) => ContentStateMessage(
                  icon: Icons.error_outline_rounded,
                  title: '요청 기록을 불러오지 못했어요',
                  message: '잠시 후 다시 시도해 주세요.',
                  tone: ContentStateTone.error,
                  actionLabel: '다시 시도',
                  onAction: () =>
                      ref.invalidate(attendanceHistoryProvider(widget.userId)),
                ),
                data: (records) {
                  final filtered = widget.courseFilter == null
                      ? records
                      : records
                            .where(
                              (record) =>
                                  record.courseKey?.id ==
                                  widget.courseFilter!.key.id,
                            )
                            .toList();
                  if (filtered.isEmpty) {
                    return ContentStateMessage(
                      icon: Icons.history_rounded,
                      title: widget.courseFilter == null
                          ? '아직 출결 요청 기록이 없어요'
                          : '이 과목의 요청 기록이 없어요',
                      message: widget.courseFilter == null
                          ? '이 기기에서 보낸 최근 20건을 보여줘요.'
                          : '과목을 알 수 없는 이전 기록은 전체 요청 기록에서 확인해요.',
                    );
                  }
                  final introduction = widget.courseFilter == null
                      ? '이 기기에서 보낸 최근 20건 · 한국 시간'
                      : '과목을 알 수 없는 이전 기록은 전체 요청 기록에서 확인해요.';
                  return Scrollbar(
                    controller: _scrollController,
                    thumbVisibility: true,
                    child: ListView.separated(
                      controller: _scrollController,
                      padding: const EdgeInsets.only(right: 8, bottom: 8),
                      itemCount: filtered.length + 1,
                      separatorBuilder: (context, index) => index == 0
                          ? SizedBox(height: widget.compactSheet ? 12 : 16)
                          : const SizedBox(height: 12),
                      itemBuilder: (context, index) => index == 0
                          ? KeepWordsText(
                              introduction,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: palette.textSecondary,
                                height: 1.5,
                              ),
                            )
                          : _HistoryRecord(record: filtered[index - 1]),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryRecord extends StatelessWidget {
  const _HistoryRecord({required this.record});

  final AttendanceRequestRecord record;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = theme.extension<HongikPalette>() ?? HongikPalette.light;
    final time = toCampusTime(record.requestedAt);
    String two(int value) => value.toString().padLeft(2, '0');
    final timestamp =
        '${time.year}년 ${time.month}월 ${time.day}일 '
        '${two(time.hour)}:${two(time.minute)}:${two(time.second)}';
    final courseCode = RegExp(r'^\[(\d+)\]\s*(?=\S)')
        .firstMatch(record.lectureName);
    final courseTitle = courseCode == null
        ? record.lectureName
        : record.lectureName.substring(courseCode.end);
    final secondaryStyle = theme.textTheme.bodySmall?.copyWith(
      color: palette.textSecondary,
      height: 1.5,
    );
    final responseLabel = record.hasKnownResult
        ? Text('학교 안내', style: secondaryStyle)
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(
                  Icons.warning_amber_rounded,
                  size: 16,
                  color: palette.warning,
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  '결과 미확인',
                  style: secondaryStyle?.copyWith(color: palette.warning),
                ),
              ),
            ],
          );

    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: Container(
        key: ValueKey('attendance-history-record-${record.id}'),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: palette.cardSurfaceMuted,
          borderRadius: BorderRadius.circular(12),
        ),
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: palette.mutedCardOutline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            KeepWordsText(
              courseTitle,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: theme.colorScheme.onSurface,
                fontWeight: FontWeight.w700,
                height: 1.4,
              ),
            ),
            if (courseCode != null) ...[
              const SizedBox(height: 4),
              Text('수업 코드 ${courseCode.group(1)}', style: secondaryStyle),
            ],
            const SizedBox(height: 12),
            responseLabel,
            const SizedBox(height: 4),
            KeepWordsText(
              record.message,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: switch (record.outcome) {
                  AttendanceOutcome.success => palette.success,
                  AttendanceOutcome.failure => theme.colorScheme.error,
                  AttendanceOutcome.unknown => theme.colorScheme.onSurface,
                },
                fontWeight: FontWeight.w600,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 12),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '출결 번호  ',
                    style: TextStyle(color: palette.textSecondary),
                  ),
                  TextSpan(
                    text: record.authCode,
                    style: TextStyle(
                      color: theme.colorScheme.onSurface,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
            ),
            const SizedBox(height: 4),
            Text(
              '요청 시각  $timestamp',
              style: secondaryStyle?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
