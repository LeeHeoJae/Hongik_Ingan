import 'package:flutter_test/flutter_test.dart';
import 'package:hongik_ingan/features/seat/domain/seat_history.dart';
import 'package:hongik_ingan/features/seat/presentation/widgets/seat_history_chart.dart';
import 'package:material_ui/material_ui.dart';

// 09시(18번 슬롯)부터 24시(48번 슬롯)까지 슬롯 하나가 20픽셀이 되는 너비.
const _width = 6 + 30 * 20 + 6.0;

int _slotAt(double x) => 18 + ((x - 6) / 20).round();

/// 12월 22일의 캠퍼스 시각. 24시부터는 다음 날이다.
DateTime _at(int hour, [int minute = 0]) =>
    DateTime.utc(2026, 12, 22, hour - 9, minute);

void main() {
  // 지금 슬롯, 이미 붐비는지, 붐비기 시작할 시각, 풀릴 시각, 칠할 구간, 풀리는 점
  for (final (name, now, full, fullAt, relieveAt, zone, relieveDot) in [
    ('낮에 붐비고 풀림', 26, false, _at(14), _at(17), (28, 34), 34),
    ('자정에 풀림', 44, false, _at(23), _at(24), (46, 48), 48),
    ('자정을 넘겨 풀림', 44, false, _at(23), _at(24, 30), (46, 48), null),
    ('이미 붐비고 자정을 넘겨 풀림', 44, true, null, _at(25), (44, 48), null),
    ('밤새 붐빔', 44, false, _at(23), null, (46, 48), null),
    ('자정부터 붐빔', 44, false, _at(24), null, null, null),
    ('자정을 넘겨 붐빔', 44, false, _at(24, 30), null, null, null),
    ('자정을 넘겨 붐비고 풀림', 44, false, _at(24, 30), _at(26), null, null),
    ('09시 전부터 붐빔', 18, false, _at(8, 30), _at(10), (18, 20), 20),
  ]) {
    testWidgets('붐빔 구간: $name', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: _width,
              child: SeatHistoryChart(
                today: const [],
                average: const [],
                forecast: SeatForecast(
                  seats30: 10,
                  seats60: 10,
                  full: full,
                  fullAt: fullAt,
                  relieveAt: relieveAt,
                  points: [
                    for (var slot = now; slot <= now + 12 && slot <= 48; slot++)
                      (slot, 70),
                  ],
                ),
                meta: const TextStyle(fontSize: 12),
              ),
            ),
          ),
        ),
      );
      final chart = find
          .descendant(
            of: find.byType(SeatHistoryChart),
            matching: find.byType(CustomPaint),
          )
          .first;
      expect(tester.getSize(chart).width, _width);
      final canvas = TestRecordingCanvas();
      tester
          .widget<CustomPaint>(chart)
          .painter!
          .paint(canvas, tester.getSize(chart));
      Iterable<T> drawn<T>(Symbol method) => canvas.invocations
          .where((call) => call.invocation.memberName == method)
          .map((call) => call.invocation.positionalArguments.first as T);

      expect(
        [
          for (final rect in drawn<RRect>(#drawRRect))
            (_slotAt(rect.left), _slotAt(rect.right)),
        ],
        [?zone],
      );
      // 지금과 붐비기 시작할 시각 뒤에 찍힌 점은 풀릴 시각이다.
      expect(
        {
          for (final center in drawn<Offset>(#drawCircle))
            if (_slotAt(center.dx) case final slot
                when slot != now && slot != zone?.$1)
              slot,
        },
        {?relieveDot},
      );
    });
  }
}
