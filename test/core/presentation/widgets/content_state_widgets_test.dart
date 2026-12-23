import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hongik_ingan/core/presentation/widgets/content_loading_skeleton.dart';
import 'package:hongik_ingan/core/presentation/widgets/content_state_message.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:hongik_ingan/core/theme/theme.dart';

void main() {
  testWidgets('compact loading hides actions and exposes a live status', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CompactContentStateMessage(
            icon: Icons.refresh,
            title: 'Loading',
            message: 'Please wait',
            isLoading: true,
            actionLabel: 'Retry',
          ),
        ),
      ),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
    final status = tester
        .widgetList<Semantics>(find.byType(Semantics))
        .singleWhere(
          (widget) => widget.properties.label == 'Loading. Please wait',
        );
    expect(status.properties.liveRegion, isTrue);
  });

  testWidgets('compact error allows retry with an accessible touch target', (
    tester,
  ) async {
    var retries = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CompactContentStateMessage(
            icon: Icons.wifi_off_rounded,
            title: 'Failed',
            message: 'Check connection',
            tone: ContentStateTone.error,
            actionLabel: 'Retry',
            onAction: () => retries++,
          ),
        ),
      ),
    );
    expect(
      tester.widget<Icon>(find.byIcon(Icons.wifi_off_rounded)).color,
      HongikPalette.light.brandRed,
    );
    expect(
      tester.getSize(find.byType(FilledButton)).height,
      greaterThanOrEqualTo(44),
    );
    await tester.tap(find.text('Retry'));
    expect(retries, 1);
  });

  testWidgets('큰 글자에서는 가로형 안내의 버튼을 글 아래에 둔다', (tester) async {
    for (final scale in [1.0, 2.0]) {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: 288,
                  child: CompactContentStateMessage(
                    icon: Icons.wifi_off_rounded,
                    title: '불러오지 못했어요',
                    message: '연결을 확인해 주세요.',
                    actionLabel: '다시 시도',
                    onAction: () {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final message = tester.getRect(find.text('연결을 확인해 주세요.'));
      final button = tester.getRect(find.byType(FilledButton));
      if (scale == 1) {
        expect(button.left, greaterThan(message.right));
      } else {
        expect(button.top, greaterThan(message.bottom));
        expect(button.width, 260);
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('제목과 내용은 한 번만 읽고 버튼은 따로 읽는다', (tester) async {
    for (final message in [
      CompactContentStateMessage(
        icon: Icons.wifi_off_rounded,
        title: '제목',
        message: '내용',
        actionLabel: '다시 시도',
        onAction: () {},
      ),
      ContentStateMessage(
        icon: Icons.wifi_off_rounded,
        title: '제목',
        message: '내용',
        actionLabel: '다시 시도',
        onAction: () {},
      ),
    ]) {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: message)));
      expect(find.semantics.byLabel('제목. 내용'), findsOne);
      expect(find.semantics.byLabel('다시 시도'), findsOne);
      expect(find.semantics.byLabel(RegExp('제목')), findsOne);
    }
  });

  testWidgets('채운 버튼은 오류의 다시 시도에만 쓴다', (tester) async {
    Future<Color?> background(ContentStateTone tone) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: themeData,
          home: Scaffold(
            body: CompactContentStateMessage(
              icon: Icons.no_food_rounded,
              title: '등록된 메뉴가 없어요',
              message: '',
              tone: tone,
              actionLabel: '새로고침',
              onAction: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return tester
          .widget<Material>(
            find.descendant(
              of: find.byType(FilledButton),
              matching: find.byType(Material),
            ),
          )
          .color;
    }

    expect(
      await background(ContentStateTone.error),
      themeData.colorScheme.primary,
    );
    expect(await background(ContentStateTone.neutral), AppColor.hkTonalSurface);
  });

  testWidgets('오류 상태는 오류 색상과 해결 행동을 명확히 표시한다', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ContentStateMessage(
            icon: Icons.wifi_off_rounded,
            title: '정보를 불러오지 못했습니다',
            message: '네트워크 연결을 확인해주세요.',
            tone: ContentStateTone.error,
            actionLabel: '다시 시도',
            onAction: () {},
          ),
        ),
      ),
    );

    final icon = tester.widget<Icon>(find.byIcon(Icons.wifi_off_rounded));
    final buttonSize = tester.getSize(find.byType(FilledButton));
    expect(icon.color, HongikPalette.light.brandRed);
    expect(buttonSize.height, greaterThanOrEqualTo(48));
    final semanticsLabels = tester
        .widgetList<Semantics>(find.byType(Semantics))
        .map((widget) => widget.properties.label);
    expect(semanticsLabels, contains('정보를 불러오지 못했습니다. 네트워크 연결을 확인해주세요.'));
  });

  testWidgets('큰 글자와 낮은 높이에서도 상태 메시지를 스크롤할 수 있다', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(2)),
          child: Center(
            child: SizedBox(
              width: 280,
              height: 180,
              child: ContentStateMessage(
                icon: Icons.no_food_rounded,
                title: '운영하지 않는 날입니다',
                message: '선택한 날짜에는 식당을 운영하지 않습니다.',
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.byType(SingleChildScrollView), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('로딩 스켈레톤은 스크린리더에 로딩 상태를 알린다', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(height: 360, child: ContentLoadingSkeleton()),
        ),
      ),
    );

    expect(find.bySemanticsLabel('정보를 불러오는 중이에요'), findsOneWidget);
  });
}
