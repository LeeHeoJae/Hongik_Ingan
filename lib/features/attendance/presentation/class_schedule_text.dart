import 'package:hongik_ingan/core/theme/color.dart';
import 'package:hongik_ingan/features/attendance/domain/class_period.dart';
import 'package:material_ui/material_ui.dart';

/// When on one line, then the class with its room. The class name stands out.
class ClassScheduleText extends StatelessWidget {
  const ClassScheduleText(
    this.schedule, {
    super.key,
    this.style,
    this.nameStyle = const TextStyle(fontWeight: FontWeight.w700),
    this.maxLines,
    this.lineGap = 0,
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
    final room = schedule.room;
    final effectiveStyle = style?.copyWith(color: palette.textSecondary);
    final classSpan = [
      TextSpan(
        text: schedule.name,
        style: nameStyle.copyWith(color: theme.colorScheme.onSurface),
      ),
      if (room != null) TextSpan(text: '  $room'),
    ];
    if (lineGap > 0 && maxLines == null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(schedule.when, style: effectiveStyle),
          SizedBox(height: lineGap),
          Text.rich(TextSpan(children: classSpan), style: effectiveStyle),
        ],
      );
    }
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: '${schedule.when}\n'),
          ...classSpan,
        ],
      ),
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
      style: effectiveStyle,
    );
  }
}
