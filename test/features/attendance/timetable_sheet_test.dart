import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hongik_ingan/core/theme/theme.dart';
import 'package:hongik_ingan/features/attendance/domain/class_period.dart';
import 'package:hongik_ingan/features/attendance/presentation/timetable_sheet.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/load_app_fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  testWidgets('시간표 칸은 글자 배율만큼 커지고 시각을 한 줄로 표시한다', (tester) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    Future<double> blockHeight(double scale) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: themeData,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showTimetableSheet(context, const [
                  ClassPeriod(
                    weekday: DateTime.monday,
                    period: 2,
                    startMinute: 600,
                    name: '운영체제',
                    room: 'K201',
                  ),
                ], DateTime.utc(2026, 12, 22, 9)),
                child: const Text('열기'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      final hour = tester.renderObject<RenderParagraph>(find.text('10'));
      expect(
        hour.size.height,
        lessThan(hour.getMaxIntrinsicHeight(double.infinity) * 1.5),
      );
      expect(tester.takeException(), isNull);
      final block = find.ancestor(
        of: find.text('운영체제'),
        matching: find.byType(InkWell),
      );
      final height = tester.getSize(block).height;
      Navigator.of(tester.element(block)).pop();
      await tester.pumpAndSettle();
      return height;
    }

    // 칸 사이의 간격 2는 커지지 않는다.
    final normal = await blockHeight(1) + 2;
    final large = await blockHeight(2) + 2;
    expect(large, closeTo(normal * 2, 0.01));
  });

  testWidgets('현재 시각 선은 수업 중인 칸의 과목명을 덮지 않는다', (tester) async {
    final line = find.byWidgetPredicate(
      (widget) =>
          widget is Container && widget.color == themeData.colorScheme.error,
    );
    for (final (hour, lines) in [(10, 0), (12, 1)]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: themeData,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showTimetableSheet(context, const [
                  ClassPeriod(
                    weekday: DateTime.monday,
                    period: 2,
                    startMinute: 600,
                    name: '운영체제',
                  ),
                  ClassPeriod(
                    weekday: DateTime.tuesday,
                    period: 5,
                    startMinute: 780,
                    name: '선형대수',
                  ),
                ], DateTime.utc(2026, 12, 21, hour, 10)),
                child: const Text('열기'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      expect(line, findsNWidgets(lines));
      Navigator.of(tester.element(find.text('운영체제'))).pop();
      await tester.pumpAndSettle();
    }
  });
}
