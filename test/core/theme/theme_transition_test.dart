import 'package:flutter_test/flutter_test.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_segmented_selector.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:hongik_ingan/core/theme/theme.dart';
import 'package:hongik_ingan/features/home/presentation/layouts/home_service_effects.dart';
import 'package:hongik_ingan/features/seat/domain/seat.dart';
import 'package:hongik_ingan/features/seat/presentation/widgets/seat_status_cards.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('남색 주요 버튼은 누르면 밝아져 눌림이 보인다', () {
    final background = themeData.filledButtonTheme.style!.backgroundColor!;
    final normal = background.resolve({})!;
    final hovered = background.resolve({WidgetState.hovered})!;
    final pressed = background.resolve({WidgetState.pressed})!;
    expect(normal, AppColor.hkMidnightBlue);
    expect(hovered.computeLuminance(), greaterThan(normal.computeLuminance()));
    expect(pressed.computeLuminance(), greaterThan(hovered.computeLuminance()));
  });

  testWidgets(
    'tonalButtonStyle and AppSegmentedSelector interpolate smoothly across brightness midpoint',
    (tester) async {
      final snapshots =
          <
            double,
            ({
              Color buttonBg,
              Color buttonFg,
              Color buttonSide,
              Color selectorThumb,
              Color selectorBaseText,
              Color mutedOutline,
              Color cardShadow,
              Color brandNavy,
              Color brandName,
              Color seatIcon,
              Color menuIcon,
            })
          >{};

      for (final t in [0.0, 0.49, 0.51, 1.0]) {
        final theme = ThemeData.lerp(themeData, darkThemeData, t);
        late ButtonStyle tonalStyle;
        late HongikPalette palette;

        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  tonalStyle = tonalButtonStyle(context);
                  palette =
                      Theme.of(context).extension<HongikPalette>() ??
                      HongikPalette.light;
                  return Column(
                    children: [
                      FilledButton(
                        style: tonalStyle,
                        onPressed: () {},
                        child: const Text('닫기'),
                      ),
                      AppSegmentedSelector<String>(
                        items: const ['A', 'B'],
                        selectedItem: 'A',
                        labelOf: (item) => item,
                        onSelected: (_) {},
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        );

        final thumbBox = tester.widget<DecoratedBox>(
          find.byKey(const ValueKey('app-segmented-selection')),
        );
        final thumbDecoration = thumbBox.decoration as BoxDecoration;
        final baseText = tester.widget<Text>(
          find.byKey(const ValueKey('segmented-base-0')),
        );
        snapshots[t] = (
          buttonBg: tonalStyle.backgroundColor!.resolve(const {})!,
          buttonFg: tonalStyle.foregroundColor!.resolve(const {})!,
          buttonSide: tonalStyle.side!.resolve(const {})!.color,
          selectorThumb: thumbDecoration.color!,
          selectorBaseText: baseText.style!.color!,
          mutedOutline: palette.mutedCardOutline,
          cardShadow: palette.cardShadow,
          brandNavy: palette.brandNavy,
          brandName: palette.brandName,
          seatIcon: palette.seatIcon,
          menuIcon: palette.menuIcon,
        );
      }

      void expectNoMidpointJump(Color before, Color after, String label) {
        final dr = (before.r - after.r).abs();
        final dg = (before.g - after.g).abs();
        final db = (before.b - after.b).abs();
        final da = (before.a - after.a).abs();
        expect(
          [dr, dg, db, da].reduce((a, b) => a > b ? a : b),
          lessThan(0.05),
          reason: '$label jumped across theme midpoint ($before -> $after)',
        );
      }

      final before = snapshots[0.49]!;
      final after = snapshots[0.51]!;
      expectNoMidpointJump(before.buttonBg, after.buttonBg, 'tonal background');
      expectNoMidpointJump(before.buttonFg, after.buttonFg, 'tonal foreground');
      expectNoMidpointJump(before.buttonSide, after.buttonSide, 'tonal border');
      expectNoMidpointJump(
        before.selectorThumb,
        after.selectorThumb,
        'selector thumb',
      );
      expectNoMidpointJump(
        before.selectorBaseText,
        after.selectorBaseText,
        'selector base text',
      );
      expectNoMidpointJump(
        before.mutedOutline,
        after.mutedOutline,
        'muted card outline',
      );
      expectNoMidpointJump(before.cardShadow, after.cardShadow, 'card shadow');
      expectNoMidpointJump(before.brandNavy, after.brandNavy, 'brand navy');
      expectNoMidpointJump(before.brandName, after.brandName, 'brand name');
      expectNoMidpointJump(before.seatIcon, after.seatIcon, 'seat icon');
      expectNoMidpointJump(before.menuIcon, after.menuIcon, 'menu icon');
    },
  );

  testWidgets(
    'service cards, seat cards, and buttons keep outlines in lockstep with AnimatedTheme',
    (tester) async {
      final mode = ValueNotifier<ThemeMode>(ThemeMode.dark);
      addTearDown(mode.dispose);

      late HongikPalette currentPalette;

      await tester.pumpWidget(
        ValueListenableBuilder<ThemeMode>(
          valueListenable: mode,
          builder: (context, themeMode, _) => MaterialApp(
            theme: themeData,
            darkTheme: darkThemeData,
            themeMode: themeMode,
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  final theme = Theme.of(context);
                  currentPalette =
                      theme.extension<HongikPalette>() ?? HongikPalette.light;
                  return SingleChildScrollView(
                    child: Column(
                      children: [
                        const HomeServiceAttentionSurface(
                          serviceName: 'attendance',
                          attentionKey: null,
                          attentionScope: null,
                          isPrimary: true,
                          child: SizedBox(height: 60),
                        ),
                        const HomeServiceAttentionSurface(
                          serviceName: 'seat',
                          attentionKey: null,
                          attentionScope: null,
                          isPrimary: false,
                          child: SizedBox(height: 60),
                        ),
                        const SeatCard(
                          seat: Seat(
                            name: '제1열람실',
                            totalSeats: 100,
                            usedSeats: 30,
                            availableSeats: 70,
                            usageRate: 30,
                          ),
                        ),
                        FilledButton(
                          key: const ValueKey('tonal-btn'),
                          style: tonalButtonStyle(context),
                          onPressed: () {},
                          child: const Text('닫기'),
                        ),
                        OutlinedButton(
                          key: const ValueKey('outlined-btn'),
                          onPressed: () {},
                          child: const Text('새로고침'),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      PhysicalShape physicalShapeOf(Finder ancestor) {
        return tester.widget<PhysicalShape>(
          find
              .descendant(of: ancestor, matching: find.byType(PhysicalShape))
              .first,
        );
      }

      Color paintedOutlineColor(Finder ancestor) {
        final shape = physicalShapeOf(ancestor);
        final clipper = shape.clipper as ShapeBorderClipper;
        final border = clipper.shape as RoundedRectangleBorder;
        return border.side.color;
      }

      final primaryCard = find.byKey(const ValueKey('home-service-attendance'));
      final secondaryCard = find.byKey(const ValueKey('home-service-seat'));
      final seatCard = find.byType(SeatCard);
      final tonalBtn = find.byKey(const ValueKey('tonal-btn'));
      final outlinedBtn = find.byKey(const ValueKey('outlined-btn'));

      for (final nextMode in [ThemeMode.light, ThemeMode.dark]) {
        mode.value = nextMode;
        await tester.pump();
        for (var elapsed = 16; elapsed <= 208; elapsed += 16) {
          await tester.pump(const Duration(milliseconds: 16));
          expect(
            paintedOutlineColor(primaryCard),
            currentPalette.cardOutline,
            reason: 'primary card outline lagged at ${elapsed}ms ($nextMode)',
          );
          expect(
            physicalShapeOf(primaryCard).shadowColor,
            currentPalette.cardShadow,
            reason: 'primary card shadow lagged at ${elapsed}ms ($nextMode)',
          );
          expect(
            paintedOutlineColor(secondaryCard),
            currentPalette.cardOutline,
            reason: 'secondary card outline lagged at ${elapsed}ms ($nextMode)',
          );
          expect(
            paintedOutlineColor(seatCard),
            currentPalette.cardOutline,
            reason: 'seat card outline lagged at ${elapsed}ms ($nextMode)',
          );
          expect(
            physicalShapeOf(tonalBtn).color,
            currentPalette.tonalSurface,
            reason: 'tonal button surface lagged at ${elapsed}ms ($nextMode)',
          );
          expect(
            paintedOutlineColor(outlinedBtn),
            currentPalette.controlOutline,
            reason:
                'outlined button outline lagged at ${elapsed}ms ($nextMode)',
          );
        }
      }
    },
  );
}
