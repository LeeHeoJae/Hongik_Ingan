import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hongik_ingan/core/presentation/widgets/keep_words_text.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:hongik_ingan/core/time/campus_clock.dart';

import '../domain/attendance_overview.dart';
import '../domain/attendance_week_target.dart';

/// A read-only matrix with a fixed schedule header and week column.
class SchoolAttendanceTable extends ConsumerStatefulWidget {
  const SchoolAttendanceTable({super.key, required this.detail});

  final SchoolAttendanceDetail detail;

  @override
  ConsumerState<SchoolAttendanceTable> createState() =>
      _SchoolAttendanceTableState();
}

class _SchoolAttendanceTableState extends ConsumerState<SchoolAttendanceTable> {
  final _vertical = ScrollController();
  final _horizontal = ScrollController();
  final _heading = ScrollController(keepScrollOffset: false);
  bool _syncing = false;
  bool _positioned = false;
  late _AttendanceGrid _grid;
  Object? _metricsKey;
  double _cachedHeaderHeight = 44;
  List<double> _cachedRowHeights = const [];

  @override
  void initState() {
    super.initState();
    _grid = _AttendanceGrid(widget.detail.entries);
    _horizontal.addListener(() => _sync(_horizontal, _heading));
    _heading.addListener(() => _sync(_heading, _horizontal));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _sync(_horizontal, _heading);
      _centerTarget(animated: false);
      setState(() => _positioned = true);
    });
  }

  @override
  void didUpdateWidget(covariant SchoolAttendanceTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.detail != oldWidget.detail) {
      _grid = _AttendanceGrid(widget.detail.entries);
      _metricsKey = null;
    }
  }

  void _sync(ScrollController source, ScrollController target) {
    if (_syncing || !source.hasClients || !target.hasClients) return;
    _syncing = true;
    target.jumpTo(source.offset.clamp(0, target.position.maxScrollExtent));
    _syncing = false;
  }

  @override
  void dispose() {
    _vertical.dispose();
    _horizontal.dispose();
    _heading.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = theme.extension<HongikPalette>() ?? HongikPalette.light;
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    final statusStyle = theme.textTheme.bodyMedium!.copyWith(
      fontWeight: FontWeight.w600,
      height: 1.4,
    );
    final secondaryStyle = theme.textTheme.bodySmall!.copyWith(
      color: palette.textSecondary,
      height: 1.4,
    );
    final headingStyle = theme.textTheme.bodySmall!.copyWith(
      fontWeight: FontWeight.w600,
      height: 1.4,
    );
    final grid = _grid;
    final tally = widget.detail.tally;
    // Short, large-text screens keep the table usable; the course list
    // still shows the term and late and absent counts.
    final isShort = MediaQuery.sizeOf(context).height < scaler.scale(320);
    final showTally = tally.present + tally.late + tally.absent > 0 && !isShort;
    final now = ref.watch(campusClockProvider)();
    final target = attendanceWeekTarget(widget.detail, now);
    final currentWeek = target?.isCurrentWeek == true ? target!.week : null;
    final jumpLabel = target?.isCurrentWeek == false ? '최근 수업' : '이번 주';
    final jumpTooltip = target == null
        ? '이동할 강의 날짜가 없어요.'
        : '$jumpLabel(${target.week}주차)로 이동';
    void jump() {
      // Refresh the shortcut label if the campus date changed while open.
      setState(() {});
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _centerTarget(animated: true);
      });
    }

    final iconOnlyJump = scaler.scale(14) > 19;
    final jumpButton = iconOnlyJump
        ? IconButton(
            key: const ValueKey('attendance-week-jump'),
            onPressed: target == null ? null : jump,
            enableFeedback: false,
            icon: const Icon(Icons.my_location_rounded, size: 20),
          )
        : TextButton.icon(
            key: const ValueKey('attendance-week-jump'),
            onPressed: target == null ? null : jump,
            style: TextButton.styleFrom(enableFeedback: false),
            icon: const Icon(Icons.my_location_rounded, size: 18),
            label: Text(jumpLabel),
          );

    void ensureLayoutMetrics({
      required double columnWidth,
      required TextStyle headingStyle,
      required TextStyle statusStyle,
      required TextStyle secondaryStyle,
    }) {
      final key = (
        widget.detail,
        columnWidth,
        scaler,
        direction,
        headingStyle,
        statusStyle,
        secondaryStyle,
      );
      if (_metricsKey == key) return;
      _metricsKey = key;

      final maxWidth = columnWidth - 16;
      final heightCache = <(String, TextStyle), double>{};
      double textHeight(String value, TextStyle style) {
        return heightCache.putIfAbsent((value, style), () {
          final painter = TextPainter(
            text: TextSpan(text: value, style: style),
            textDirection: direction,
            textScaler: scaler,
          )..layout(maxWidth: maxWidth);
          final height = painter.height;
          painter.dispose();
          return height.ceilToDouble();
        });
      }

      _cachedHeaderHeight = grid.slots.fold<double>(44, (height, slot) {
        return math.max(
          height,
          textHeight(_scheduleLabel(slot.$1), headingStyle) + 16,
        );
      });
      _cachedRowHeights = [
        for (final week in grid.weeks)
          grid.slots.fold<double>(52, (height, slot) {
            final entry = grid.rows[week]?[slot];
            return math.max(
              height,
              entry == null
                  ? textHeight('정보 없음', secondaryStyle) + 20
                  : textHeight(entry.status, statusStyle) +
                        textHeight(
                          _dateLabel(entry.lectureLabel),
                          secondaryStyle,
                        ) +
                        26,
            );
          }),
      ];
      var offset = 0.0;
      _weekCenters = {
        for (var index = 0; index < grid.weeks.length; index++)
          grid.weeks[index]: () {
            final center = offset + _cachedRowHeights[index] / 2;
            offset += _cachedRowHeights[index];
            return center;
          }(),
      };
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                isShort
                    ? widget.detail.course.codeLabel
                    : '${widget.detail.course.key.termLabel} · ${widget.detail.course.codeLabel}',
                style: secondaryStyle,
              ),
            ),
            if (iconOnlyJump || target == null)
              Tooltip(message: jumpTooltip, child: jumpButton)
            else
              jumpButton,
          ],
        ),
        if (showTally)
          Semantics(
            label:
                '출석 ${tally.present}회, 지각 ${tally.late}회, 결석 ${tally.absent}회',
            excludeSemantics: true,
            child: Text.rich(
              key: const ValueKey('attendance-tally'),
              TextSpan(
                style: secondaryStyle,
                children: [
                  for (final (index, (label, count, color)) in [
                    ('출석', tally.present, palette.success),
                    ('지각', tally.late, palette.warning),
                    ('결석', tally.absent, theme.colorScheme.error),
                  ].indexed) ...[
                    if (index > 0) const TextSpan(text: ' · '),
                    TextSpan(text: '$label '),
                    TextSpan(
                      text: '$count',
                      style: statusStyle.copyWith(
                        fontSize: secondaryStyle.fontSize,
                        color: color,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        KeepWordsText('미입력은 결석을 뜻하지 않아요.', style: secondaryStyle),
        const SizedBox(height: 8),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final weekWidth = math.max(48.0, scaler.scale(32) + 16);
              final viewportWidth = math.max(
                1.0,
                constraints.maxWidth - weekWidth,
              );
              final columnWidth = math.max(
                scaler.scale(96),
                viewportWidth / grid.slots.length,
              );
              final contentWidth = columnWidth * grid.slots.length;
              ensureLayoutMetrics(
                columnWidth: columnWidth,
                headingStyle: headingStyle,
                statusStyle: statusStyle,
                secondaryStyle: secondaryStyle,
              );
              final headerHeight = _cachedHeaderHeight;
              final rowHeights = _cachedRowHeights;

              final table = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: Scrollbar(
                      controller: _horizontal,
                      thumbVisibility: contentWidth > viewportWidth,
                      trackVisibility: contentWidth > viewportWidth,
                      scrollbarOrientation: ScrollbarOrientation.bottom,
                      notificationPredicate: (notification) =>
                          notification.metrics.axis == Axis.horizontal,
                      child: Column(
                        children: [
                          ColoredBox(
                            color: palette.cardSurfaceMuted,
                            child: Row(
                              children: [
                                SizedBox(
                                  width: weekWidth,
                                  height: headerHeight,
                                  child: Center(
                                    child: Semantics(
                                      header: true,
                                      child: Text('주차', style: headingStyle),
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: _HorizontalEdgeFade(
                                    controller: _horizontal,
                                    enabled: contentWidth > viewportWidth,
                                    child: SingleChildScrollView(
                                      key: const ValueKey(
                                        'attendance-table-heading',
                                      ),
                                      controller: _heading,
                                      scrollDirection: Axis.horizontal,
                                      child: Row(
                                        children: [
                                          for (final slot in grid.slots)
                                            SizedBox(
                                              width: columnWidth,
                                              height: headerHeight,
                                              child: Center(
                                                child: Padding(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 8,
                                                      ),
                                                  child: Semantics(
                                                    header: true,
                                                    child: Text(
                                                      _scheduleLabel(slot.$1),
                                                      style: headingStyle,
                                                      textAlign:
                                                          TextAlign.center,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: Scrollbar(
                              controller: _vertical,
                              thumbVisibility: true,
                              notificationPredicate: (notification) =>
                                  notification.metrics.axis == Axis.vertical,
                              child: SingleChildScrollView(
                                key: PageStorageKey(
                                  'attendance-detail-${widget.detail.course.key.id}',
                                ),
                                controller: _vertical,
                                padding: const EdgeInsets.only(bottom: 12),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    ColoredBox(
                                      color: palette.cardSurfaceMuted,
                                      child: Column(
                                        children: [
                                          for (
                                            var index = 0;
                                            index < grid.weeks.length;
                                            index++
                                          )
                                            Container(
                                              key: ValueKey(
                                                'attendance-week-${grid.weeks[index]}',
                                              ),
                                              width: weekWidth,
                                              height: rowHeights[index],
                                              alignment: Alignment.center,
                                              decoration: BoxDecoration(
                                                color:
                                                    grid.weeks[index] ==
                                                        currentWeek
                                                    ? theme
                                                          .colorScheme
                                                          .primaryContainer
                                                    : null,
                                                border: Border(
                                                  bottom: BorderSide(
                                                    color: palette.cardOutline,
                                                  ),
                                                ),
                                              ),
                                              child: Semantics(
                                                label:
                                                    '${grid.weeks[index]}주차${grid.weeks[index] == currentWeek ? ', 이번 주' : ''}',
                                                excludeSemantics: true,
                                                child: Column(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Text(
                                                      '${grid.weeks[index]}주',
                                                      style: headingStyle,
                                                    ),
                                                    if (grid.weeks[index] ==
                                                        currentWeek)
                                                      Text(
                                                        '이번 주',
                                                        style: secondaryStyle,
                                                      ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    Expanded(
                                      child: _HorizontalEdgeFade(
                                        controller: _horizontal,
                                        enabled: contentWidth > viewportWidth,
                                        child: SingleChildScrollView(
                                          key: const PageStorageKey(
                                            'attendance-table-horizontal',
                                          ),
                                          controller: _horizontal,
                                          scrollDirection: Axis.horizontal,
                                          child: SizedBox(
                                            width: contentWidth,
                                            child: Column(
                                              children: [
                                                for (
                                                  var index = 0;
                                                  index < grid.weeks.length;
                                                  index++
                                                )
                                                  Row(
                                                    children: [
                                                      for (final slot
                                                          in grid.slots)
                                                        _cell(
                                                          grid.rows[grid
                                                              .weeks[index]]?[slot],
                                                          week:
                                                              grid.weeks[index],
                                                          slot: slot,
                                                          width: columnWidth,
                                                          height:
                                                              rowHeights[index],
                                                          statusStyle:
                                                              statusStyle,
                                                          secondaryStyle:
                                                              secondaryStyle,
                                                          palette: palette,
                                                        ),
                                                    ],
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
              return IgnorePointer(
                ignoring: !_positioned,
                child: Opacity(opacity: _positioned ? 1 : 0, child: table),
              );
            },
          ),
        ),
      ],
    );
  }

  Map<int, double> _weekCenters = {};

  void _centerTarget({required bool animated}) {
    if (!_vertical.hasClients || !_vertical.position.hasContentDimensions) {
      return;
    }
    final target = attendanceWeekTarget(
      widget.detail,
      ref.read(campusClockProvider)(),
    );
    final center = _weekCenters[target?.week];
    if (center == null) return;
    final position = _vertical.position;
    final offset = (center - position.viewportDimension / 2).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (animated && !MediaQuery.disableAnimationsOf(context)) {
      unawaited(
        _vertical.animateTo(
          offset,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        ),
      );
    } else {
      _vertical.jumpTo(offset);
    }
  }

  Widget _cell(
    SchoolAttendanceEntry? entry, {
    required int week,
    required (String, int) slot,
    required double width,
    required double height,
    required TextStyle statusStyle,
    required TextStyle secondaryStyle,
    required HongikPalette palette,
  }) {
    final theme = Theme.of(context);
    final color = switch (entry?.status) {
      '출석' => palette.success,
      '지각' => palette.warning,
      '결석' => theme.colorScheme.error,
      _ => theme.colorScheme.onSurface,
    };
    return Semantics(
      label: entry == null
          ? '$week주차, ${_scheduleLabel(slot.$1)}, 정보 없음'
          : '$week주차, ${_scheduleLabel(entry.schedule)}, ${entry.lectureLabel}, 출결 ${entry.status}',
      excludeSemantics: true,
      child: SizedBox(
        key: ValueKey('attendance-cell-$week-${slot.$1}-${slot.$2}'),
        width: width,
        height: height,
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: palette.cardOutline)),
          ),
          child: entry == null
              ? Text(
                  '정보 없음',
                  style: secondaryStyle,
                  textAlign: TextAlign.center,
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      entry.status,
                      style: statusStyle.copyWith(color: color),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _dateLabel(entry.lectureLabel),
                      style: secondaryStyle,
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

final _schedulePattern = RegExp(r'^([월화수목금토일])(\d+)$');
final _datePattern = RegExp(r'^\d{2}/\d{2}\([월화수목금토일]\)');

String _scheduleLabel(String value) {
  final match = _schedulePattern.firstMatch(value);
  return match == null ? value : '${match[1]} ${match[2]}교시';
}

String _dateLabel(String value) => _datePattern.stringMatch(value) ?? value;

class _AttendanceGrid {
  _AttendanceGrid(List<SchoolAttendanceEntry> entries) {
    final seen = <(String, int)>{};
    final occurrences = <int, Map<String, int>>{};
    for (final entry in entries) {
      final counts = occurrences.putIfAbsent(entry.week, () => {});
      final occurrence = counts.update(
        entry.schedule,
        (value) => value + 1,
        ifAbsent: () => 0,
      );
      final slot = (entry.schedule, occurrence);
      if (seen.add(slot)) slots.add(slot);
      (rows[entry.week] ??= {})[slot] = entry;
    }
    weeks.addAll(rows.keys.toList()..sort());
  }

  final slots = <(String, int)>[];
  final weeks = <int>[];
  final rows = <int, Map<(String, int), SchoolAttendanceEntry>>{};
}

class _HorizontalEdgeFade extends StatelessWidget {
  const _HorizontalEdgeFade({
    required this.controller,
    required this.enabled,
    required this.child,
  });

  final ScrollController controller;
  final bool enabled;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, child) {
        final position =
            controller.hasClients && controller.positions.length == 1
            ? controller.position
            : null;
        final fadeLeft =
            position != null && position.hasPixels && position.pixels > 0.5;
        final fadeRight =
            position == null ||
            !position.hasContentDimensions ||
            position.pixels < position.maxScrollExtent - 0.5;
        if (!fadeLeft && !fadeRight) return child!;
        return ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (bounds) {
            final edge = bounds.width <= 0
                ? 0.0
                : (20.0 / bounds.width).clamp(0.0, 0.18);
            return LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [
                fadeLeft ? Colors.transparent : Colors.black,
                Colors.black,
                Colors.black,
                fadeRight ? Colors.transparent : Colors.black,
              ],
              stops: [
                0.0,
                fadeLeft ? edge : 0.0,
                fadeRight ? 1.0 - edge : 1.0,
                1.0,
              ],
            ).createShader(bounds);
          },
          child: child,
        );
      },
      child: child,
    );
  }
}
