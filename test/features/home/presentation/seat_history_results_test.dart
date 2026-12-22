import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hongik_ingan/features/seat/domain/seat.dart';
import 'package:hongik_ingan/features/seat/presentation/widgets/seat_history_results.dart';

void main() {
  testWidgets('shows forecast and opens observed history', (tester) async {
    final now = DateTime.now().toUtc();
    final observedAt = now.subtract(const Duration(minutes: 14));
    final history = <String, dynamic>{
      '노트북': {
        'observedAt': observedAt.toIso8601String(),
        'usual': 'busy',
        'forecast': {
          'seats30': 26,
          'seats60': 21,
          'full': false,
          'fullAt': '2026-12-22T05:30:00.000Z',
          'relieveAt': '2026-12-22T08:00:00.000Z',
          'points': [
            [26, 60],
            [27, 67],
          ],
        },
        'today': [
          [25, 50],
          [26, 60],
        ],
        'average': [
          [25, 40],
          [26, 49],
        ],
      },
    };
    var next = Future.value(history);
    Widget app(DateTime updatedAt) => MaterialApp(
      home: Scaffold(
        body: SeatHistoryResults(
          location: SeatLocation.tBuilding,
          rooms: const [
            Seat(
              name: '노트북',
              totalSeats: 80,
              usedSeats: 48,
              availableSeats: 32,
              usageRate: 60,
            ),
          ],
          updatedAt: updatedAt,
          roomWidth: 300,
          fetchHistory: (_) => next,
        ),
      ),
    );
    await tester.pumpWidget(app(now));
    await tester.pumpAndSettle();
    expect(find.text('14시 무렵 붐빌 수 있어요'), findsOneWidget);
    await tester.tap(find.text('14시 무렵 붐빌 수 있어요'));
    await tester.pumpAndSettle();
    expect(find.textContaining('이전 정보'), findsNothing);
    expect(find.text('14시 무렵 붐비고\n17시 무렵 풀릴 수 있어요'), findsOneWidget);
    expect(find.text('평소보다 붐빔'), findsOneWidget);
    expect(find.text('26석', findRichText: true), findsOneWidget);
    expect(find.text('21석', findRichText: true), findsOneWidget);
    expect(find.text('예상'), findsOneWidget);
  });

  testWidgets(
    'history failure keeps current seat information and offers retry',
    (tester) async {
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SeatHistoryResults(
              location: SeatLocation.tBuilding,
              rooms: const [
                Seat(
                  name: '노트북',
                  totalSeats: 80,
                  usedSeats: 48,
                  availableSeats: 32,
                  usageRate: 60,
                ),
              ],
              updatedAt: DateTime.now(),
              roomWidth: 300,
              fetchHistory: (_) async {
                calls++;
                if (calls == 1) throw Exception();
                return {};
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('좌석 추이를 불러오지 못했어요.'), findsOneWidget);
      expect(find.text('노트북'), findsOneWidget);
      await tester.tap(find.text('다시 시도'));
      await tester.pumpAndSettle();
      expect(find.text('지금은 예측할 수 없어요'), findsOneWidget);
    },
  );
}
