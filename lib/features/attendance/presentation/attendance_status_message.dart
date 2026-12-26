import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:hongik_ingan/core/presentation/app_motion.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_animated_switcher.dart';
import 'package:hongik_ingan/core/presentation/widgets/feature_hint_tooltip.dart';
import 'package:hongik_ingan/core/presentation/widgets/keep_words_text.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:hongik_ingan/features/attendance/domain/class_period.dart';

import 'class_schedule_text.dart';

/// A persistent status slot shared by login and attendance.
class AttendanceStatusMessage extends StatelessWidget {
  const AttendanceStatusMessage({
    super.key,
    required this.title,
    this.icon,
    this.description,
    this.schedule,
    this.onScheduleTap,
    this.trailing,
    this.isError = false,
    this.isReady = false,
    this.isProminent = false,
  });

  final String title;
  final IconData? icon;
  final String? description;

  /// Laid out line by line in place of [description], which still reads it out.
  final ClassSchedule? schedule;

  /// Opens the weekly timetable when [schedule] is tapped.
  final VoidCallback? onScheduleTap;

  /// Small control at the end of the title line, or below it with large text.
  final Widget? trailing;
  final bool isError;
  final bool isReady;

  /// Makes the status the main line of a card that has no lecture to show.
  final bool isProminent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final large = MediaQuery.sizeOf(context).width >= 600;
    final color = isError
        ? theme.colorScheme.error
        : isReady
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurface;
    final titleSize = !isProminent
        ? 16.0
        : large
        ? 26.0
        : 20.0;
    final titleStyle = theme.textTheme.bodyMedium!.copyWith(
      fontSize: titleSize,
      color: color,
      fontWeight: FontWeight.w700,
      height: 1.4,
    );
    final descriptionStyle = theme.textTheme.bodyMedium!.copyWith(
      fontSize: large ? 16 : 15,
      color: isError ? theme.colorScheme.error : theme.colorScheme.onSurface,
      fontWeight: FontWeight.w500,
      height: 1.4,
    );
    final iconSize = isProminent && large ? 26.0 : 20.0;
    final icon = this.icon;
    final detail = description?.trim().isNotEmpty ?? false ? description : null;
    final headingRow = Row(
      key: ValueKey((title, isReady, isError, isProminent, icon)),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (icon != null) ...[
          SizedBox(
            // Centered on the first line when the title wraps.
            height: MediaQuery.textScalerOf(context).scale(titleSize) * 1.4,
            child: Icon(icon, size: iconSize, color: color),
          ),
          const SizedBox(width: 8),
        ],
        Flexible(child: KeepWordsText(title, style: titleStyle)),
      ],
    );
    final heading = LayoutBuilder(
      builder: (context, constraints) => AppAnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        switchInCurve: const Interval(0.4, 1.0, curve: Curves.easeOutCubic),
        switchOutCurve: const Interval(0.65, 1.0, curve: Curves.easeInCubic),
        layoutBuilder: constraints.maxWidth.isFinite
            ? AppAnimatedSwitcher.layoutForCurrentChild(constraints.maxWidth)
            : (current, previous) => Stack(
                alignment: Alignment.centerLeft,
                children: [...previous, ?current],
              ),
        child: headingRow,
      ),
    );
    final trailing = this.trailing;
    final schedule = this.schedule;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (trailing == null)
          _announce(detail, heading)
        else if (MediaQuery.textScalerOf(context).scale(14) > 19) ...[
          _announce(detail, heading),
          Align(alignment: Alignment.centerLeft, child: trailing),
        ] else
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: _announce(detail, heading),
                ),
              ),
              const SizedBox(width: 8),
              trailing,
            ],
          ),
        if (detail != null)
          Padding(
            padding: EdgeInsets.only(
              left: icon == null ? 0 : iconSize + 8,
              top: isProminent ? 10 : 2,
            ),
            child: TweenAnimationBuilder<double>(
              key: ValueKey(detail),
              tween: Tween(begin: 0, end: 1),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : AppMotion.contentDuration,
              builder: (context, opacity, child) =>
                  Opacity(opacity: opacity, child: child),
              child: schedule == null
                  ? ExcludeSemantics(
                      child: KeepWordsText(detail, style: descriptionStyle),
                    )
                  : _buildSchedule(
                      context,
                      schedule,
                      detail,
                      descriptionStyle,
                      large,
                    ),
            ),
          ),
      ],
    );
  }

  Widget _buildSchedule(
    BuildContext context,
    ClassSchedule schedule,
    String detail,
    TextStyle descriptionStyle,
    bool large,
  ) {
    final palette =
        Theme.of(context).extension<HongikPalette>() ?? HongikPalette.light;
    final content = ClassScheduleText(
      schedule,
      style: descriptionStyle.copyWith(
        fontSize: 13,
        fontWeight: FontWeight.w400,
      ),
      lineGap: 3,
      nameStyle: TextStyle(
        fontSize: large ? 16 : 15,
        fontWeight: FontWeight.w700,
      ),
    );
    final onTap = onScheduleTap;
    if (onTap == null) {
      return ExcludeSemantics(child: content);
    }
    const scheduleHintId = 'attendance_schedule_timetable';
    return Semantics(
      button: true,
      label: '$detail, 시간표 보기',
      child: ExcludeSemantics(
        child: Align(
          alignment: Alignment.centerLeft,
          child: FeatureHintTooltip(
            hintId: scheduleHintId,
            message: '누르면 주간 시간표를 볼 수 있어요',
            passiveMessage: '주간 시간표 보기',
            child: InkWell(
              onTap: () {
                unawaited(FeatureHintTooltip.markSeen(scheduleHintId));
                onTap();
              },
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(child: content),
                    const SizedBox(width: 6),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: palette.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _announce(String? detail, Widget child) => Semantics(
    container: true,
    liveRegion: true,
    label: detail == null ? title : '$title\n$detail',
    child: ExcludeSemantics(child: child),
  );
}
