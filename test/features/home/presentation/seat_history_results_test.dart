import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hongik_ingan/features/seat/domain/seat.dart';
import 'package:hongik_ingan/features/seat/presentation/widgets/seat_history_results.dart';

void main() {
  testWidgets('shows change and opens observed history', (tester) async {
    final now = DateTime.now().toUtc();
    final observedAt = now.subtract(const Duration(minutes: 14));
    final history = <String, dynamic>{
      '노트북': {
        'observedAt': observedAt.toIso8601String(),
        'delta': -8,
        'recent': [
          {
            'at': observedAt
                .subtract(const Duration(minutes: 30))
                .toIso8601String(),
            'available': 40,
            'total': 80,
          },
          {'at': observedAt.toIso8601String(), 'available': 32, 'total': 80},
        ],
        'hours': [
          {'hour': 13, 'count': 4, 'partial': false, 'rate': 60},
          {'hour': 14, 'count': 1, 'partial': true, 'rate': 70},
        ],
      },
    };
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
            updatedAt: now,
            roomWidth: 300,
            fetchHistory: (_) async => history,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('30분 전보다 빈자리 8석 감소'), findsOneWidget);
    await tester.tap(find.text('추이 보기'));
    await tester.pumpAndSettle();
    expect(find.textContaining('이전 정보'), findsNothing);
    expect(find.text('최근 30분 빈자리'), findsOneWidget);
    expect(find.text('오늘 시간별 평균 사용률'), findsOneWidget);
    expect(find.text('60%'), findsOneWidget);
    expect(find.text('70% · 집계 중'), findsOneWidget);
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
      expect(find.text('30분 전 기록 없음'), findsOneWidget);
    },
  );
}
