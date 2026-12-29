import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_dialog.dart';
import 'package:hongik_ingan/core/presentation/widgets/debug_build_badge.dart';
import 'package:hongik_ingan/core/presentation/widgets/feature_hint_tooltip.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:hongik_ingan/core/time/campus_clock.dart';
import 'package:hongik_ingan/features/app_install/application/app_install_controller.dart';
import 'package:hongik_ingan/features/auth/application/session_controller.dart';
import 'package:hongik_ingan/features/seat/application/seat_assignment_provider.dart';
import 'package:hongik_ingan/features/student_card/application/student_card_provider.dart';
import 'package:hongik_ingan/features/update/domain/update_check_result.dart';
import 'package:hongik_ingan/features/update/domain/update_info.dart';
import 'package:hongik_ingan/features/update/presentation/update_dialog.dart';
import 'package:material_ui/material_ui.dart';

import '../application/attendance_controller.dart';
import '../application/timetable_provider.dart';
import '../data/timetable_service.dart';
import '../domain/timetable_term.dart';
import 'attendance_test_environment.dart';

/// DEBUG 버전 표시를 누르면 개발용 도구 바텀시트를 연다.
class DebugTools extends StatelessWidget {
  const DebugTools({super.key});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: const ValueKey('debug-tools-toggle'),
      borderRadius: BorderRadius.circular(8),
      onTap: () => _showDebugToolsSheet(context),
      child: const DebugBuildBadge(),
    );
  }
}

Future<void> _showDebugToolsSheet(BuildContext hostContext) {
  return showAppBottomSheet<void>(
    context: hostContext,
    builder: (sheetContext) => _DebugToolsSheet(
      onPreviewUpdateDialog: () {
        Navigator.of(sheetContext).pop();
        if (!hostContext.mounted) return;
        unawaited(
          showAppDialog<void>(
            context: hostContext,
            builder: (_) => UpdateDialog(
              currentVersion: '1.0.0',
              result: const UpdateCheckResult.available(
                UpdateInfo(
                  currentVersion: '1.0.0',
                  latestVersion: '1.1.0',
                  updateUrl: 'https://example.com',
                  notice: '디버그 미리보기용 업데이트 안내 문구예요.\n• 안정성 개선\n• 화면 표시 보완',
                ),
              ),
              onRetry: () {},
            ),
          ),
        );
      },
      onPreviewFeatureHints: () {
        Navigator.of(sheetContext).pop();
        // 바텀시트 닫힘 전환이 끝난 뒤 현재 화면의 힌트 툴팁을 띄운다.
        Timer(const Duration(milliseconds: 250), () {
          if (hostContext.mounted) {
            FeatureHintTooltip.replayVisible();
          }
        });
      },
    ),
  );
}

enum _DebugClockPreset {
  auto('현재(자동)'),
  inClass('수업 중'),
  evening('저녁'),
  weekend('주말');

  const _DebugClockPreset(this.label);
  final String label;

  DateTime? resolve(DateTime base) => switch (this) {
    _DebugClockPreset.auto => null,
    _DebugClockPreset.inClass => _nextWeekdayAt(base, 10, 20),
    _DebugClockPreset.evening => _nextWeekdayAt(base, 19, 30),
    _DebugClockPreset.weekend => _saturdayAt(base, 14, 0),
  };

  static DateTime _nextWeekdayAt(DateTime base, int hour, int minute) {
    var day = DateTime(base.year, base.month, base.day, hour, minute);
    while (day.weekday >= DateTime.saturday) {
      day = day.add(const Duration(days: 1));
    }
    return day;
  }

  static DateTime _saturdayAt(DateTime base, int hour, int minute) {
    final daysUntilSaturday = (DateTime.saturday - base.weekday) % 7;
    return DateTime(
      base.year,
      base.month,
      base.day + daysUntilSaturday,
      hour,
      minute,
    );
  }
}

class _DebugToolsSheet extends ConsumerStatefulWidget {
  const _DebugToolsSheet({
    required this.onPreviewUpdateDialog,
    required this.onPreviewFeatureHints,
  });

  final VoidCallback onPreviewUpdateDialog;
  final VoidCallback onPreviewFeatureHints;

  @override
  ConsumerState<_DebugToolsSheet> createState() => _DebugToolsSheetState();
}

class _DebugToolsSheetState extends ConsumerState<_DebugToolsSheet> {
  OverlayEntry? _toastEntry;
  Timer? _toastTimer;

  void _removeToast() {
    _toastTimer?.cancel();
    _toastTimer = null;
    _toastEntry?.remove();
    _toastEntry = null;
  }

  @override
  void dispose() {
    _removeToast();
    super.dispose();
  }

  void _setNotice(String message) {
    if (!mounted) return;
    _removeToast();
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    final snackTheme = Theme.of(context).snackBarTheme;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final bottomPadding = MediaQuery.viewPaddingOf(context).bottom;
    final entry = OverlayEntry(
      builder: (context) => Positioned(
        left: 16,
        right: 16,
        bottom: bottomPadding + 16,
        child: IgnorePointer(
          child: Align(
            alignment: Alignment.bottomCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: screenWidth >= 480 ? 320 : double.infinity,
              ),
              child: Material(
                key: const ValueKey('debug-tools-status'),
                color: snackTheme.backgroundColor,
                elevation: 6,
                shape:
                    snackTheme.shape ??
                    RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Text(
                    message,
                    style: snackTheme.contentTextStyle,
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    _toastEntry = entry;
    overlay.insert(entry);
    _toastTimer = Timer(const Duration(seconds: 2), _removeToast);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = theme.extension<HongikPalette>() ?? HongikPalette.light;
    final scenario = ref.watch(attendanceTestControllerProvider);
    final testController = ref.read(attendanceTestControllerProvider.notifier);
    final selectedTerm = ref.watch(debugTimetableTermProvider);
    final fixedTime = ref.watch(debugCampusTimeProvider);
    final session = ref.watch(
      sessionControllerProvider.select(
        (state) => (
          isLoggedIn: state.isLoggedIn,
          isLoading: state.isLoading,
          userId: state.userId,
        ),
      ),
    );
    final busy =
        session.isLoading ||
        ref.watch(attendanceProvider.select((state) => state.isBusy));
    final userId = session.isLoggedIn ? session.userId : null;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        key: const ValueKey('debug-tools-sheet'),
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '개발용 도구',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 16),
            _SectionTitle('출석 테스트 시나리오', palette: palette),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  key: const ValueKey('debug-attendance-off'),
                  label: const Text('끄기'),
                  selected: scenario == null,
                  onSelected: busy
                      ? null
                      : (_) => unawaited(testController.disable()),
                ),
                for (final item in AttendanceTestScenario.values)
                  ChoiceChip(
                    key: ValueKey('debug-attendance-${item.name}'),
                    label: Text(item.label),
                    selected: scenario == item,
                    onSelected: busy
                        ? null
                        : (_) => unawaited(testController.enable(item)),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            _SectionTitle('시간표 학기', palette: palette),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final term in [null, ...TimetableTerm.values])
                  ChoiceChip(
                    key: ValueKey('debug-term-${term?.name ?? 'auto'}'),
                    label: Text(term?.label ?? '기본(자동)'),
                    selected: selectedTerm == term,
                    onSelected: (_) => ref
                        .read(debugTimetableTermProvider.notifier)
                        .select(term),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            _SectionTitle('시각 고정', palette: palette),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final preset in _DebugClockPreset.values)
                  ChoiceChip(
                    key: ValueKey('debug-clock-${preset.name}'),
                    label: Text(preset.label),
                    selected: _matchesPreset(fixedTime, preset),
                    onSelected: (_) {
                      final next = preset.resolve(currentCampusTime());
                      ref.read(debugCampusTimeProvider.notifier).select(next);
                      _setNotice(
                        next == null
                            ? '실제 현재 시각을 사용해요.'
                            : '${preset.label} 시각으로 고정했어요.',
                      );
                    },
                  ),
              ],
            ),
            const SizedBox(height: 20),
            _SectionTitle('초기화', palette: palette),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  key: const ValueKey('debug-reset-seat-consent'),
                  onPressed: () => _runForUser(
                    userId,
                    () => ref
                        .read(seatAssignmentStoreProvider)
                        .clearNotice(userId!),
                    '좌석 배정 동의를 초기화했어요.',
                  ),
                  child: const Text('좌석 동의'),
                ),
                OutlinedButton(
                  key: const ValueKey('debug-reset-student-card-consent'),
                  onPressed: () => _runForUser(
                    userId,
                    () => ref
                        .read(studentCardDeviceStoreProvider)
                        .clearNotice(userId!),
                    '학생증 동의를 초기화했어요.',
                  ),
                  child: const Text('학생증 동의'),
                ),
                OutlinedButton(
                  key: const ValueKey('debug-reset-timetable-cache'),
                  onPressed: () => _runForUser(userId, () async {
                    await TimetableService.clear(userId!);
                    ref.invalidate(timetableProvider);
                  }, '시간표 캐시를 삭제했어요.'),
                  child: const Text('시간표 캐시'),
                ),
                OutlinedButton(
                  key: const ValueKey('debug-reset-seat-dismissed'),
                  onPressed: () => _runForUser(
                    userId,
                    () => ref
                        .read(seatAssignmentStoreProvider)
                        .clearDismissedAssignmentKey(userId!),
                    '닫은 좌석 카드를 복구했어요.',
                  ),
                  child: const Text('닫은 좌석 카드'),
                ),
                OutlinedButton(
                  key: const ValueKey('debug-reset-install-promo'),
                  onPressed: () {
                    unawaited(
                      ref
                          .read(appInstallControllerProvider.notifier)
                          .debugResetPromoDismissed()
                          .then((_) => _setNotice('설치 제안 숨김을 초기화했어요.')),
                    );
                  },
                  child: const Text('설치 제안 숨김'),
                ),
                OutlinedButton(
                  key: const ValueKey('debug-reset-feature-hints'),
                  onPressed: () {
                    unawaited(
                      FeatureHintTooltip.clearSeen().then(
                        (_) => _setNotice('힌트 툴팁 기록을 초기화했어요.'),
                      ),
                    );
                  },
                  child: const Text('힌트 툴팁'),
                ),
              ],
            ),
            const SizedBox(height: 20),
            _SectionTitle('미리보기', palette: palette),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  key: const ValueKey('debug-preview-update-dialog'),
                  onPressed: widget.onPreviewUpdateDialog,
                  icon: const Icon(Icons.system_update_rounded, size: 18),
                  label: const Text('업데이트 다이얼로그'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('debug-preview-feature-hints'),
                  onPressed: widget.onPreviewFeatureHints,
                  icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                  label: const Text('힌트 툴팁 보기'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  bool _matchesPreset(DateTime? fixedTime, _DebugClockPreset preset) {
    if (fixedTime == null) return preset == _DebugClockPreset.auto;
    return switch (preset) {
      _DebugClockPreset.auto => false,
      _DebugClockPreset.inClass =>
        fixedTime.weekday < DateTime.saturday &&
            fixedTime.hour == 10 &&
            fixedTime.minute == 20,
      _DebugClockPreset.evening =>
        fixedTime.weekday < DateTime.saturday &&
            fixedTime.hour == 19 &&
            fixedTime.minute == 30,
      _DebugClockPreset.weekend =>
        fixedTime.weekday == DateTime.saturday &&
            fixedTime.hour == 14 &&
            fixedTime.minute == 0,
    };
  }

  void _runForUser(
    String? userId,
    Future<void> Function() action,
    String doneMessage,
  ) {
    if (userId == null || userId.isEmpty) {
      _setNotice('로그인 후 사용할 수 있어요.');
      return;
    }
    unawaited(action().then((_) => _setNotice(doneMessage)));
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text, {required this.palette});

  final String text;
  final HongikPalette palette;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(context).textTheme.bodySmall
          ?.copyWith(color: palette.textSecondary, fontWeight: FontWeight.w600),
    );
  }
}
