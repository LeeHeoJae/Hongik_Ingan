import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hongik_ingan/core/presentation/app_motion.dart';
import 'package:hongik_ingan/core/theme/theme.dart';
import 'package:hongik_ingan/features/home/presentation/home_splash_messages.dart';
import 'package:hongik_ingan/features/home/presentation/widgets/home_splash_brand.dart';
import 'package:hongik_ingan/features/home/presentation/widgets/home_splash_space.dart';

import '../../../support/load_app_fonts.dart';

const _text = ValueKey('home-splash-text');
const _preview = ValueKey('preview');

Widget _subject({
  double width = 358,
  double scale = 1,
  double keyboard = 0,
  double viewportHeight = 844,
  bool animate = false,
  bool reduced = false,
  bool dark = false,
  List<String> messages = const ['공강 만세'],
  String? event,
  int revision = 0,
  VoidCallback? onInfo,
}) => ProviderScope(
  overrides: [homeSplashAnimationProvider.overrideWithValue(animate)],
  child: MaterialApp(
    theme: dark ? darkThemeData : themeData,
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          size: Size(390, viewportHeight),
          textScaler: TextScaler.linear(scale),
          viewInsets: EdgeInsets.only(bottom: keyboard),
          disableAnimations: reduced,
        ),
        child: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: RepaintBoundary(
              key: _preview,
              child: ColoredBox(
                color: Theme.of(context).scaffoldBackgroundColor,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: SizedBox(
                    width: width,
                    height: 120,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Align(
                          alignment: Alignment.topLeft,
                          child: Row(
                            children: [
                              Container(
                                key: const ValueKey('preview-logo'),
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF05014A),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(3),
                                  child: Image.asset(
                                    'assets/images/icon_foreground.png',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              HomeSplashBrand(
                                messages: messages,
                                event: event,
                                messageRevision: revision,
                                hidden: keyboard > 0,
                              ),
                              const Spacer(),
                              IconButton(
                                onPressed: onInfo ?? () {},
                                constraints: const BoxConstraints(
                                  minWidth: 48,
                                  minHeight: 48,
                                ),
                                icon: const Icon(Icons.info_outline_rounded),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  ),
);

Rect _bounds(WidgetTester tester, Finder finder) {
  final box = tester.renderObject<RenderBox>(finder);
  return [
        Offset.zero,
        Offset(box.size.width, 0),
        Offset(0, box.size.height),
        Offset(box.size.width, box.size.height),
      ]
      .map((point) => box.localToGlobal(point))
      .map((point) => Rect.fromLTWH(point.dx, point.dy, 0, 0))
      .reduce((a, b) => a.expandToInclude(b));
}

Widget _geometrySubject({
  Rect? obstacle,
  Widget? obstacleChild,
  bool contentOnly = false,
  bool offstage = false,
  double opacity = 1,
  double height = 300,
  double width = 600,
  double headerTop = 20,
  double headerScale = 1,
  double textScale = 1,
  bool animate = false,
  bool animateLayout = false,
}) => ProviderScope(
  overrides: [homeSplashAnimationProvider.overrideWithValue(animate)],
  child: MaterialApp(
    theme: themeData,
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              height: height,
              child: HomeSplashSpace(
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    AnimatedPositioned(
                      duration: animateLayout
                          ? AppMotion.layoutDuration
                          : Duration.zero,
                      curve: Curves.easeInOutCubic,
                      top: headerTop,
                      left: 16,
                      right: 16,
                      child: Row(
                        children: [
                          const HomeSplashObstacle(
                            child: SizedBox(width: 44, height: 44),
                          ),
                          const SizedBox(width: 12),
                          HomeSplashBrand(
                            titleSize: 27 * headerScale,
                            messages: const ['공강 만세!'],
                          ),
                          const Spacer(),
                          HomeSplashObstacle(
                            child: IconButton(
                              onPressed: () {},
                              icon: const Icon(Icons.info_outline),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (obstacle != null)
                      Positioned.fromRect(
                        rect: obstacle,
                        child: Offstage(
                          offstage: offstage,
                          child: Opacity(
                            opacity: opacity,
                            child: contentOnly
                                ? HomeSplashContent(
                                    child: ColoredBox(
                                      color: Colors.blue,
                                      child:
                                          obstacleChild ??
                                          const SizedBox.expand(),
                                    ),
                                  )
                                : HomeSplashObstacle(
                                    child:
                                        obstacleChild ??
                                        const SizedBox.expand(),
                                  ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  ),
);

void _expectAnchor(WidgetTester tester) {
  final text = tester.renderObject<RenderBox>(find.byKey(_text));
  final midpoint = text.localToGlobal(Offset(text.size.width / 2, 0));
  final corner = tester.getRect(find.text('홍익인간')).bottomRight;
  expect((midpoint - corner).distance, lessThan(0.01));
}

void main() {
  test('picks the event for the day from yearly and dated ranges', () {
    const events = <HomeSplashEvent>[
      (from: '2027-05-12', to: '2027-05-14', text: '대동제'),
      (from: '12-30', to: '01-02', text: '연말연시'),
      ...homeSplashEvents,
    ];
    for (final (day, expected) in [
      ('2027-05-11', null),
      ('2027-05-12', '대동제'),
      ('2027-05-14', '대동제'),
      ('2028-05-12', null),
      ('2026-12-25', '메리 크리스마스!'),
      ('2026-12-26', null),
      ('2026-12-31', '연말연시'),
      ('2027-01-01', '연말연시'),
      ('2027-01-03', null),
    ]) {
      expect(homeSplashEventFor(day, events), expected, reason: day);
    }
    expect(homeSplashEventFor('2027-01-01', homeSplashEvents), isNotNull);
  });

  testWidgets('shows the event first and returns to messages on change', (
    tester,
  ) async {
    await tester.runAsync(loadAppFonts);
    String? shown() => tester.widget<Text>(find.byKey(_text)).data;
    await tester.pumpWidget(_subject(event: '성탄'));
    expect(shown(), '성탄');
    // Remote messages arriving later keep the phrase on screen.
    await tester.pumpWidget(
      _subject(event: '성탄', messages: const ['공강 만세', '추가']),
    );
    expect(shown(), '성탄');
    await tester.pumpWidget(_subject(event: '성탄', revision: 1));
    expect(shown(), '공강 만세');
    await tester.pumpWidget(
      _subject(event: '성탄', revision: 1, messages: const ['추가', '공강 만세']),
    );
    expect(shown(), '공강 만세');
    // An event received after launch replaces the current phrase once.
    await tester.pumpWidget(_subject(event: '대동제', revision: 1));
    expect(shown(), '대동제');
    await tester.pumpWidget(_subject(revision: 1));
    expect(shown(), '공강 만세');
  });

  for (final slivers in [false, true]) {
    testWidgets(
      'keeps splash visible while internal content scrolls (slivers: $slivers)',
      (tester) async {
        await tester.runAsync(loadAppFonts);
        final controller = ScrollController();
        addTearDown(controller.dispose);
        for (final width in [390.0, 600.0]) {
          await tester.pumpWidget(_geometrySubject(width: width));
          await tester.pumpAndSettle();
          final splash = _bounds(tester, find.byKey(_text));
          final viewport = Rect.fromLTWH(
            splash.left,
            splash.top,
            splash.width,
            80,
          );
          final rows = List<Widget>.generate(
            20,
            (index) => HomeSplashContent(
              // The real workspace registers content INSIDE its scroll view.
              child: SizedBox(
                height: 40,
                child: index.isEven
                    ? const Text('SCROLLING CONTENT')
                    : const SizedBox.shrink(),
              ),
            ),
          );
          await tester.pumpWidget(
            _geometrySubject(
              width: width,
              obstacle: viewport,
              contentOnly: true,
              obstacleChild: slivers
                  ? ListView(controller: controller, children: rows)
                  : SingleChildScrollView(
                      controller: controller,
                      child: Column(children: rows),
                    ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.byKey(_text), findsOneWidget);
          final initialBounds = _bounds(tester, find.byKey(_text));
          for (final offset in [20.0, 40.0, 80.0, 120.0, 0.0]) {
            controller.jumpTo(offset);
            await tester.pumpAndSettle();
            expect(find.byKey(_text), findsOneWidget);
            expect(_bounds(tester, find.byKey(_text)), initialBounds);
          }
          expect(tester.takeException(), isNull);
        }
      },
    );
  }

  testWidgets(
    'permits shallow text overlap but protects text centers and controls',
    (tester) async {
      await tester.runAsync(loadAppFonts);
      var visible = true;
      Widget subject(
        double edge, {
        bool button = false,
        bool fromBottom = false,
        double fontSize = 20,
      }) => MaterialApp(
        home: Scaffold(
          body: HomeSplashSpace(
            child: Stack(
              children: [
                Positioned(
                  left: 100,
                  top: 100,
                  width: 100,
                  child: HomeSplashContent(
                    child: Semantics(
                      button: button,
                      child: Text(
                        'TEXT',
                        style: TextStyle(
                          fontFamily: 'Pretendard',
                          fontSize: fontSize,
                          height: 1,
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 100,
                  top: fromBottom ? edge : edge - 10,
                  width: 100,
                  height: 10,
                  child: HomeSplashGuard(
                    polygon: const [
                      Offset.zero,
                      Offset(100, 0),
                      Offset(100, 10),
                      Offset(0, 10),
                    ],
                    onVisibilityChanged: (value) => visible = value,
                    child: const ColoredBox(color: Colors.yellow),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      for (final fontSize in [20.0, 40.0]) {
        await tester.pumpWidget(subject(20, fontSize: fontSize));
        await tester.pumpAndSettle();
        final text = tester.renderObject<RenderParagraph>(find.text('TEXT'));
        final glyph = text
            .getBoxesForSelection(
              const TextSelection(baseOffset: 0, extentOffset: 4),
            )
            .first
            .toRect();
        final top = text.localToGlobal(glyph.topLeft).dy;
        final bottom = text.localToGlobal(glyph.bottomRight).dy;
        for (final fromBottom in [false, true]) {
          double edge(double overlap) =>
              fromBottom ? bottom - overlap : top + overlap;
          Future<void> check(
            double overlap,
            bool expected, {
            bool button = false,
          }) async {
            await tester.pumpWidget(
              subject(
                edge(overlap),
                button: button,
                fromBottom: fromBottom,
                fontSize: fontSize,
              ),
            );
            await tester.pumpAndSettle();
            expect(visible, expected);
          }

          // These edge overlaps were hidden by the previous 25% / 6px rule.
          final overlap = fontSize == 20 ? glyph.height * 0.3 : 7.0;
          await check(overlap, true);
          await check(glyph.height / 2, false);
          if (fontSize == 40) await check(9, false);
          await check(overlap, true);
          await check(2, false, button: true);
        }
      }
    },
  );

  testWidgets(
    'follows current animated header coordinates without visibility oscillation',
    (tester) async {
      await tester.runAsync(loadAppFonts);
      await tester.pumpWidget(_geometrySubject(animateLayout: true));
      await tester.pumpAndSettle();
      final original = _bounds(tester, find.byKey(_text));
      final size = tester.getSize(find.byType(HomeSplashBrand));
      final obstacle = Rect.fromCenter(
        center: original.center + const Offset(0, 120),
        width: 24,
        height: 24,
      );
      var transitions = 0;
      var lastVisible = true;
      for (final top in [140.0, 20.0]) {
        await tester.pumpWidget(
          _geometrySubject(
            headerTop: top,
            animateLayout: true,
            obstacle: obstacle,
          ),
        );
        for (var frame = 0; frame < 30; frame++) {
          await tester.pump(const Duration(milliseconds: 16));
          final visible = find.byKey(_text).evaluate().isNotEmpty;
          if (visible != lastVisible) transitions++;
          lastVisible = visible;
          expect(tester.getSize(find.byType(HomeSplashBrand)), size);
          expect(tester.takeException(), isNull);
        }
        expect(lastVisible, top == 20);
      }
      expect(transitions, 2);
      _expectAnchor(tester);
    },
  );

  testWidgets(
    'uses actual space with large text and transformed mobile headers',
    (tester) async {
      await tester.runAsync(loadAppFonts);
      for (final scale in [1.0, 1.5, 2.0]) {
        await tester.pumpWidget(
          _geometrySubject(height: 220, headerScale: 1.3, textScale: scale),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(_text), findsOneWidget);
        _expectAnchor(tester);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'hides for a real target and restores the same copy without moving the header',
    (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        await tester.runAsync(loadAppFonts);
        await tester.pumpWidget(_geometrySubject());
        await tester.pumpAndSettle();
        final header = tester.getRect(find.byType(HomeSplashBrand));
        final obstacle = Rect.fromCenter(
          center: _bounds(tester, find.byKey(_text)).center,
          width: 20,
          height: 20,
        );
        await tester.pumpWidget(_geometrySubject(obstacle: obstacle));
        await tester.pumpAndSettle();
        expect(find.byKey(_text), findsNothing);
        expect(find.semantics.byLabel('공강 만세!'), findsNothing);
        expect(tester.getRect(find.byType(HomeSplashBrand)), header);
        await tester.pumpWidget(
          _geometrySubject(obstacle: obstacle, offstage: true),
        );
        await tester.pumpAndSettle();
        expect(tester.widget<Text>(find.byKey(_text)).data, '공강 만세!');
        expect(find.semantics.byLabel('공강 만세!'), findsOne);
        expect(tester.getRect(find.byType(HomeSplashBrand)), header);
        _expectAnchor(tester);
      } finally {
        semantics.dispose();
      }
    },
  );

  testWidgets(
    'allows empty card padding but protects visible glyphs and controls',
    (tester) async {
      await tester.runAsync(loadAppFonts);
      await tester.pumpWidget(_geometrySubject());
      await tester.pumpAndSettle();
      final obstacle = Rect.fromCenter(
        center: _bounds(tester, find.byKey(_text)).center,
        width: 24,
        height: 24,
      );
      await tester.pumpWidget(
        _geometrySubject(obstacle: obstacle, contentOnly: true),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(_text), findsOneWidget);
      await tester.pumpWidget(
        _geometrySubject(
          obstacle: obstacle,
          contentOnly: true,
          obstacleChild: const Text('X'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(_text), findsNothing);
      await tester.pumpWidget(
        _geometrySubject(
          obstacle: obstacle,
          contentOnly: true,
          opacity: 0,
          obstacleChild: const Text('X'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(_text), findsOneWidget);
      await tester.pumpWidget(
        _geometrySubject(
          obstacle: obstacle,
          contentOnly: true,
          obstacleChild: Semantics(
            button: true,
            child: const SizedBox.expand(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(_text), findsNothing);
    },
  );

  testWidgets(
    'clips against the real viewport and stops pulsing while blocked',
    (tester) async {
      await tester.runAsync(loadAppFonts);
      await tester.pumpWidget(_geometrySubject(height: 140, headerTop: 100));
      await tester.pumpAndSettle();
      expect(find.byKey(_text), findsNothing);
      await tester.pumpWidget(_geometrySubject(height: 220, headerTop: 100));
      await tester.pumpAndSettle();
      expect(find.byKey(_text), findsOneWidget);
      final obstacle = Rect.fromCenter(
        center: _bounds(tester, find.byKey(_text)).center,
        width: 20,
        height: 20,
      );
      await tester.pumpWidget(
        _geometrySubject(
          height: 220,
          headerTop: 100,
          animate: true,
          obstacle: obstacle,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(_text), findsNothing);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byKey(_text), findsNothing);
    },
  );

  testWidgets('active messages ignore header width when selected', (
    tester,
  ) async {
    await tester.runAsync(loadAppFonts);
    expect(homeSplashMessages, isNotEmpty);
    for (final scenario in [
      (228.0, 1.0),
      (275.0, 1.0),
      (358.0, 1.0),
      (358.0, 1.2),
    ]) {
      for (final (index, message) in homeSplashMessages.indexed) {
        await tester.pumpWidget(
          _subject(width: scenario.$1, scale: scenario.$2, messages: [message]),
        );
        await tester.pump();
        expect(tester.takeException(), isNull, reason: 'active ${index + 1}');
        expect(
          find.byKey(_text),
          findsOneWidget,
          reason: 'active ${index + 1}',
        );
        expect(tester.widget<Text>(find.byKey(_text)).data, message);
        _expectAnchor(tester);
      }
    }
  });
  testWidgets('top-edge midpoint stays on the title corner while pulsing', (
    tester,
  ) async {
    await tester.runAsync(loadAppFonts);
    for (final text in ['공강!', '공강 만세']) {
      await tester.pumpWidget(_subject(messages: [text], animate: true));
      await tester.pump();
      for (var frame = 0; frame < 4; frame++) {
        _expectAnchor(tester);
        await tester.pump(const Duration(milliseconds: 125));
      }
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('title aligns with the logo without reserving splash height', (
    tester,
  ) async {
    await tester.runAsync(loadAppFonts);
    for (final scale in [1.0, 1.2]) {
      await tester.pumpWidget(
        _subject(scale: scale, messages: const ['공강 만세!']),
      );
      await tester.pumpAndSettle();
      final title = tester.getRect(find.text('홍익인간'));
      final logo = tester.getRect(find.byKey(const ValueKey('preview-logo')));
      final brand = tester.getRect(find.byType(HomeSplashBrand));
      expect(title.center.dy, closeTo(logo.center.dy, 0.01));
      expect(brand, tester.getRect(find.text('홍익인간')));
      _expectAnchor(tester);
    }
  });
  testWidgets('does not hide solely because of viewport height or large text', (
    tester,
  ) async {
    await tester.runAsync(loadAppFonts);
    await tester.pumpWidget(_subject(viewportHeight: 620));
    await tester.pumpAndSettle();
    expect(find.byKey(_text), findsOneWidget);
    expect(find.text('신속 출결'), findsNothing);
    expect(
      tester.widget<Text>(find.byKey(_text)).style!.fontFamily,
      'Pretendard',
    );
    await tester.pumpWidget(_subject(viewportHeight: 844, scale: 1.5));
    await tester.pumpAndSettle();
    expect(find.byKey(_text), findsOneWidget);
  });
  testWidgets(
    'default copy overlays standard headers without increasing their height',
    (tester) async {
      await tester.runAsync(loadAppFonts);
      for (final width in [275.0, 358.0]) {
        await tester.pumpWidget(
          _subject(width: width, messages: homeSplashMessages),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(_text), findsOneWidget);
        final brand = tester.getRect(find.byType(HomeSplashBrand));
        expect(brand, tester.getRect(find.text('홍익인간')));
        _expectAnchor(tester);
        expect(find.text('신속 출결'), findsNothing);
      }
      await tester.pumpWidget(_subject(scale: 1.2, messages: const ['공강 만세!']));
      await tester.pumpAndSettle();
      expect(find.byKey(_text), findsOneWidget);
      expect(
        tester.getRect(find.byType(HomeSplashBrand)),
        tester.getRect(find.text('홍익인간')),
      );
    },
  );
  testWidgets('rotated splash overlays headers in both themes and widths', (
    tester,
  ) async {
    await tester.runAsync(loadAppFonts);
    await tester.runAsync(() async {
      await (FontLoader(
        'MaterialIcons',
      )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    });
    for (final dark in [false, true]) {
      for (final width in [288.0, 358.0, 340.0]) {
        await tester.pumpWidget(
          _subject(
            width: width,
            dark: dark,
            messages: const ['상태 이상: 집 가고 싶음'],
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(_text), findsOneWidget);
        final brand = tester.getRect(find.byType(HomeSplashBrand));
        _expectAnchor(tester);
        expect(brand, tester.getRect(find.text('홍익인간')));
        expect(find.text('신속 출결'), findsNothing);
        expect(tester.takeException(), isNull);
        const directory = String.fromEnvironment('SPLASH_PREVIEW_DIR');
        if (directory.isNotEmpty) {
          final boundary = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(_preview),
          );
          await tester.runAsync(() async {
            final image = await boundary.toImage(pixelRatio: 2);
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            image.dispose();
            final file = File(
              '$directory/header-${dark ? 'dark' : 'light'}-${width.toInt()}.png',
            );
            await file.parent.create(recursive: true);
            await file.writeAsBytes(bytes!.buffer.asUint8List());
          });
        }
      }
    }
  });

  testWidgets('keeps the random choice when width changes', (tester) async {
    await tester.runAsync(loadAppFonts);
    const message = '캠퍼스가 미로인가요?';
    const messages = [message];
    await tester.pumpWidget(_subject(width: 228, messages: messages));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(_text)).data, message);
    await tester.pumpWidget(
      _subject(width: 358, dark: true, messages: messages),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(_text)).data, message);
    await tester.pumpWidget(_subject(width: 228, messages: messages));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(_text)).data, message);
    await tester.pumpWidget(_subject(width: 358, messages: messages));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(_text)).data, message);
  });

  testWidgets('hides on keyboard and invalid copy', (tester) async {
    await tester.runAsync(loadAppFonts);
    for (final subject in [
      _subject(keyboard: 300),
      _subject(messages: const []),
      _subject(messages: const ['', '  ', 'first\nsecond']),
    ]) {
      await tester.pumpWidget(subject);
      await tester.pumpAndSettle();
      expect(find.byKey(_text), findsNothing);
      expect(find.text('홍익인간'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(_subject());
    await tester.pumpAndSettle();
    expect(find.byKey(_text), findsOneWidget);
  });

  testWidgets(
    'pulse repeats without changing layout and respects reduced motion',
    (tester) async {
      await tester.runAsync(loadAppFonts);
      await tester.pumpWidget(_subject(animate: true));
      await tester.pump();
      final layout = tester.getRect(find.byType(HomeSplashBrand));
      final maximum = _bounds(tester, find.byKey(_text));
      await tester.pump(const Duration(milliseconds: 250));
      expect(
        _bounds(tester, find.byKey(_text)).width / maximum.width,
        closeTo(1.7 / 1.8, 0.002),
      );
      expect(tester.getRect(find.byType(HomeSplashBrand)), layout);
      await tester.pump(const Duration(milliseconds: 250));
      expect(
        _bounds(tester, find.byKey(_text)).width,
        closeTo(maximum.width, 0.01),
      );
      await tester.pumpWidget(_subject(animate: true, reduced: true));
      await tester.pumpAndSettle();
      final still = _bounds(tester, find.byKey(_text));
      await tester.pump(const Duration(milliseconds: 250));
      expect(_bounds(tester, find.byKey(_text)), still);
      expect(tester.binding.hasScheduledFrame, isFalse);
    },
  );

  testWidgets('does not block adjacent information button', (tester) async {
    var taps = 0;
    await tester.pumpWidget(_subject(onInfo: () => taps++));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(IconButton));
    expect(taps, 1);
  });

  testWidgets('does not re-run geometry hit-testing during steady pulsing', (
    tester,
  ) async {
    await tester.runAsync(loadAppFonts);
    var geometryChecks = 0;
    await tester.pumpWidget(
      _geometrySubject(
        animate: true,
        obstacle: const Rect.fromLTWH(0, 0, 320, 160),
        contentOnly: true,
        obstacleChild: Align(
          alignment: Alignment.bottomRight,
          child: _ClipProbe(
            onDescribeClip: () => geometryChecks++,
            child: const SizedBox(width: 24, height: 24),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.byKey(_text), findsOneWidget);
    final settledChecks = geometryChecks;
    expect(settledChecks, greaterThan(0));
    for (var frame = 0; frame < 10; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(geometryChecks, settledChecks);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

class _ClipProbe extends SingleChildRenderObjectWidget {
  const _ClipProbe({required this.onDescribeClip, required super.child});

  final VoidCallback onDescribeClip;

  @override
  _ClipProbeBox createRenderObject(BuildContext context) =>
      _ClipProbeBox(onDescribeClip);

  @override
  void updateRenderObject(BuildContext context, _ClipProbeBox renderObject) {
    renderObject.onDescribeClip = onDescribeClip;
  }
}

class _ClipProbeBox extends RenderProxyBox {
  _ClipProbeBox(this.onDescribeClip);

  VoidCallback onDescribeClip;

  @override
  Rect? describeApproximatePaintClip(RenderObject child) {
    onDescribeClip();
    return super.describeApproximatePaintClip(child);
  }
}
