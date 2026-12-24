import 'package:material_ui/material_ui.dart';
import 'package:hongik_ingan/core/presentation/widgets/keep_words_text.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:hongik_ingan/features/attendance/domain/attendance_submission_result.dart';

/// 출결 대화상자의 결과 내용
class AttendanceResultDialog extends StatelessWidget {
  const AttendanceResultDialog({super.key, required this.result});

  final AttendanceSubmissionResult result;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final palette =
        Theme.of(context).extension<HongikPalette>() ?? HongikPalette.light;
    final success = result.isConfirmedAttendance;
    final resultColor = success
        ? palette.success
        : result.isError
        ? colorScheme.error
        : colorScheme.onSurfaceVariant;
    // Says for certain that the attendance was or was not recorded.
    final decided = result.outcome != AttendanceOutcome.unknown;
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Row(
          crossAxisAlignment: decided
              ? CrossAxisAlignment.center
              : CrossAxisAlignment.start,
          children: [
            Icon(
              success
                  ? Icons.check_circle_rounded
                  : result.isError
                  ? Icons.error_outline_rounded
                  : Icons.info_outline_rounded,
              color: resultColor,
              size: decided ? 32 : 24,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: KeepWordsText(
                result.message,
                style: TextStyle(
                  color: success || result.isError
                      ? resultColor
                      : colorScheme.onSurface,
                  fontSize: 17,
                  fontWeight: decided ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
