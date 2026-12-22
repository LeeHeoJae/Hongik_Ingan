import 'package:material_ui/material_ui.dart';
import 'package:hongik_ingan/core/presentation/app_motion.dart';
import 'package:hongik_ingan/features/attendance/domain/class_period.dart';

import 'class_schedule_text.dart';

/// A persistent status slot shared by login and attendance.
class AttendanceStatusMessage extends StatelessWidget {
  const AttendanceStatusMessage({
    super.key,
    required this.title,
    required this.icon,
    this.description,
    this.schedule,
    this.trailing,
    this.isError = false,
    this.isReady = false,
    this.isProminent = false,
  });

  final String title;
  final IconData icon;
  final String? description;

  /// Laid out line by line in place of [description], which still reads it out.
  final ClassSchedule? schedule;

  /// Small control at the end of the title line. It wraps when it is long.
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
    final detail = description?.trim().isNotEmpty ?? false ? description : null;
    final heading = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          // Centered on the first line when the title wraps.
          height: MediaQuery.textScalerOf(context).scale(titleSize) * 1.4,
          child: Icon(icon, size: iconSize, color: color),
        ),
        const SizedBox(width: 8),
        Flexible(child: Text(title, style: titleStyle)),
      ],
    );
    final trailing = this.trailing;
    final schedule = this.schedule;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (trailing == null)
          _announce(detail, heading)
        else
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [_announce(detail, heading), trailing],
          ),
        if (detail != null)
          Padding(
            padding: EdgeInsets.only(
              left: iconSize + 8,
              top: isProminent ? 8 : 2,
            ),
            child: ExcludeSemantics(
              // The card moves to its new height; the text only fades in.
              child: TweenAnimationBuilder<double>(
                key: ValueKey(detail),
                tween: Tween(begin: 0, end: 1),
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : AppMotion.contentDuration,
                builder: (context, opacity, child) =>
                    Opacity(opacity: opacity, child: child),
                child: schedule == null
                    ? Text(detail, style: descriptionStyle)
                    : ClassScheduleText(
                        schedule,
                        style: descriptionStyle,
                        lineGap: 2,
                        nameStyle: TextStyle(
                          fontSize: large ? 18 : 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _announce(String? detail, Widget child) => Semantics(
    container: true,
    liveRegion: true,
    label: detail == null ? title : '$title\n$detail',
    child: ExcludeSemantics(child: child),
  );
}
