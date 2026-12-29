import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hongik_ingan/core/presentation/widgets/jump_ripple_attention.dart';
import 'package:hongik_ingan/core/theme/theme.dart';
import 'package:hongik_ingan/features/home/presentation/layouts/home_service_workspace.dart';

void main() {
  final panel = find.byKey(const ValueKey('home-service-attendance'));
  Color color(WidgetTester tester) => tester.widget<Material>(panel).color!;
  JumpRippleAttention attention(WidgetTester tester) =>
      tester.widget<JumpRippleAttention>(
        find.ancestor(of: panel, matching: find.byType(JumpRippleAttention)),
      );

  for (final dark in [false, true]) {
    testWidgets(
      'secondary attendance card keeps card surface and activates jump ripple: $dark',
      (tester) async {
        final h = _Harness();
        await h.mount(tester, dark: dark);
        BorderSide outline() =>
            (tester.widget<Material>(panel).shape as RoundedRectangleBorder)
                .side;
        final normalOutline = outline();
        final normalColor = color(tester);

        // 주 카드일 때는 보조 카드 파동이 비활성이다.
        h.show('course-1');
        await tester.pumpAndSettle();
        expect(outline(), normalOutline);
        expect(color(tester), normalColor);
        expect(attention(tester).active, isFalse);

        // 다른 서비스를 주 영역으로 올리면 보조 카드 파동이 활성화되고 배경색은 유지된다.
        await tester.tap(find.text('열람실'));
        await tester.pumpAndSettle();
        expect(outline(), normalOutline);
        expect(color(tester), normalColor);
        expect(attention(tester).active, isTrue);

        // 다시 전자출결을 주 영역으로 올리면 보조 카드 파동은 꺼진다.
        await tester.tap(find.text('전자출결'));
        await tester.pumpAndSettle();
        expect(outline(), normalOutline);
        expect(color(tester), normalColor);
        expect(attention(tester).active, isFalse);

        h.show(null);
        await tester.pumpAndSettle();
        expect(outline(), normalOutline);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'jump ripple replays on period while active and stops when cleared',
    (tester) async {
      final h = _Harness();
      await h.mount(tester);
      await tester.tap(find.text('열람실'));
      await tester.pumpAndSettle();

      h.show('course-1');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(attention(tester).active, isTrue);

      // 한 주기가 지난 뒤에도 예외 없이 다시 실행되고, 수업을 지우면 중단된다.
      await tester.pump(JumpRippleAttention.defaultPeriod);
      h.show(null);
      await tester.pumpAndSettle();
      expect(attention(tester).active, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('auxiliary card presses in, primary card does not', (
    tester,
  ) async {
    final h = _Harness();
    await h.mount(tester);
    final seat = find.byKey(const ValueKey('home-service-seat'));

    // 주 영역 카드는 안쪽을 눌러도 그대로다.
    final primaryRect = tester.getRect(panel);
    final primaryPress = await tester.startGesture(primaryRect.center);
    await tester.pumpAndSettle();
    expect(tester.getRect(panel), primaryRect);
    await primaryPress.up();
    await tester.pumpAndSettle();

    final rest = tester.getRect(seat);
    final press = await tester.startGesture(rest.center);
    await tester.pumpAndSettle();
    expect(tester.getRect(seat).width / rest.width, closeTo(0.98, 0.0001));
    expect(tester.getRect(seat).center, rest.center);

    // 손을 떼면 되돌아오면서 끊김 없이 주 영역으로 커진다.
    await press.up();
    var previous = tester.getRect(seat).width;
    for (var elapsed = 0; elapsed < 480; elapsed += 16) {
      await tester.pump(const Duration(milliseconds: 16));
      final current = tester.getRect(seat).width;
      expect(current, greaterThanOrEqualTo(previous - 0.01));
      previous = current;
    }
    await tester.pumpAndSettle();
    expect(tester.getRect(seat), primaryRect);
    expect(tester.takeException(), isNull);
  });

  for (final width in [320.0, 390.0, 1200.0]) {
    for (final dark in [false, true]) {
      testWidgets(
        'static cue fits large text with reduced motion: $width $dark',
        (tester) async {
          tester.view.physicalSize = Size(width, 900);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final h = _Harness();
          await h.mount(tester, dark: dark, reducedMotion: true, textScale: 2);
          await tester.tap(find.text('열람실'));
          await tester.pumpAndSettle();
          final normalColor = color(tester);
          h.show('course-1');
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          expect(color(tester), normalColor);
          expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
          final caption = find.text('출결 가능');
          expect(
            tester.renderObject<RenderParagraph>(caption).didExceedMaxLines,
            isFalse,
          );
          final bounds = tester.getRect(panel);
          final captionBounds = tester.getRect(caption);
          expect(captionBounds.top, greaterThanOrEqualTo(bounds.top));
          expect(captionBounds.bottom, lessThanOrEqualTo(bounds.bottom));
          expect(captionBounds.right, lessThanOrEqualTo(bounds.right));
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}

class _Harness {
  _Harness({String? initial})
    : data = ValueNotifier((id: initial, scope: 'student' as String?));
  final ValueNotifier<({String? id, String? scope})> data;

  void show(String? id, {String? scope = 'student'}) =>
      data.value = (id: id, scope: scope);

  Future<void> mount(
    WidgetTester tester, {
    bool dark = false,
    bool reducedMotion = false,
    double textScale = 1,
  }) async {
    addTearDown(data.dispose);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: dark ? darkThemeData : themeData,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: reducedMotion,
              textScaler: TextScaler.linear(textScale),
            ),
            child: child!,
          ),
          home: Scaffold(
            body: ValueListenableBuilder(
              valueListenable: data,
              builder: (context, value, child) => HomeServiceWorkspace(
                headerBuilder: (metrics) => SizedBox(
                  key: const ValueKey('home-page-header'),
                  height: metrics.height,
                ),
                viewportHeight: 900,
                mobile: MediaQuery.sizeOf(context).width < 600,
                attentionScope: value.scope,
                detailBuilder: (_, _) => const SizedBox(height: 180),
                summaryBuilder: (service, _) => HomeServiceSummaryData(
                  attentionKey: service == HomeService.attendance
                      ? value.id
                      : null,
                  eyebrow: service == HomeService.attendance && value.id != null
                      ? '출결 가능'
                      : null,
                  status: service == HomeService.attendance && value.id != null
                      ? '디지털 미디어 디자인과 인터랙션 프로그래밍 실습'
                      : '확인 중',
                  secondary:
                      service == HomeService.attendance && value.id != null
                      ? '10:00'
                      : null,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }
}
