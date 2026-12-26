import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hongik_ingan/features/attendance/presentation/attendance_records_view.dart';

Future<void> dismissAttendanceRecords(WidgetTester tester) async {
  expect(find.byType(AttendanceRecordsView), findsOneWidget);
  final isSheet = find.byType(BottomSheet).evaluate().isNotEmpty;
  final shortSheet =
      isSheet &&
      MediaQuery.sizeOf(tester.element(find.byType(AttendanceRecordsView)))
              .height <
          600;
  if (isSheet && !shortSheet) {
    expect(find.bySemanticsLabel('닫기'), findsNothing);
    await tester.binding.handlePopRoute();
  } else {
    await tester.tap(find.bySemanticsLabel('닫기'));
  }
}
