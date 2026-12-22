import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hongik_ingan/core/theme/theme.dart';
import 'package:hongik_ingan/features/attendance/presentation/attendance_status_message.dart';

import '../../../support/load_app_fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await loadAppFonts();
  });

  for (final width in [390.0, 1200.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('status icon centers on the first line at $width / $scale', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        const title = '출결 가능한 수업이 없어요';
        const referenceKey = ValueKey('first-line-reference');

        for (final theme in [themeData, darkThemeData]) {
          double? singleLineHeight;
          for (final contentWidth in [width - 32, 120.0]) {
            await tester.pumpWidget(
              MaterialApp(
                theme: theme,
                home: MediaQuery(
                  data: MediaQueryData(
                    size: Size(width, 900),
                    textScaler: TextScaler.linear(scale),
                  ),
                  child: Scaffold(
                    body: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '출결',
                          key: referenceKey,
                          style: theme.textTheme.bodyMedium!.copyWith(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            height: 1.4,
                          ),
                        ),
                        SizedBox(
                          width: contentWidth,
                          child: const AttendanceStatusMessage(
                            title: title,
                            icon: Icons.schedule_rounded,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
            final lineHeight = tester.getSize(find.byKey(referenceKey)).height;
            final titleRect = tester.getRect(find.text(title));
            final iconRect = tester.getRect(
              find.byIcon(Icons.schedule_rounded),
            );
            expect(
              iconRect.center.dy,
              closeTo(titleRect.top + lineHeight / 2, 0.5),
            );
            expect(iconRect.width, 20);
            singleLineHeight ??= lineHeight;
            if (contentWidth == 120) {
              expect(titleRect.height, greaterThan(singleLineHeight));
            }
            expect(tester.takeException(), isNull);
          }
        }
      });
    }
  }

  for (final width in [320.0, 390.0, 1200.0]) {
    testWidgets('status typography stays consistent across themes at $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      TextStyle? lightStyle;
      Size? lightSize;
      for (final theme in [themeData, darkThemeData]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: const Scaffold(
              body: Padding(
                padding: EdgeInsets.all(16),
                child: AttendanceStatusMessage(
                  title: '로그인이 필요해요',
                  icon: Icons.lock_outline_rounded,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final title = find.text('로그인이 필요해요');
        final style = tester.widget<Text>(title).style!;
        if (lightStyle == null) {
          lightStyle = style;
          lightSize = tester.getSize(title);
        } else {
          expect(style.fontSize, lightStyle.fontSize);
          expect(style.fontWeight, lightStyle.fontWeight);
          expect(style.height, lightStyle.height);
          expect(tester.getSize(title), lightSize);
        }
        expect(tester.takeException(), isNull);
      }
    });
  }

  testWidgets('empty mobile descriptions reclaim their height and gap', (
    tester,
  ) async {
    Widget mobile(String? description) => MaterialApp(
      theme: themeData,
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 320,
            child: AttendanceStatusMessage(
              key: const ValueKey('mobile-status'),
              title: '출결 가능한 수업이 없어요',
              icon: Icons.schedule_rounded,
              description: description,
            ),
          ),
        ),
      ),
    );
    final slot = find.byKey(const ValueKey('mobile-status'));
    await tester.pumpWidget(mobile(null));
    final emptyHeight = tester.getSize(slot).height;
    for (final empty in ['', '  \n  ']) {
      await tester.pumpWidget(mobile(empty));
      expect(tester.getSize(slot).height, emptyHeight);
    }
    await tester.pumpWidget(mobile('네트워크 연결을 확인해 주세요.'));
    expect(tester.getSize(slot).height, greaterThan(emptyHeight));
    expect(find.text('네트워크 연결을 확인해 주세요.'), findsOneWidget);
    expect(find.byType(Scrollable), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final width in [390.0, 1200.0]) {
    for (final scale in [1.0, 2.0]) {
      for (final prominent in [false, true]) {
        testWidgets(
          'a description fades in below a fixed title at $width / $scale, prominent=$prominent',
          (tester) async {
            tester.view.physicalSize = Size(width, 900);
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);
            const title = '로그인이 필요해요';
            const description = '세션이 만료됐어요.';
            const slotKey = ValueKey('status-slot');

            Widget subject(String? message, {bool reduceMotion = false}) =>
                MaterialApp(
                  theme: themeData,
                  home: MediaQuery(
                    data: MediaQueryData(
                      size: Size(width, 900),
                      textScaler: TextScaler.linear(scale),
                      disableAnimations: reduceMotion,
                    ),
                    child: Scaffold(
                      body: Align(
                        alignment: Alignment.topLeft,
                        child: SizedBox(
                          width: 350,
                          child: AttendanceStatusMessage(
                            key: slotKey,
                            title: title,
                            icon: Icons.lock_outline_rounded,
                            description: message,
                            isProminent: prominent,
                          ),
                        ),
                      ),
                    ),
                  ),
                );

            double opacity() => tester
                .widget<Opacity>(
                  find.ancestor(
                    of: find.text(description),
                    matching: find.byType(Opacity),
                  ),
                )
                .opacity;

            await tester.pumpWidget(subject(null));
            final empty = tester.getRect(find.byKey(slotKey));
            final emptyTitle = tester.getRect(find.text(title));
            // Without a description nothing is reserved for one.
            expect(emptyTitle.center.dy, closeTo(empty.center.dy, 0.5));

            await tester.pumpWidget(subject(description));
            await tester.pump(const Duration(milliseconds: 110));
            expect(opacity(), inExclusiveRange(0, 1));
            expect(tester.getRect(find.text(title)), emptyTitle);
            await tester.pumpAndSettle();
            expect(opacity(), 1);
            expect(
              tester.getSize(find.byKey(slotKey)).height,
              greaterThan(empty.height),
            );
            expect(
              tester.getTopLeft(find.text(description)).dx,
              closeTo(emptyTitle.left, 0.01),
            );

            await tester.pumpWidget(subject(null));
            expect(tester.getRect(find.byKey(slotKey)), empty);
            await tester.pumpWidget(subject(description, reduceMotion: true));
            await tester.pump();
            expect(opacity(), 1);
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  }

  final message = List.generate(
    15,
    (i) => '서버 응답 $i: 로그인을 확인하지 못했어요.',
  ).join('\n');

  Widget subject(String? description, {bool dark = false}) => MaterialApp(
    theme: (dark ? darkThemeData : themeData).copyWith(
      platform: TargetPlatform.windows,
    ),
    home: Scaffold(
      body: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 320,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AttendanceStatusMessage(
                title: '로그인하지 못했어요',
                description: description,
                icon: Icons.error_outline_rounded,
                isError: true,
              ),
              TextButton(onPressed: () {}, child: const Text('다음 입력')),
            ],
          ),
        ),
      ),
    ),
  );

  for (final dark in [false, true]) {
    testWidgets('a long error is shown whole, without its own scroll ($dark)', (
      tester,
    ) async {
      await tester.pumpWidget(subject(message, dark: dark));
      await tester.pumpAndSettle();
      final text = tester.getRect(find.text(message));
      expect(find.byType(Scrollable), findsNothing);
      expect(
        tester.getRect(find.byType(AttendanceStatusMessage)).bottom,
        text.bottom,
      );
      expect(
        tester.getRect(find.byType(TextButton)).top,
        greaterThanOrEqualTo(text.bottom),
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('showing and clearing an error never moves keyboard focus', (
    tester,
  ) async {
    await tester.pumpWidget(subject(null));
    final buttonFocus = Focus.of(tester.element(find.text('다음 입력')));
    buttonFocus.requestFocus();
    await tester.pump();
    for (final description in [message, null, message]) {
      await tester.pumpWidget(subject(description));
      await tester.pumpAndSettle();
      expect(buttonFocus.hasFocus, isTrue);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('descriptions of any length do not add a tab stop', (
    tester,
  ) async {
    for (final description in [null, '정보를 확인해 주세요.', message]) {
      await tester.pumpWidget(subject(description));
      await tester.pumpAndSettle();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      expect(Focus.of(tester.element(find.text('다음 입력'))).hasFocus, isTrue);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('screen readers hear one live message as it changes', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(subject(null));
    final title = find.bySemanticsLabel('로그인하지 못했어요');
    expect(title, findsOneWidget);
    final id = tester.getSemantics(title).id;
    await tester.pumpWidget(subject(message));
    await tester.pumpAndSettle();
    final announcement = find.bySemanticsLabel('로그인하지 못했어요\n$message');
    expect(announcement, findsOneWidget);
    final node = tester.getSemantics(announcement);
    expect(node.id, id);
    expect(node.flagsCollection.isLiveRegion, isTrue);
    semantics.dispose();
  });
}
