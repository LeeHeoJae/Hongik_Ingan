import 'dart:async';
import 'dart:math' as math;

import 'package:hongik_ingan/core/presentation/widgets/app_dialog.dart';
import 'package:hongik_ingan/core/presentation/widgets/keep_words_text.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/class_period.dart';

const _weekdayLabels = ['월', '화', '수', '목', '금', '토', '일'];
const _periodMinutes = 50;
const _hourRowHeight = 76.0;
const _hourColumnWidth = 26.0;

const _lightCourseColors = [
  Color(0xFFEAF2FF), // blue
  Color(0xFFE3F3ED), // green
  Color(0xFFFFF0DB), // orange
  Color(0xFFF2EBFA), // purple
  Color(0xFFFCE8EC), // rose
  Color(0xFFE4F2F6), // teal
];

const _darkCourseColors = [
  Color(0xFF233247),
  Color(0xFF1F362E),
  Color(0xFF3A2E20),
  Color(0xFF312840),
  Color(0xFF3B262B),
  Color(0xFF1F3338),
];

Future<void> showTimetableSheet(
  BuildContext context,
  List<ClassPeriod> periods,
  DateTime campusNow,
) async {
  final media = MediaQuery.of(context);
  final isSheet = media.size.width < 960;
  final view = _TimetableSheetView(
    periods: periods,
    campusNow: campusNow,
    sheetPresentation: isSheet,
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
            height: (height * 0.8).clamp(0, 640).toDouble(),
            child: view,
          ),
        );
      },
    );
  }
}

class _TimetableSheetView extends StatefulWidget {
  const _TimetableSheetView({
    required this.periods,
    required this.campusNow,
    required this.sheetPresentation,
  });

  final List<ClassPeriod> periods;
  final DateTime campusNow;
  final bool sheetPresentation;

  @override
  State<_TimetableSheetView> createState() => _TimetableSheetViewState();
}

class _TimetableSheetViewState extends State<_TimetableSheetView> {
  String? _selectedDetail;
  Timer? _hideTimer;

  void _showDetail(String detail) {
    _hideTimer?.cancel();
    setState(() => _selectedDetail = detail);
    _hideTimer = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _selectedDetail = null);
    });
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isSheet = widget.sheetPresentation;
    final topInset = isSheet && MediaQuery.sizeOf(context).height >= 600
        ? 4.0
        : 16.0;
    final horizontalPad = isSheet ? 16.0 : 24.0;
    final showCloseButton = !isSheet || MediaQuery.sizeOf(context).height < 600;
    final selectedDetail = _selectedDetail;
    return Padding(
      padding: EdgeInsets.only(top: topInset, bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: horizontalPad),
            child: Row(
              children: [
                const ExcludeSemantics(
                  child: AppDialogIcon(Icons.calendar_today_rounded),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '시간표',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (showCloseButton) ...[
                  const SizedBox(width: 4),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, semanticLabel: '닫기'),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Stack(
              children: [
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: isSheet ? 8 : 24),
                  child: _WeeklyTimetableGrid(
                    periods: widget.periods,
                    campusNow: widget.campusNow,
                    onSelectBlock: _showDetail,
                  ),
                ),
                Positioned(
                  left: horizontalPad,
                  right: horizontalPad,
                  bottom: 8,
                  child: IgnorePointer(
                    ignoring: selectedDetail == null,
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      child: selectedDetail == null
                          ? const SizedBox.shrink()
                          : Semantics(
                              key: ValueKey(selectedDetail),
                              liveRegion: true,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  _hideTimer?.cancel();
                                  setState(() => _selectedDetail = null);
                                },
                                child: Center(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: theme.colorScheme.inverseSurface,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 10,
                                      ),
                                      child: KeepWordsText(
                                        selectedDetail,
                                        textAlign: TextAlign.center,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w500,
                                              color: theme
                                                  .colorScheme
                                                  .onInverseSurface,
                                            ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TimetableBlock {
  const _TimetableBlock({
    required this.weekday,
    required this.startMinute,
    required this.endMinute,
    required this.name,
    required this.room,
  });

  final int weekday;
  final int startMinute;
  final int endMinute;
  final String name;
  final String? room;
}

class _WeeklyTimetableGrid extends StatelessWidget {
  const _WeeklyTimetableGrid({
    required this.periods,
    required this.campusNow,
    required this.onSelectBlock,
  });

  final List<ClassPeriod> periods;
  final DateTime campusNow;
  final ValueChanged<String> onSelectBlock;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = theme.extension<HongikPalette>() ?? HongikPalette.light;
    final blocks = _mergeBlocks(periods);
    if (blocks.isEmpty) {
      return Center(
        child: Text(
          '표시할 시간표가 없어요.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: palette.textSecondary,
          ),
        ),
      );
    }

    final maxWeekday = math.max(
      DateTime.friday,
      blocks.map((b) => b.weekday).reduce(math.max),
    );
    final weekdays = List<int>.generate(maxWeekday, (i) => i + 1);
    final nowMinutes = campusNow.hour * 60 + campusNow.minute;
    final minHour = blocks.map((b) => b.startMinute ~/ 60).reduce(math.min);
    final lastClassHour = blocks
        .map((b) => (b.endMinute - 1) ~/ 60)
        .reduce(math.max);
    final maxHour =
        nowMinutes >= (lastClassHour + 1) * 60 &&
            nowMinutes <= (lastClassHour + 2) * 60
        ? lastClassHour + 1
        : lastClassHour;
    final hourCount = maxHour - minHour + 1;
    // 큰 글자에서도 시각과 과목명이 잘리지 않도록 칸을 글자와 함께 키운다.
    final textScale = math.max(
      1.0,
      MediaQuery.textScalerOf(context).scale(14) / 14,
    );
    final hourRowHeight = _hourRowHeight * textScale;
    final hourColumnWidth = _hourColumnWidth * textScale;
    final gridHeight = hourCount * hourRowHeight;

    final courseNames = blocks.map((b) => b.name).toSet().toList()..sort();
    final isDark = theme.brightness == Brightness.dark;
    final courseColors = isDark ? _darkCourseColors : _lightCourseColors;
    final currentBlock = _findCurrentBlock(
      blocks,
      campusNow.weekday,
      nowMinutes,
    );

    final borderColor = palette.cardOutline;
    final todayColumnTint = theme.colorScheme.primary.withValues(
      alpha: isDark ? 0.08 : 0.04,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Sticky weekday header
        Row(
          children: [
            SizedBox(width: hourColumnWidth),
            for (final weekday in weekdays)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    _weekdayLabels[weekday - 1],
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 13,
                      fontWeight: weekday == campusNow.weekday
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: weekday == campusNow.weekday
                          ? theme.colorScheme.primary
                          : palette.textSecondary,
                    ),
                  ),
                ),
              ),
          ],
        ),
        Divider(height: 1, color: borderColor),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 16),
            child: SizedBox(
              height: gridHeight,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Hour labels
                  SizedBox(
                    width: hourColumnWidth,
                    child: Column(
                      children: [
                        for (var h = minHour; h <= maxHour; h++)
                          SizedBox(
                            height: hourRowHeight,
                            child: Align(
                              alignment: Alignment.topCenter,
                              child: Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  '$h',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontSize: 12,
                                    color: palette.textSecondary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  // Day columns with hour rules and blocks
                  for (final weekday in weekdays)
                    Expanded(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: weekday == campusNow.weekday
                              ? todayColumnTint
                              : null,
                          border: Border(
                            left: BorderSide(color: borderColor, width: 0.75),
                          ),
                        ),
                        child: Stack(
                          children: [
                            Column(
                              children: [
                                for (var i = 0; i < hourCount; i++)
                                  SizedBox(
                                    height: hourRowHeight,
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        border: i == 0
                                            ? null
                                            : Border(
                                                top: BorderSide(
                                                  color: borderColor,
                                                  width: 0.5,
                                                ),
                                              ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            for (final block in blocks.where(
                              (b) => b.weekday == weekday,
                            ))
                              _buildBlock(
                                context,
                                block,
                                minHour: minHour,
                                hourRowHeight: hourRowHeight,
                                isCurrent: identical(block, currentBlock),
                                tintColor:
                                    courseColors[courseNames.indexOf(
                                          block.name,
                                        ) %
                                        courseColors.length],
                              ),
                            // 수업 중에는 강조된 칸이 현재를 알려주므로 글자를 덮지 않게 뺀다.
                            if (currentBlock == null &&
                                weekday == campusNow.weekday &&
                                nowMinutes >= minHour * 60 &&
                                nowMinutes <= (maxHour + 1) * 60)
                              _buildNowLine(
                                context,
                                nowMinutes: nowMinutes,
                                minHour: minHour,
                                hourRowHeight: hourRowHeight,
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildNowLine(
    BuildContext context, {
    required int nowMinutes,
    required int minHour,
    required double hourRowHeight,
  }) {
    final color = Theme.of(context).colorScheme.error;
    final top = ((nowMinutes - minHour * 60) / 60.0) * hourRowHeight;
    return Positioned(
      top: top - 3.5,
      left: 0,
      right: 0,
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: Row(
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              Expanded(child: Container(height: 1.5, color: color)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBlock(
    BuildContext context,
    _TimetableBlock block, {
    required int minHour,
    required double hourRowHeight,
    required bool isCurrent,
    required Color tintColor,
  }) {
    final theme = Theme.of(context);
    final palette = theme.extension<HongikPalette>() ?? HongikPalette.light;
    final top = ((block.startMinute - minHour * 60) / 60.0) * hourRowHeight;
    final height = math.max(
      24.0,
      ((block.endMinute - block.startMinute) / 60.0) * hourRowHeight - 2,
    );
    final bgColor = isCurrent ? theme.colorScheme.primary : tintColor;
    final fgColor = isCurrent
        ? theme.colorScheme.onPrimary
        : theme.colorScheme.onSurface;
    final subColor = isCurrent
        ? theme.colorScheme.onPrimary.withValues(alpha: 0.85)
        : palette.textSecondary;
    final detailText = _formatBlockDetail(block);

    return Positioned(
      top: top + 1,
      left: 1.5,
      right: 1.5,
      height: height,
      child: Semantics(
        button: true,
        label: detailText,
        child: Material(
          color: bgColor,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => onSelectBlock(detailText),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Flexible(
                    child: KeepWordsText(
                      block.name,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 4,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11.5,
                        fontWeight: isCurrent
                            ? FontWeight.w700
                            : FontWeight.w600,
                        height: 1.2,
                        letterSpacing: -0.2,
                        color: fgColor,
                      ),
                    ),
                  ),
                  if (block.room != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      block.room!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 10.5,
                        height: 1.15,
                        color: subColor,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _formatBlockDetail(_TimetableBlock block) {
    final day = '${_weekdayLabels[block.weekday - 1]}요일';
    final range =
        '${_formatMinute(block.startMinute)}~${_formatMinute(block.endMinute)}';
    final room = block.room;
    return room == null
        ? '${block.name} · $day $range'
        : '${block.name} · $day $range · $room';
  }

  String _formatMinute(int totalMinutes) =>
      '${totalMinutes ~/ 60}:${(totalMinutes % 60).toString().padLeft(2, '0')}';

  List<_TimetableBlock> _mergeBlocks(List<ClassPeriod> periods) {
    final sorted = [...periods]
      ..sort((a, b) {
        final day = a.weekday.compareTo(b.weekday);
        return day != 0 ? day : a.startMinute.compareTo(b.startMinute);
      });
    final blocks = <_TimetableBlock>[];
    for (var i = 0; i < sorted.length; i++) {
      final first = sorted[i];
      var last = first;
      while (i + 1 < sorted.length &&
          sorted[i + 1].weekday == first.weekday &&
          sorted[i + 1].name == first.name &&
          sorted[i + 1].room == first.room &&
          sorted[i + 1].period == last.period + 1) {
        last = sorted[++i];
      }
      blocks.add(
        _TimetableBlock(
          weekday: first.weekday,
          startMinute: first.startMinute,
          endMinute: last.startMinute + _periodMinutes,
          name: first.name,
          room: first.room,
        ),
      );
    }
    return blocks;
  }

  _TimetableBlock? _findCurrentBlock(
    List<_TimetableBlock> blocks,
    int weekday,
    int nowMinutes,
  ) {
    for (final block in blocks) {
      if (block.weekday == weekday &&
          nowMinutes >= block.startMinute &&
          nowMinutes < block.endMinute) {
        return block;
      }
    }
    return null;
  }
}
