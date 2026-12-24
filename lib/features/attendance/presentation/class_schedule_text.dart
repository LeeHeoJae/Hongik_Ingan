import 'package:hongik_ingan/core/presentation/widgets/keep_words_text.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:hongik_ingan/features/attendance/domain/class_period.dart';
import 'package:material_ui/material_ui.dart';

/// Badge and class name on one line, then time range and room below.
class ClassScheduleText extends StatelessWidget {
  const ClassScheduleText(
    this.schedule, {
    super.key,
    this.style,
    this.nameStyle = const TextStyle(fontWeight: FontWeight.w700),
    this.maxLines,
    this.lineGap = 3,
  });

  final ClassSchedule schedule;
  final TextStyle? style;
  final TextStyle nameStyle;
  final int? maxLines;
  final double lineGap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = theme.extension<HongikPalette>() ?? HongikPalette.light;
    final metaStyle = style?.copyWith(color: palette.textSecondary);
    final badgeStyle = (style ?? theme.textTheme.bodyMedium!).copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      height: 1.0,
      color: theme.colorScheme.onSurface,
    );
    final resolvedNameStyle = (style ?? theme.textTheme.bodyMedium)
        ?.merge(nameStyle)
        .copyWith(color: theme.colorScheme.onSurface);
    final meta = [?schedule.time, ?schedule.room].join(' · ');
    final singleLine = maxLines != null;
    final titleRow = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: palette.cardSurfaceMuted,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
            child: Text(schedule.when, style: badgeStyle),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: KeepWordsText(
            schedule.name,
            maxLines: singleLine ? 1 : null,
            overflow: singleLine ? TextOverflow.ellipsis : null,
            style: resolvedNameStyle,
          ),
        ),
      ],
    );
    if (meta.isEmpty) return titleRow;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        titleRow,
        SizedBox(height: lineGap),
        Text(
          meta,
          maxLines: singleLine ? 1 : null,
          overflow: singleLine ? TextOverflow.ellipsis : null,
          style: metaStyle,
        ),
      ],
    );
  }
}
