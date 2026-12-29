import 'package:flutter_test/flutter_test.dart';
import 'package:hongik_ingan/core/presentation/widgets/jump_ripple_attention.dart';
import 'package:hongik_ingan/core/presentation/widgets/press_scale.dart';
import 'package:hongik_ingan/core/theme/theme.dart';
import 'package:hongik_ingan/features/seat/domain/seat.dart';
import 'package:hongik_ingan/features/seat/presentation/widgets/seat_status_cards.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const width = 300.0;
  final button = find.byType(FilledButton);

  // 점프와 눌림 배율이 모두 반영된, 화면에 실제로 보이는 배율.
  double scale(WidgetTester tester) => tester.getRect(button).width / width;

  Future<void> mount(
    WidgetTester tester, {
    VoidCallback? onPressed,
    bool jumping = false,
    bool reduceMotion = false,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: themeData,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
        child: child!,
      ),
      home: Scaffold(
        body: ListView(
          children: [
            const SizedBox(height: 100),
            Center(
              child: SizedBox(
                width: width,
                child: JumpRippleAttention(
                  active: jumping,
                  borderRadius: 14,
                  child: PressScale(
                    child: FilledButton(
                      onPressed: onPressed,
                      child: const Text('출결 번호 입력'),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 2000),
          ],
        ),
      ),
    ),
  );

  testWidgets('누르는 동안 줄고 떼면 돌아오며 탭은 한 번 실행된다', (tester) async {
    var taps = 0;
    await mount(tester, onPressed: () => taps++);
    final gesture = await tester.startGesture(tester.getCenter(button));
    await tester.pumpAndSettle();
    expect(scale(tester), closeTo(0.97, 0.0001));

    await gesture.up();
    await tester.pumpAndSettle();
    expect(scale(tester), 1);
    expect(taps, 1);
  });

  testWidgets('스크롤을 시작하면 손을 떼지 않아도 돌아온다', (tester) async {
    var taps = 0;
    await mount(tester, onPressed: () => taps++);
    final gesture = await tester.startGesture(tester.getCenter(button));
    await tester.pumpAndSettle();
    await gesture.moveBy(const Offset(0, -40));
    await tester.pumpAndSettle();
    expect(scale(tester), 1);

    await gesture.up();
    await tester.pumpAndSettle();
    expect(taps, 0);
  });

  testWidgets('비활성 버튼과 동작 줄이기에서는 크기가 바뀌지 않는다', (tester) async {
    for (final (onPressed, reduceMotion) in [(null, false), (() {}, true)]) {
      await mount(tester, onPressed: onPressed, reduceMotion: reduceMotion);
      final gesture = await tester.startGesture(tester.getCenter(button));
      await tester.pump();
      await tester.pump(PressScale.pressDuration);
      expect(scale(tester), 1);
      await gesture.up();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('열람실 카드는 추이를 열 수 있을 때만 물결 없이 눌린다', (tester) async {
    final surface = find.descendant(
      of: find.byType(SeatCard),
      matching: find.byType(Material),
    );
    for (final (onDetail, expected) in [(() {}, 0.98), (null, 1.0)]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: themeData,
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: width,
                child: SeatCard(
                  seat: const Seat(
                    name: '제1열람실',
                    totalSeats: 100,
                    usedSeats: 30,
                    availableSeats: 70,
                    usageRate: 30,
                  ),
                  onDetail: onDetail,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final gesture = await tester.startGesture(tester.getCenter(surface));
      await tester.pumpAndSettle();
      expect(tester.getRect(surface).width / width, closeTo(expected, 0.0001));
      expect(
        tester
            .widget<InkWell>(
              find.descendant(of: surface, matching: find.byType(InkWell)),
            )
            .splashFactory,
        NoSplash.splashFactory,
      );
      await gesture.up();
      await tester.pumpAndSettle();
      expect(tester.getRect(surface).width, width);
    }
  });

  // 떠오르는 중, 정점 직후, 착지 후 파동 중, 다음 점프 대기 중.
  for (final pressAt in [100, 200, 600, 1500]) {
    testWidgets('점프 $pressAt ms에 눌러도 눌림만 남고 뗀 뒤 다시 점프한다', (tester) async {
      await mount(tester, onPressed: () {}, jumping: true);
      await tester.pump();
      await tester.pump(Duration(milliseconds: pressAt));

      final gesture = await tester.startGesture(tester.getCenter(button));
      var previous = scale(tester);
      for (var elapsed = 0; elapsed < 320; elapsed += 16) {
        await tester.pump(const Duration(milliseconds: 16));
        final current = scale(tester);
        expect((current - previous).abs(), lessThan(0.02), reason: '튐');
        previous = current;
      }
      // 한 주기를 넘겨 눌러도 점프가 끼어들지 않는다.
      for (var elapsed = 0; elapsed < 3000; elapsed += 100) {
        expect(scale(tester), closeTo(0.97, 0.0001));
        await tester.pump(const Duration(milliseconds: 100));
      }

      await gesture.up();
      await tester.pump();
      await tester.pump(PressScale.releaseDuration);
      expect(scale(tester), 1);
      var peak = 1.0;
      for (var elapsed = 0; elapsed < 2500; elapsed += 16) {
        await tester.pump(const Duration(milliseconds: 16));
        if (elapsed < 1300) expect(scale(tester), 1, reason: '떼자마자 점프');
        if (scale(tester) > peak) peak = scale(tester);
      }
      expect(peak, closeTo(1.04, 0.002));
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
