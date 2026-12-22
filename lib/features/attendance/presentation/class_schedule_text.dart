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
  });

  final ClassSchedule schedule;
  final TextStyle? style;
  final TextStyle nameStyle;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = theme.extension<HongikPalette>() ?? HongikPalette.light;
    final room = schedule.room;
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: '${schedule.when}\n'),
          TextSpan(
            text: schedule.name,
            style: nameStyle.copyWith(color: theme.colorScheme.onSurface),
          ),
          if (room != null) TextSpan(text: '  $room'),
        ],
      ),
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
      style: style?.copyWith(color: palette.textSecondary),
    );
  }
}
