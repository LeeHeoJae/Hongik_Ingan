import 'package:flutter_test/flutter_test.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_segmented_selector.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:hongik_ingan/core/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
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
      expectNoMidpointJump(before.seatIcon, after.seatIcon, 'seat icon');
      expectNoMidpointJump(before.menuIcon, after.menuIcon, 'menu icon');
    },
  );
}
