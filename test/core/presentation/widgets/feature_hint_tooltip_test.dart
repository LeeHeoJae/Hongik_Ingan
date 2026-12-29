import 'package:flutter_test/flutter_test.dart';
import 'package:hongik_ingan/core/presentation/widgets/feature_hint_tooltip.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FeatureHintTooltip.resetForTesting();
  });

  Widget wrap(Widget child) {
    return MaterialApp(
      home: Scaffold(body: Center(child: child)),
    );
  }

  testWidgets('최초 1회만 자동으로 표시되고 다시 마운트하면 표시되지 않는다', (tester) async {
    await tester.pumpWidget(
      wrap(
        const FeatureHintTooltip(
          hintId: 'test_hint',
          message: '처음 한 번만 알려줘요',
          child: Text('대상 버튼'),
        ),
      ),
    );

    // 지연 시간 전에는 표시되지 않는다.
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('처음 한 번만 알려줘요'), findsNothing);

    // 지연 시간 이후 자동으로 표시된다.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(find.text('처음 한 번만 알려줘요'), findsOneWidget);

    // 툴팁이 닫힐 때까지 대기 후 재마운트하면 다시 뜨지 않는다.
    await tester.pump(FeatureHintTooltip.defaultShowDuration);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      wrap(
        const FeatureHintTooltip(
          hintId: 'test_hint',
          message: '처음 한 번만 알려줘요',
          passiveMessage: '보조 정보',
          child: Text('대상 버튼'),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text('처음 한 번만 알려줘요'), findsNothing);

    final tooltip = tester.widget<Tooltip>(find.byType(Tooltip));
    expect(tooltip.message, '보조 정보');
  });

  testWidgets('사용자가 기능을 먼저 사용하면 1회성 안내를 생략한다', (tester) async {
    await FeatureHintTooltip.markSeen('used_first');

    await tester.pumpWidget(
      wrap(
        const FeatureHintTooltip(
          hintId: 'used_first',
          message: '안내 문구',
          child: Text('대상 버튼'),
        ),
      ),
    );

    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text('안내 문구'), findsNothing);
  });

  testWidgets('같은 화면에서 1회성 힌트는 동시에 하나만 표시한다', (tester) async {
    await tester.pumpWidget(
      wrap(
        const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FeatureHintTooltip(
              hintId: 'hint_a',
              message: '첫 번째 힌트',
              delay: Duration(milliseconds: 200),
              child: Text('A'),
            ),
            FeatureHintTooltip(
              hintId: 'hint_b',
              message: '두 번째 힌트',
              delay: Duration(milliseconds: 300),
              child: Text('B'),
            ),
          ],
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();
    expect(find.text('첫 번째 힌트'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    expect(find.text('두 번째 힌트'), findsNothing);

    // pending timer 정리
    await tester.pump(FeatureHintTooltip.defaultShowDuration);
  });

  testWidgets('replayVisible과 clearSeen으로 힌트를 다시 확인할 수 있다', (tester) async {
    await FeatureHintTooltip.markSeen('replay_hint');

    await tester.pumpWidget(
      wrap(
        const FeatureHintTooltip(
          hintId: 'replay_hint',
          message: '다시 보여줄 힌트',
          child: Text('대상'),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text('다시 보여줄 힌트'), findsNothing);

    FeatureHintTooltip.replayVisible();
    await tester.pump();
    await tester.pump();
    expect(find.text('다시 보여줄 힌트'), findsOneWidget);

    await tester.pump(FeatureHintTooltip.defaultShowDuration);
    await FeatureHintTooltip.clearSeen();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(find.text('다시 보여줄 힌트'), findsOneWidget);

    await tester.pump(FeatureHintTooltip.defaultShowDuration);
  });

  for (final (alignment, below) in [
    (Alignment.topRight, true),
    (Alignment.bottomRight, false),
  ]) {
    testWidgets('$alignment 대상을 가리지 않고 꼬리로 가리킨다', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: alignment,
              child: const FeatureHintTooltip(
                hintId: 'position_hint',
                message: '화면 끝에서 밀려나는 긴 안내 문구예요',
                child: SizedBox(key: ValueKey('target'), width: 60, height: 80),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();

      final target = tester.getRect(find.byKey(const ValueKey('target')));
      final bubbleFinder = find.byWidgetPredicate(
        (widget) =>
            widget is DecoratedBox && widget.decoration is ShapeDecoration,
      );
      final bubble = tester.getRect(bubbleFinder);
      expect(bubble.right, lessThanOrEqualTo(800));
      expect(bubble.center.dx, lessThan(target.left));
      expect(
        below ? bubble.top - target.bottom : target.top - bubble.bottom,
        closeTo(8, 0.01),
      );

      final path = tester
          .widget<DecoratedBox>(bubbleFinder)
          .decoration
          .getClipPath(bubble, TextDirection.ltr);
      final tailY = below ? bubble.top - 3 : bubble.bottom + 3;
      expect(path.contains(Offset(target.center.dx, tailY)), isTrue);
      expect(path.contains(Offset(bubble.center.dx, tailY)), isFalse);

      await tester.pump(FeatureHintTooltip.defaultShowDuration);
    });
  }
}
