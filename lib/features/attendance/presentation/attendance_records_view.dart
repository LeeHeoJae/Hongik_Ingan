import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_content_fade.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_dialog.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_segmented_selector.dart';
import 'package:hongik_ingan/core/presentation/widgets/content_loading_skeleton.dart';
import 'package:hongik_ingan/core/presentation/widgets/compact_warning_icon.dart';
import 'package:hongik_ingan/core/presentation/widgets/content_state_message.dart';
import 'package:hongik_ingan/core/presentation/widgets/keep_words_text.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:hongik_ingan/features/auth/application/session_controller.dart';

import '../application/attendance_controller.dart';
import '../application/attendance_history_provider.dart';
import '../application/attendance_overview_provider.dart';
import '../data/attendance_overview_service.dart';
import '../domain/attendance_overview.dart';
import 'attendance_history_view.dart';
import 'school_attendance_table.dart';

enum AttendanceRecordsTab { school, requests }

class AttendanceRecordsButton extends ConsumerWidget {
  const AttendanceRecordsButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final busy =
        ref.watch(attendanceProvider.select((state) => state.isBusy)) ||
        ref.watch(sessionControllerProvider.select((state) => state.isLoading));
    final userId = ref.watch(
      sessionControllerProvider.select(
        (state) => state.isLoggedIn ? state.userId : null,
      ),
    );
    if (userId == null) return const SizedBox.shrink();
    final palette =
        Theme.of(context).extension<HongikPalette>() ?? HongikPalette.light;
    void open() => unawaited(showAttendanceRecords(context, userId));
    const iconStyle = ButtonStyle(
      enableFeedback: false,
      minimumSize: WidgetStatePropertyAll(Size(32, 32)),
      padding: WidgetStatePropertyAll(EdgeInsets.all(6)),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.standard,
    );
    if (MediaQuery.textScalerOf(context).scale(14) > 19 ||
        MediaQuery.sizeOf(context).width < 360) {
      return IconButton(
        key: const ValueKey('attendance-history-button'),
        tooltip: busy ? '출결 처리가 끝나면 확인할 수 있어요' : '출결 내역',
        onPressed: busy ? null : open,
        color: palette.textSecondary,
        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
        style: iconStyle,
        icon: const Icon(Icons.history_rounded, size: 18),
      );
    }
    return Tooltip(
      message: busy ? '출결 처리가 끝나면 확인할 수 있어요' : '',
      child: TextButton.icon(
        key: const ValueKey('attendance-history-button'),
        onPressed: busy ? null : open,
        style: TextButton.styleFrom(
          enableFeedback: false,
          foregroundColor: palette.textSecondary,
          minimumSize: const Size(32, 32),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.standard,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          textStyle: Theme.of(context).textTheme.bodySmall?.copyWith(
            fontSize: 13,
            height: 1.3,
            fontWeight: FontWeight.w500,
          ),
        ),
        iconAlignment: IconAlignment.end,
        icon: const Icon(Icons.chevron_right_rounded, size: 14),
        label: const Text('출결 내역'),
      ),
    );
  }
}

Future<void> showAttendanceRecords(
  BuildContext context,
  String userId, {
  AttendanceRecordsTab initialTab = AttendanceRecordsTab.school,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  container.invalidate(attendanceHistoryProvider(userId));
  final media = MediaQuery.of(context);
  final isSheet = media.size.width < 960;
  final view = UncontrolledProviderScope(
    container: container,
    child: AttendanceRecordsView(
      userId: userId,
      initialTab: initialTab,
      sheetPresentation: isSheet,
    ),
  );
  if (isSheet) {
    await showAppBottomSheet<void>(
      context: context,
      showDragHandle: media.size.height >= 600,
      builder: (modalContext) {
        final height = MediaQuery.sizeOf(modalContext).height;
        return FractionallySizedBox(
          heightFactor: height < 600 ? 1 : 0.85,
          child: view,
        );
      },
    );
  } else {
    await showAppDialog<void>(
      context: context,
      builder: (modalContext) {
        final height = MediaQuery.sizeOf(modalContext).height;
        return Dialog(
          constraints: const BoxConstraints(maxWidth: 640),
          insetPadding: const EdgeInsets.all(24),
          child: SizedBox(
            width: 640,
            height: (height * 0.85).clamp(0, 700).toDouble(),
            child: view,
          ),
        );
      },
    );
  }
}

class AttendanceRecordsView extends ConsumerStatefulWidget {
  const AttendanceRecordsView({
    super.key,
    required this.userId,
    this.initialTab = AttendanceRecordsTab.school,
    this.sheetPresentation = false,
  });
  final String userId;
  final AttendanceRecordsTab initialTab;
  final bool sheetPresentation;
  @override
  ConsumerState<AttendanceRecordsView> createState() =>
      _AttendanceRecordsViewState();
}

class _AttendanceRecordsViewState extends ConsumerState<AttendanceRecordsView> {
  late AttendanceRecordsTab _tab = widget.initialTab;
  late bool _schoolOpened = _tab == AttendanceRecordsTab.school;
  AttendanceCourse? _selectedCourse;
  AttendanceCourse? _requestFilter;

  void _showRequests(AttendanceCourse course) {
    ref.invalidate(attendanceHistoryProvider(widget.userId));
    setState(() {
      _tab = AttendanceRecordsTab.requests;
      _requestFilter = course;
    });
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(
      sessionControllerProvider.select(
        (state) => (isLoggedIn: state.isLoggedIn, userId: state.userId),
      ),
    );
    if (!session.isLoggedIn || session.userId != widget.userId) {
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
    final detailOpen =
        _tab == AttendanceRecordsTab.school && _selectedCourse != null;
    final isSheet = widget.sheetPresentation;
    final topInset = isSheet
        ? (MediaQuery.sizeOf(context).height >= 600 ? 0.0 : 8.0)
        : 16.0;
    final showCloseButton = !isSheet || MediaQuery.sizeOf(context).height < 600;
    return PopScope(
      canPop: !detailOpen,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && detailOpen) {
          setState(() => _selectedCourse = null);
        }
      },
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          isSheet ? 16 : 24,
          topInset,
          isSheet ? 16 : 24,
          16,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const ExcludeSemantics(
                  child: AppDialogIcon(Icons.history_rounded),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '출결 내역',
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                ),
                // Keep the header height and title width stable across tabs.
                SizedBox.square(
                  dimension: 48,
                  child: _tab == AttendanceRecordsTab.school
                      ? _SchoolRefreshButton(course: _selectedCourse)
                      : null,
                ),
                if (showCloseButton)
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, semanticLabel: '닫기'),
                  ),
              ],
            ),
            SizedBox(height: isSheet ? 8 : 12),
            AppSegmentedSelector<AttendanceRecordsTab>(
              items: AttendanceRecordsTab.values,
              selectedItem: _tab,
              labelOf: (tab) =>
                  tab == AttendanceRecordsTab.school ? '학교 출결' : '요청 기록',
              onSelected: (tab) => setState(() {
                _tab = tab;
                if (tab == AttendanceRecordsTab.school) _schoolOpened = true;
              }),
            ),
            const SizedBox(height: 12),
            if (_tab == AttendanceRecordsTab.requests && _requestFilter != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => setState(() => _requestFilter = null),
                  icon: const Icon(Icons.arrow_back_rounded, size: 18),
                  label: const Text('전체 요청 기록'),
                ),
              ),
            Expanded(
              child: IndexedStack(
                index: _tab.index,
                children: [
                  if (_schoolOpened)
                    _SchoolAttendanceView(
                      selectedCourse: _selectedCourse,
                      onSelected: (course) {
                        setState(() => _selectedCourse = course);
                        if (course != null) {
                          unawaited(
                            ref
                                .read(attendanceOverviewProvider.notifier)
                                .loadDetail(course),
                          );
                        }
                      },
                      onShowRequests: _showRequests,
                    )
                  else
                    const SizedBox.shrink(),
                  AttendanceHistoryView(
                    userId: widget.userId,
                    embedded: true,
                    courseFilter: _requestFilter,
                    compactSheet: widget.sheetPresentation,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SchoolAttendanceView extends ConsumerWidget {
  const _SchoolAttendanceView({
    required this.selectedCourse,
    required this.onSelected,
    required this.onShowRequests,
  });
  final AttendanceCourse? selectedCourse;
  final ValueChanged<AttendanceCourse?> onSelected;
  final ValueChanged<AttendanceCourse> onShowRequests;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette =
        Theme.of(context).extension<HongikPalette>() ?? HongikPalette.light;
    final overview = ref.watch(attendanceOverviewProvider);
    final controller = ref.read(attendanceOverviewProvider.notifier);
    final course = selectedCourse;
    final detail =
        overview.details[course?.key.id] ??
        const AsyncLoading<SchoolAttendanceDetail>();
    final busy =
        ref.watch(attendanceProvider.select((state) => state.isBusy)) ||
        ref.watch(sessionControllerProvider.select((state) => state.isLoading));
    return AppContentFade(
      changeKey: course?.key.id,
      duration: const Duration(milliseconds: 120),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (course != null)
            Row(
              children: [
                IconButton(
                  icon: const Icon(
                    Icons.arrow_back_rounded,
                    semanticLabel: '과목 목록',
                  ),
                  onPressed: () => onSelected(null),
                ),
                Expanded(
                  child: KeepWordsText(
                    course.name,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                if (overview.staleDetails.contains(course.key.id))
                  CompactWarningIcon(
                    message: '새 출결표를 불러오지 못해 이전 정보를 보여드려요. 눌러서 다시 시도해요.',
                    semanticLabel: '새 출결표를 불러오지 못해 이전 정보를 보여드려요. 다시 시도',
                    onRetry:
                        busy ||
                            overview.refreshingDetails.contains(course.key.id)
                        ? null
                        : () => unawaited(
                            controller.loadDetail(course, refresh: true),
                          ),
                  ),
              ],
            ),
          Expanded(
            child: AppContentFade(
              // 과목을 바꿀 때는 바깥 페이드만 실행한다.
              key: ValueKey(course?.key.id),
              changeKey: course == null
                  ? overview.courses.isLoading
                  : detail.isLoading,
              duration: const Duration(milliseconds: 120),
              child: course == null
                  ? overview.courses.when(
                      skipLoadingOnRefresh: false,
                      loading: () => const ContentLoadingSkeleton(itemCount: 3),
                      error: (error, _) => _OverviewError(
                        error: error,
                        onRetry: () => controller.loadCourses(refresh: true),
                      ),
                      data: (courses) {
                        if (courses.isEmpty) {
                          return const ContentStateMessage(
                            icon: Icons.school_outlined,
                            title: '수강과목이 없어요',
                          );
                        }
                        return ListView.separated(
                          key: const PageStorageKey('attendance-courses'),
                          itemCount: courses.length,
                          separatorBuilder: (_, index) =>
                              const Divider(height: 1),
                          itemBuilder: (_, index) {
                            final item = courses[index];
                            final detailState = overview.details[item.key.id];
                            final detail = detailState?.asData?.value;
                            final status =
                                overview.refreshingCourses ||
                                    overview.refreshingDetails.contains(
                                      item.key.id,
                                    )
                                ? '출결표 확인 중'
                                : detail != null
                                ? overview.staleDetails.contains(item.key.id)
                                      ? '갱신 실패 · 이전 정보'
                                      : detail.isPublished
                                      ? null
                                      : '출결표 비공개'
                                : detailState?.hasError == true ||
                                      overview.courseRefreshFailed
                                ? '출결표 확인 실패'
                                : '출결표 확인 중';
                            final tally = detail?.isPublished == true
                                ? detail!.tally
                                : null;
                            final issues = [
                              if ((tally?.late ?? 0) > 0)
                                ('지각 ${tally!.late}', palette.warning),
                              if ((tally?.absent ?? 0) > 0)
                                (
                                  '결석 ${tally!.absent}',
                                  Theme.of(context).colorScheme.error,
                                ),
                            ];
                            return ListTile(
                              key: ValueKey('attendance-course-${item.key.id}'),
                              contentPadding: EdgeInsets.zero,
                              title: KeepWordsText(
                                item.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text.rich(
                                TextSpan(
                                  text: [
                                    item.key.termLabel,
                                    item.codeLabel,
                                    ?status,
                                  ].join(' · '),
                                  children: [
                                    for (final (label, color) in issues) ...[
                                      const TextSpan(text: ' · '),
                                      TextSpan(
                                        text: label,
                                        style: TextStyle(
                                          color: color,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              trailing: const Icon(Icons.chevron_right_rounded),
                              onTap: busy ? null : () => onSelected(item),
                            );
                          },
                        );
                      },
                    )
                  : detail.when(
                      skipLoadingOnRefresh: false,
                      loading: () => const ContentLoadingSkeleton(itemCount: 3),
                      error: (error, _) => _OverviewError(
                        error: error,
                        onRetry: () =>
                            controller.loadDetail(course, refresh: true),
                      ),
                      data: (detail) => _SchoolAttendanceDetailView(
                        detail: detail,
                        onShowRequests: () => onShowRequests(course),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SchoolRefreshButton extends ConsumerWidget {
  const _SchoolRefreshButton({required this.course});

  final AttendanceCourse? course;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final courseId = course?.key.id;
    final status = ref.watch(
      attendanceOverviewProvider.select(
        (overview) => (
          value: courseId == null
              ? overview.courses
              : overview.details[courseId],
          refreshing: courseId == null
              ? overview.refreshingCourses
              : overview.refreshingDetails.contains(courseId),
        ),
      ),
    );
    final controller = ref.read(attendanceOverviewProvider.notifier);
    final busy =
        ref.watch(attendanceProvider.select((state) => state.isBusy)) ||
        ref.watch(sessionControllerProvider.select((state) => state.isLoading));
    final value = status.value;
    final refreshing = status.refreshing;

    return Semantics(
      container: true,
      label: '학교 출결 새로고침',
      child: IconButton(
        onPressed: busy || refreshing || value?.isLoading == true
            ? null
            : () {
                if (course == null) {
                  unawaited(controller.loadCourses(refresh: true));
                } else {
                  unawaited(controller.loadDetail(course!, refresh: true));
                }
              },
        enableFeedback: false,
        icon: refreshing && value?.hasValue == true
            ? const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.refresh_rounded),
      ),
    );
  }
}

class _OverviewError extends StatelessWidget {
  const _OverviewError({required this.error, required this.onRetry});
  final Object error;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => ContentStateMessage(
    icon: Icons.error_outline_rounded,
    title: '학교 출결을 확인하지 못했어요',
    message: error is AttendanceOverviewException
        ? (error as AttendanceOverviewException).message
        : '잠시 후 다시 시도해 주세요.',
    tone: ContentStateTone.error,
    actionLabel: '다시 시도',
    onAction: onRetry,
  );
}

class _SchoolAttendanceDetailView extends StatelessWidget {
  const _SchoolAttendanceDetailView({
    required this.detail,
    required this.onShowRequests,
  });
  final SchoolAttendanceDetail detail;
  final VoidCallback onShowRequests;
  @override
  Widget build(BuildContext context) {
    if (!detail.isPublished) {
      return ContentStateMessage(
        icon: Icons.lock_outline_rounded,
        title: '학교에서 출결표를 공개하지 않았어요',
        actionLabel: '이 과목의 요청 기록 보기',
        actionIcon: Icons.history_rounded,
        onAction: onShowRequests,
      );
    }
    if (detail.entries.isEmpty) {
      return const ContentStateMessage(
        icon: Icons.event_note_outlined,
        title: '아직 학교 출결 내역이 없어요',
      );
    }
    return SchoolAttendanceTable(
      key: ValueKey(detail.course.key.id),
      detail: detail,
    );
  }
}
