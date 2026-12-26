import 'package:material_ui/material_ui.dart';
import 'package:hongik_ingan/core/theme/color.dart';

class StudentDashboard extends StatelessWidget {
  final String userId;
  final VoidCallback onLogout;
  final VoidCallback? onTimetable;

  const StudentDashboard({
    super.key,
    required this.userId,
    required this.onLogout,
    this.onTimetable,
  });

  @override
  Widget build(BuildContext context) {
    final palette =
        Theme.of(context).extension<HongikPalette>() ?? HongikPalette.light;
    final displayUserId = userId.toUpperCase();
    final textStyle = Theme.of(context).textTheme.bodySmall
        ?.copyWith(fontSize: 13, height: 1.3, fontWeight: FontWeight.w500);
    final actionStyle = TextButton.styleFrom(
      foregroundColor: palette.textSecondary,
      minimumSize: const Size(32, 32),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.standard,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      textStyle: textStyle,
    );

    return Row(
      children: [
        Expanded(
          child: Row(
            children: [
              ExcludeSemantics(
                child: Icon(
                  Icons.person_outline_rounded,
                  size: 16,
                  color: palette.textSecondary,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  displayUserId.isEmpty ? '로그인됨' : displayUserId,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  semanticsLabel: displayUserId.isEmpty
                      ? null
                      : '로그인한 학번 $displayUserId',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: palette.textSecondary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              if (onTimetable != null) ...[
                const SizedBox(width: 4),
                TextButton.icon(
                  key: const ValueKey('attendance-timetable-button'),
                  onPressed: onTimetable,
                  style: actionStyle,
                  icon: const Icon(Icons.calendar_today_rounded, size: 14),
                  label: const Text('시간표'),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 4),
        TextButton(
          onPressed: onLogout,
          style: actionStyle,
          child: const Text('로그아웃'),
        ),
      ],
    );
  }
}
