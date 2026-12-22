import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:hongik_ingan/core/theme/theme.dart';
import 'package:hongik_ingan/features/attendance/domain/attendance_request_record.dart';
import 'package:hongik_ingan/features/attendance/domain/attendance_submission_result.dart';
import 'package:hongik_ingan/features/attendance/presentation/attendance_history_summary.dart';
import 'package:hongik_ingan/features/attendance/presentation/attendance_result_dialog.dart';
import 'package:material_ui/material_ui.dart';

const _success = '출석확인이 완료되었습니다.[출석]';
const _failure = '인증번호가 일치하지 않습니다.';

void main() {
  final success = HongikPalette.light.success;
  final error = themeData.colorScheme.error;

  testWidgets('출석 실패도 성공과 같은 크기로 강조한다', (tester) async {
    Future<TextStyle> styleOf(AttendanceSubmissionResult result) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: themeData,
          home: Scaffold(
            body: AttendanceResultDialog(result: result, bodyOnly: true),
          ),
        ),
      );
      return tester.widget<Text>(find.text(result.message)).style!;
    }

    final succeeded = await styleOf(
      const AttendanceSubmissionResult.notice(_success),
    );
    final failed = await styleOf(
      const AttendanceSubmissionResult.notice(_failure),
    );
    expect(succeeded.color, success);
    expect(failed.color, error);
    expect(failed.fontSize, succeeded.fontSize);
    expect(failed.fontWeight, succeeded.fontWeight);
  });

  testWidgets('최근 요청은 결과가 확실할 때만 색으로 구분한다', (tester) async {
    Future<Color?> colorOf(String message, {bool responded = true}) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: themeData,
            home: Scaffold(
              body: AttendanceHistorySummary(
                userId: 'student',
                historySnapshot: AsyncData([
                  AttendanceRequestRecord(
                    id: '1',
                    lectureName: 'Course',
                    requestedAt: DateTime(2026),
                    authCode: '1234',
                    hasServerResponse: responded,
                    message: message,
                  ),
                ]),
              ),
            ),
          ),
        ),
      );
      return tester.widget<Text>(find.text(message)).style!.color;
    }

    final neutral = themeData.textTheme.bodySmall!.color;
    expect(await colorOf(_success), success);
    expect(await colorOf(_failure), error);
    expect(await colorOf('Other server notice'), neutral);
    expect(await colorOf(_success, responded: false), neutral);
  });
}
