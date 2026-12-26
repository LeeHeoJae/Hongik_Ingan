import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hongik_ingan/core/presentation/widgets/compact_warning_icon.dart';
import 'package:hongik_ingan/features/seat/domain/seat.dart';
import 'package:hongik_ingan/features/seat/presentation/widgets/seat_history_results.dart';
import 'package:hongik_ingan/features/seat/presentation/widgets/seat_status_cards.dart';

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
      expect(find.byTooltip('좌석 추이를 불러오지 못했어요. 눌러서 다시 시도해요.'), findsOneWidget);
      expect(find.text('좌석 추이를 불러오지 못했어요. 눌러서 다시 시도해요.'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.text('노트북'), findsOneWidget);
      await tester.tap(find.byType(CompactWarningIcon));
      await tester.pumpAndSettle();
      expect(find.byTooltip('좌석 추이를 불러오지 못했어요. 눌러서 다시 시도해요.'), findsNothing);
      expect(find.text('지금은 예측할 수 없어요'), findsNothing);
    },
  );

  testWidgets('falls back to usual label when forecast is null', (
    tester,
  ) async {
    final now = DateTime.now().toUtc();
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
            fetchHistory: (_) async => {
              '노트북': {
                'observedAt': now
                    .subtract(const Duration(minutes: 5))
                    .toIso8601String(),
                'usual': 'quiet',
                'forecast': null,
                'today': const [],
                'average': const [],
              },
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('평소보다 여유'), findsOneWidget);
  });

  testWidgets(
    'switching back to a visited building shows cached note immediately',
    (tester) async {
      final now = DateTime.now().toUtc();
      final calls = <SeatLocation, int>{};
      Map<String, dynamic> historyFor(String room, String usual) => {
        room: {
          'observedAt': now
              .subtract(const Duration(minutes: 5))
              .toIso8601String(),
          'usual': usual,
          'today': const [],
          'average': const [],
        },
      };
      Widget app(SeatLocation location, String roomName) => MaterialApp(
        home: Scaffold(
          body: SeatHistoryResults(
            location: location,
            rooms: [
              Seat(
                name: roomName,
                totalSeats: 100,
                usedSeats: 20,
                availableSeats: 80,
                usageRate: 20,
              ),
            ],
            updatedAt: now,
            roomWidth: 300,
            fetchHistory: (loc) async {
              calls[loc] = (calls[loc] ?? 0) + 1;
              return loc == SeatLocation.tBuilding
                  ? historyFor('제1열람실', 'quiet')
                  : historyFor('학관열람실', 'busy');
            },
          ),
        ),
      );

      await tester.pumpWidget(app(SeatLocation.tBuilding, '제1열람실'));
      await tester.pumpAndSettle();
      expect(find.text('평소보다 여유'), findsOneWidget);
      expect(calls[SeatLocation.tBuilding], 1);

      await tester.pumpWidget(app(SeatLocation.studentHall, '학관열람실'));
      await tester.pumpAndSettle();
      expect(find.text('평소보다 붐빔'), findsOneWidget);
      expect(calls[SeatLocation.studentHall], 1);

      // Returning to T building shows the cached note on the very first frame.
      await tester.pumpWidget(app(SeatLocation.tBuilding, '제1열람실'));
      expect(find.text('평소보다 여유'), findsOneWidget);
      expect(calls[SeatLocation.tBuilding], 1);
    },
  );

  testWidgets('a roomy card names its history instead of repeating the badge', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SeatHistoryResults(
            location: SeatLocation.tBuilding,
            rooms: const [
              Seat(
                name: '노트북',
                totalSeats: 100,
                usedSeats: 20,
                availableSeats: 80,
                usageRate: 20,
              ),
            ],
            updatedAt: DateTime.now(),
            roomWidth: 300,
            fetchHistory: (_) async => {
              '노트북': {
                'observedAt': DateTime.now().toUtc().toIso8601String(),
                'forecast': {'full': false, 'fullAt': null, 'relieveAt': null},
              },
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('시간대별 추이'), findsOneWidget);
    expect(find.text('당분간 자리가 있어요'), findsNothing);
  });

  testWidgets('chart shows tooltip on tap and hover without extra height', (
    tester,
  ) async {
    final now = DateTime.now().toUtc();
    final history = <String, dynamic>{
      '노트북': {
        'observedAt': now
            .subtract(const Duration(minutes: 5))
            .toIso8601String(),
        'usual': 'busy',
        'forecast': {
          'seats30': 26,
          'seats60': 21,
          'full': false,
          'fullAt': null,
          'relieveAt': null,
          'points': [
            [26, 60],
            [28, 70],
          ],
        },
        'today': [
          [24, 50],
          [26, 60],
        ],
        'average': [
          [24, 40],
          [26, 49],
          [28, 55],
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
    await tester.tap(find.text('당분간 자리가 있어요'));
    await tester.pumpAndSettle();

    final chartFinder = find.bySemanticsLabel(RegExp('09시부터 24시까지의 사용률 그래프'));
    expect(chartFinder, findsOneWidget);
    final beforeSize = tester.getSize(chartFinder);

    // Tap near the left side (closest to slot 24 = 12:00).
    await tester.tapAt(
      tester.getTopLeft(chartFinder) +
          Offset(beforeSize.width * 0.2, beforeSize.height / 2),
    );
    await tester.pump();
    expect(find.text('12:00'), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('40%'), findsOneWidget);
    expect(tester.getSize(chartFinder), beforeSize);

    // Tapping the same spot again dismisses the tooltip.
    await tester.tapAt(
      tester.getTopLeft(chartFinder) +
          Offset(beforeSize.width * 0.2, beforeSize.height / 2),
    );
    await tester.pump();
    expect(find.text('12:00'), findsNothing);

    // Hovering near the right side (closest to slot 28 = 14:00) shows forecast.
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(gesture.removePointer);
    await gesture.addPointer(location: Offset.zero);
    await tester.pump();
    await gesture.moveTo(
      tester.getTopLeft(chartFinder) +
          Offset(beforeSize.width * 0.6, beforeSize.height / 2),
    );
    await tester.pump();
    expect(find.text('14:00'), findsOneWidget);
    expect(find.text('70%'), findsOneWidget);
    expect(find.text('55%'), findsOneWidget);

    // Moving the pointer outside hides the hover tooltip.
    await gesture.moveTo(Offset.zero);
    await tester.pump();
    expect(find.text('14:00'), findsNothing);
  });

  testWidgets('reserves footer space with loading wave until history arrives', (
    tester,
  ) async {
    final now = DateTime.now().toUtc();
    final completer = Completer<Map<String, dynamic>>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SeatHistoryResults(
            location: SeatLocation.tBuilding,
            rooms: const [
              Seat(
                name: '3층 제1열람실',
                totalSeats: 168,
                usedSeats: 10,
                availableSeats: 158,
                usageRate: 6,
              ),
            ],
            updatedAt: now,
            roomWidth: 300,
            fetchHistory: (_) => completer.future,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const ValueKey('seat-note-wave')), findsOneWidget);
    final loadingSize = tester.getSize(find.byType(SeatCard));

    completer.complete({
      '3층 제1열람실': {
        'observedAt': now
            .subtract(const Duration(minutes: 5))
            .toIso8601String(),
        'usual': 'quiet',
        'forecast': null,
        'today': const [],
        'average': const [],
      },
    });
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('seat-note-wave')), findsNothing);
    expect(find.text('평소보다 여유'), findsOneWidget);
    expect(tester.getSize(find.byType(SeatCard)), loadingSize);
  });

  testWidgets(
    'short large-text sheet shows close button and clamps chart tooltip',
    (tester) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final now = DateTime.now().toUtc();
      final history = <String, dynamic>{
        '노트북': {
          'observedAt': now
              .subtract(const Duration(minutes: 5))
              .toIso8601String(),
          'usual': 'busy',
          'forecast': {
            'seats30': 26,
            'seats60': 21,
            'full': false,
            'fullAt': null,
            'relieveAt': null,
            'points': [
              [33, 60],
            ],
          },
          'today': [
            [33, 60],
          ],
          'average': [
            [33, 49],
          ],
        },
      };
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2.0)),
            child: child!,
          ),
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
              roomWidth: 288,
              fetchHistory: (_) async => history,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('당분간 자리가 있어요'));
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('닫기'), findsOneWidget);
      final chartFinder = find.bySemanticsLabel(RegExp('09시부터 24시까지의 사용률 그래프'));
      await tester.ensureVisible(chartFinder);
      await tester.pumpAndSettle();
      final chartRect = tester.getRect(chartFinder);
      await tester.tapAt(chartRect.center);
      await tester.pump();
      expect(find.text('16:30'), findsOneWidget);
      final tooltipRect = tester.getRect(find.text('16:30'));
      expect(tooltipRect.left, greaterThanOrEqualTo(chartRect.left));
      expect(tooltipRect.right, lessThanOrEqualTo(chartRect.right));
      expect(tester.takeException(), isNull);
    },
  );
}
