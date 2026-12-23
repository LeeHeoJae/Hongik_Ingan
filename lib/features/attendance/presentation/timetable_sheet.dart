import 'dart:math' as math;

import 'package:hongik_ingan/core/presentation/widgets/app_dialog.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/class_period.dart';

const _weekdayLabels = ['월', '화', '수', '목', '금', '토', '일'];
const _periodMinutes = 50;
const _hourRowHeight = 56.0;
const _hourColumnWidth = 36.0;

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
    await showModalBottomSheet<void>(
      context: context,
      sheetAnimationStyle: media.disableAnimations
          ? AnimationStyle.noAnimation
          : null,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: media.size.height >= 600,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (modalContext) {
        final height = MediaQuery.sizeOf(modalContext).height;
        return FractionallySizedBox(
          heightFactor: height < 600 ? 1 : 0.8,
          child: SafeArea(top: false, child: view),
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

class _TimetableSheetView extends StatelessWidget {
  const _TimetableSheetView({
    required this.periods,
    required this.campusNow,
    required this.sheetPresentation,
  });

  final List<ClassPeriod> periods;
  final DateTime campusNow;
  final bool sheetPresentation;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = theme.extension<HongikPalette>() ?? HongikPalette.light;
    final topInset =
        sheetPresentation && MediaQuery.sizeOf(context).height >= 600
        ? 4.0
        : 16.0;
    final todayLabel = '${_weekdayLabels[campusNow.weekday - 1]}요일';
    return Padding(
      padding: EdgeInsets.fromLTRB(
        sheetPresentation ? 16 : 24,
        topInset,
        sheetPresentation ? 16 : 24,
        16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const ExcludeSemantics(
                child: AppDialogIcon(Icons.calendar_today_rounded),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '시간표',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                '오늘 $todayLabel',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: palette.textSecondary,
                  fontSize: 13,
                ),
              ),
              if (!sheetPresentation) ...[
                const SizedBox(width: 4),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, semanticLabel: '닫기'),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _WeeklyTimetableGrid(periods: periods, campusNow: campusNow),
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
  const _WeeklyTimetableGrid({required this.periods, required this.campusNow});

  final List<ClassPeriod> periods;
  final DateTime campusNow;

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
    final minHour = blocks.map((b) => b.startMinute ~/ 60).reduce(math.min);
    final maxHour = blocks.map((b) => (b.endMinute - 1) ~/ 60).reduce(math.max);
    final hourCount = maxHour - minHour + 1;
    final gridHeight = hourCount * _hourRowHeight;

    final nowMinutes = campusNow.hour * 60 + campusNow.minute;
    final currentBlock = _findCurrentBlock(
      blocks,
      campusNow.weekday,
      nowMinutes,
    );
    final nextBlock = currentBlock == null
        ? _findNextBlock(blocks, campusNow.weekday, nowMinutes)
        : null;

    final borderColor = palette.cardOutline;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Sticky weekday header
        Row(
          children: [
            const SizedBox(width: _hourColumnWidth),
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
            child: SizedBox(
              height: gridHeight,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Hour labels
                  SizedBox(
                    width: _hourColumnWidth,
                    child: Column(
                      children: [
                        for (var h = minHour; h <= maxHour; h++)
                          SizedBox(
                            height: _hourRowHeight,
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
                                    height: _hourRowHeight,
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
                                isCurrent: identical(block, currentBlock),
                                isNext: identical(block, nextBlock),
                              ),
                            if (weekday == campusNow.weekday &&
                                nowMinutes >= minHour * 60 &&
                                nowMinutes <= (maxHour + 1) * 60)
                              _buildNowLine(
                                context,
                                nowMinutes: nowMinutes,
                                minHour: minHour,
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
  }) {
    final color = Theme.of(context).colorScheme.error;
    final top = ((nowMinutes - minHour * 60) / 60.0) * _hourRowHeight;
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
    required bool isCurrent,
    required bool isNext,
  }) {
    final theme = Theme.of(context);
    final palette = theme.extension<HongikPalette>() ?? HongikPalette.light;
    final top = ((block.startMinute - minHour * 60) / 60.0) * _hourRowHeight;
    final height = math.max(
      24.0,
      ((block.endMinute - block.startMinute) / 60.0) * _hourRowHeight - 2,
    );
    final bgColor = isCurrent
        ? theme.colorScheme.primary
        : palette.cardSurfaceMuted;
    final fgColor = isCurrent
        ? theme.colorScheme.onPrimary
        : theme.colorScheme.onSurface;
    final subColor = isCurrent
        ? theme.colorScheme.onPrimary.withValues(alpha: 0.85)
        : palette.textSecondary;

    return Positioned(
      top: top + 1,
      left: 2,
      right: 2,
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(8),
          border: isNext
              ? Border.all(color: theme.colorScheme.primary, width: 1.5)
              : null,
        ),
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: SingleChildScrollView(
            physics: const NeverScrollableScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  block.name,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 12,
                    fontWeight: isCurrent || isNext
                        ? FontWeight.w700
                        : FontWeight.w600,
                    height: 1.2,
                    color: fgColor,
                  ),
                ),
                if (block.room != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    block.room!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 11,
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
    );
  }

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

  _TimetableBlock? _findNextBlock(
    List<_TimetableBlock> blocks,
    int weekday,
    int nowMinutes,
  ) {
    int daysAhead(_TimetableBlock b) => (b.weekday - weekday) % 7;
    final ordered = [...blocks]
      ..sort((a, b) {
        final days = daysAhead(a) - daysAhead(b);
        return days != 0 ? days : a.startMinute.compareTo(b.startMinute);
      });
    for (final block in ordered) {
      if (daysAhead(block) > 0 || nowMinutes < block.startMinute) {
        return block;
      }
    }
    return ordered.firstOrNull;
  }
}
