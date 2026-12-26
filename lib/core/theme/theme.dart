import 'package:material_ui/material_ui.dart';

import 'color.dart';

var themeData = ThemeData(
  useMaterial3: true,
  scaffoldBackgroundColor: AppColor.hkCanvas,
  fontFamily: 'Pretendard',
  colorScheme:
      ColorScheme.fromSeed(
        seedColor: AppColor.hkMidnightBlue,
        primary: AppColor.hkActionBlue,
        onPrimary: AppColor.hkWhite,
        secondary: AppColor.hkAzureBlue,
        onSecondary: AppColor.hkMidnightBlue,
        surface: AppColor.hkWhite,
        brightness: Brightness.light,
      ).copyWith(
        primaryContainer: AppColor.hkAccentSurface,
        secondaryContainer: AppColor.hkSeatSurface,
        onSecondaryContainer: AppColor.hkMidnightBlue,
        tertiaryContainer: AppColor.hkMenuSurface,
        onTertiaryContainer: AppColor.hkStoneGray,
        onPrimaryContainer: AppColor.hkMidnightBlue,
        onSurface: AppColor.hkStoneGray,
        onSurfaceVariant: AppColor.hkDarkGray,
        surfaceContainerLowest: AppColor.hkWhite,
        surfaceContainerLow: AppColor.hkWhite,
        surfaceContainer: AppColor.hkBrightGray,
        surfaceContainerHigh: AppColor.hkLightGray,
        surfaceContainerHighest: AppColor.hkBrightGray,
        outline: AppColor.hkMediumGray,
        outlineVariant: AppColor.hkLightGray,
        surfaceTint: Colors.transparent,
      ),
  extensions: const [HongikPalette.light],
  textSelectionTheme: TextSelectionThemeData(
    cursorColor: AppColor.hkActionBlue,
    selectionColor: AppColor.hkActionBlue.withValues(alpha: 0.2),
    selectionHandleColor: AppColor.hkActionBlue,
  ),
  tooltipTheme: TooltipThemeData(
    waitDuration: const Duration(milliseconds: 500),
    exitDuration: Duration.zero,
    preferBelow: false,
    verticalOffset: 10,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    textStyle: const TextStyle(
      fontFamily: 'Pretendard',
      fontSize: 13,
      fontWeight: FontWeight.w500,
      height: 1.35,
      color: AppColor.hkWhite,
    ),
    decoration: BoxDecoration(
      color: AppColor.hkStoneGray,
      borderRadius: BorderRadius.circular(10),
      boxShadow: const [
        BoxShadow(
          color: Color(0x2605014A),
          blurRadius: 12,
          offset: Offset(0, 4),
        ),
      ],
    ),
  ),
  appBarTheme: const AppBarTheme(
    backgroundColor: AppColor.hkMidnightBlue,
    foregroundColor: AppColor.hkWhite,
    centerTitle: true,
    elevation: 0,
  ),
  elevatedButtonTheme: ElevatedButtonThemeData(style: _lightButtons.primary),
  filledButtonTheme: FilledButtonThemeData(style: _lightButtons.primary),
  outlinedButtonTheme: OutlinedButtonThemeData(style: _lightButtons.outlined),
  iconButtonTheme: IconButtonThemeData(
    style: ButtonStyle(side: _lightButtons.smallFocusRing),
  ),
  inputDecorationTheme: InputDecorationTheme(
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: AppColor.hkActionBlue, width: 2),
    ),
    disabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: AppColor.hkLightGray),
    ),
  ),
  dialogTheme: DialogThemeData(
    constraints: const BoxConstraints(minWidth: 280, maxWidth: 440),
    backgroundColor: AppColor.hkWhite,
    surfaceTintColor: Colors.transparent,
    shape: RoundedRectangleBorder(borderRadius: .circular(20)),
    titleTextStyle: const TextStyle(
      fontFamily: 'Pretendard',
      fontSize: 18,
      fontWeight: .bold,
      color: AppColor.hkStoneGray,
    ),
    contentTextStyle: const TextStyle(
      fontFamily: 'Pretendard',
      fontSize: 15,
      color: Colors.black87,
    ),
  ),
  bottomSheetTheme: const BottomSheetThemeData(
    backgroundColor: AppColor.hkWhite,
    surfaceTintColor: Colors.transparent,
    clipBehavior: Clip.antiAlias,
    dragHandleSize: Size(36, 4),
    dragHandleColor: AppColor.hkLightGray,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
  ),
  snackBarTheme: SnackBarThemeData(
    backgroundColor: AppColor.hkStoneGray,
    contentTextStyle: const TextStyle(
      fontFamily: 'Pretendard',
      fontSize: 14,
      color: AppColor.hkWhite,
    ),
    behavior: SnackBarBehavior.floating,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
  ),
  textButtonTheme: TextButtonThemeData(
    style: TextButton.styleFrom(
      foregroundColor: AppColor.hkActionBlue,
      disabledForegroundColor: AppColor.hkMediumGray,
      textStyle: const TextStyle(
        fontFamily: 'Pretendard',
        fontWeight: .bold,
        fontSize: 15,
      ),
    ).copyWith(side: _lightButtons.smallFocusRing),
  ),
);

var darkThemeData = ThemeData(
  useMaterial3: true,
  scaffoldBackgroundColor: AppColor.darkBackground,
  fontFamily: 'Pretendard',
  colorScheme:
      ColorScheme.fromSeed(
        seedColor: AppColor.hkMidnightBlue,
        primary: AppColor.darkAccentBlue,
        onPrimary: AppColor.darkOnAccent,
        secondary: AppColor.darkAccentBlue,
        onSecondary: AppColor.darkOnAccent,
        surface: AppColor.darkSurface,
        brightness: Brightness.dark,
      ).copyWith(
        primaryContainer: AppColor.darkAccentContainer,
        onPrimaryContainer: AppColor.darkOnAccentContainer,
        secondaryContainer: AppColor.darkSeatSurface,
        onSecondaryContainer: AppColor.darkSeatIcon,
        tertiaryContainer: AppColor.darkMenuSurface,
        onTertiaryContainer: AppColor.darkMenuIcon,
        error: AppColor.darkError,
        onError: AppColor.darkOnAccent,
        onSurface: AppColor.darkTextPrimary,
        onSurfaceVariant: AppColor.darkTextSecondary,
        surfaceDim: AppColor.darkBackground,
        surfaceBright: AppColor.darkSurfaceRaised,
        surfaceContainerLowest: AppColor.darkBackground,
        surfaceContainerLow: AppColor.darkSurface,
        surfaceContainer: AppColor.darkSurfaceMuted,
        surfaceContainerHigh: AppColor.darkSurfaceRaised,
        surfaceContainerHighest: AppColor.darkSurfaceRaised,
        outline: AppColor.darkCardOutline,
        outlineVariant: AppColor.darkCardOutline,
        surfaceTint: Colors.transparent,
      ),
  extensions: const [HongikPalette.dark],
  textSelectionTheme: TextSelectionThemeData(
    cursorColor: AppColor.darkAccentBlue,
    selectionColor: AppColor.darkAccentBlue.withValues(alpha: 0.28),
    selectionHandleColor: AppColor.darkAccentBlue,
  ),
  tooltipTheme: TooltipThemeData(
    waitDuration: const Duration(milliseconds: 500),
    exitDuration: Duration.zero,
    preferBelow: false,
    verticalOffset: 10,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    textStyle: const TextStyle(
      fontFamily: 'Pretendard',
      fontSize: 13,
      fontWeight: FontWeight.w500,
      height: 1.35,
      color: AppColor.darkTextPrimary,
    ),
    decoration: BoxDecoration(
      color: AppColor.darkSurfaceRaised,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: AppColor.darkCardOutline),
      boxShadow: const [
        BoxShadow(
          color: Color(0x4D000000),
          blurRadius: 14,
          offset: Offset(0, 4),
        ),
      ],
    ),
  ),
  appBarTheme: const AppBarTheme(
    backgroundColor: AppColor.darkSurface,
    foregroundColor: AppColor.darkTextPrimary,
    elevation: 0,
  ),
  elevatedButtonTheme: ElevatedButtonThemeData(style: _darkButtons.primary),
  filledButtonTheme: FilledButtonThemeData(style: _darkButtons.primary),
  outlinedButtonTheme: OutlinedButtonThemeData(style: _darkButtons.outlined),
  iconButtonTheme: IconButtonThemeData(
    style: ButtonStyle(side: _darkButtons.smallFocusRing),
  ),
  switchTheme: SwitchThemeData(
    // 기본값인 outline은 카드 윤곽용이라 꺼진 손잡이가 트랙에 묻힌다.
    thumbColor: WidgetStateProperty.resolveWith(
      (states) =>
          states.contains(WidgetState.selected) ||
              states.contains(WidgetState.disabled)
          ? null
          : AppColor.darkTextSecondary,
    ),
  ),
  inputDecorationTheme: InputDecorationTheme(
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: AppColor.darkAccentBlue, width: 2),
    ),
    disabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: AppColor.hkDarkGray),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: AppColor.darkCardOutline),
    ),
  ),
  dialogTheme: DialogThemeData(
    constraints: const BoxConstraints(minWidth: 280, maxWidth: 440),
    backgroundColor: AppColor.darkSurface,
    surfaceTintColor: Colors.transparent,
    shape: RoundedRectangleBorder(borderRadius: .circular(20)),
    titleTextStyle: const TextStyle(
      fontFamily: 'Pretendard',
      fontSize: 18,
      fontWeight: .bold,
      color: AppColor.darkTextPrimary,
    ),
    contentTextStyle: const TextStyle(
      fontFamily: 'Pretendard',
      fontSize: 15,
      color: AppColor.darkTextSecondary,
    ),
  ),
  bottomSheetTheme: const BottomSheetThemeData(
    backgroundColor: AppColor.darkSurface,
    surfaceTintColor: Colors.transparent,
    clipBehavior: Clip.antiAlias,
    dragHandleSize: Size(36, 4),
    dragHandleColor: AppColor.darkCardOutline,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
  ),
  snackBarTheme: SnackBarThemeData(
    backgroundColor: AppColor.darkSurfaceRaised,
    contentTextStyle: const TextStyle(
      fontFamily: 'Pretendard',
      fontSize: 14,
      color: AppColor.darkTextPrimary,
    ),
    behavior: SnackBarBehavior.floating,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
  ),
  textButtonTheme: TextButtonThemeData(
    style: TextButton.styleFrom(
      foregroundColor: AppColor.darkAccentBlue,
      disabledForegroundColor: AppColor.hkMediumGray,
      textStyle: const TextStyle(
        fontFamily: 'Pretendard',
        fontWeight: .bold,
        fontSize: 15,
      ),
    ).copyWith(side: _darkButtons.smallFocusRing),
  ),
);

/// Secondary actions that must still read as buttons, such as the student card.
/// Material's tonal button would take the filled theme's primary color instead.
/// Built from interpolated theme tokens so theme switches do not snap halfway.
ButtonStyle tonalButtonStyle(BuildContext context) {
  final theme = Theme.of(context);
  final colorScheme = theme.colorScheme;
  final palette = theme.extension<HongikPalette>() ?? HongikPalette.light;
  return _ButtonStyles(
    primaryColor: colorScheme.primary,
    onPrimary: colorScheme.onPrimary,
    tonalSurface: palette.tonalSurface,
    onTonal: palette.onTonal,
    onSurface: colorScheme.onSurface,
    outline: palette.controlOutline,
    focusRing: colorScheme.onPrimaryContainer,
    disabledSurface: colorScheme.outlineVariant,
    onDisabledSurface: palette.textSecondary,
    disabledTonal: palette.cardSurfaceMuted,
    onDisabledTonal: palette.onDisabledTonal,
    disabledOutline: colorScheme.outlineVariant,
  ).tonal;
}

const _lightButtons = _ButtonStyles(
  primaryColor: AppColor.hkMidnightBlue,
  // Darkening navy would not show, so hover and press lighten it.
  primaryShade: AppColor.hkWhite,
  onPrimary: AppColor.hkWhite,
  tonalSurface: AppColor.hkTonalSurface,
  onTonal: AppColor.hkStoneGray,
  onSurface: AppColor.hkStoneGray,
  outline: AppColor.hkDarkGray,
  focusRing: AppColor.hkMidnightBlue,
  disabledSurface: AppColor.hkLightGray,
  onDisabledSurface: AppColor.hkDarkGray,
  disabledTonal: AppColor.hkBrightGray,
  onDisabledTonal: Color(0xFF6B6E76),
  disabledOutline: AppColor.hkLightGray,
);

const _darkButtons = _ButtonStyles(
  primaryColor: AppColor.darkAccentBlue,
  onPrimary: AppColor.darkOnAccent,
  tonalSurface: AppColor.darkAccentContainer,
  onTonal: AppColor.darkOnAccentContainer,
  onSurface: AppColor.darkTextPrimary,
  outline: AppColor.darkTextSecondary,
  focusRing: AppColor.darkOnAccentContainer,
  disabledSurface: AppColor.darkCardOutline,
  onDisabledSurface: AppColor.darkTextSecondary,
  disabledTonal: AppColor.darkSurfaceMuted,
  onDisabledTonal: AppColor.darkTextSecondary,
  disabledOutline: AppColor.darkCardOutline,
);

/// Hover, press, focus and disabled treatment shared by every large button.
final class _ButtonStyles {
  const _ButtonStyles({
    required this.primaryColor,
    this.primaryShade = AppColor.hkBlack,
    required this.onPrimary,
    required this.tonalSurface,
    required this.onTonal,
    required this.onSurface,
    required this.outline,
    required this.focusRing,
    required this.disabledSurface,
    required this.onDisabledSurface,
    required this.disabledTonal,
    required this.onDisabledTonal,
    required this.disabledOutline,
  });

  final Color primaryColor;
  final Color primaryShade;
  final Color onPrimary;
  final Color tonalSurface;
  final Color onTonal;
  final Color onSurface;
  final Color outline;
  final Color focusRing;
  final Color disabledSurface;
  final Color onDisabledSurface;
  final Color disabledTonal;
  final Color onDisabledTonal;
  final Color disabledOutline;

  ButtonStyle get primary => _style(
    background: primaryColor,
    foreground: onPrimary,
    disabledBackground: disabledSurface,
    disabledForeground: onDisabledSurface,
    hovered: Color.lerp(primaryColor, primaryShade, 0.12),
    pressed: Color.lerp(primaryColor, primaryShade, 0.24),
  );

  ButtonStyle get tonal => _style(
    background: tonalSurface,
    foreground: onTonal,
    disabledBackground: disabledTonal,
    disabledForeground: onDisabledTonal,
  );

  ButtonStyle get outlined => _style(
    background: onSurface.withValues(alpha: 0),
    foreground: onSurface,
    disabledBackground: onSurface.withValues(alpha: 0),
    disabledForeground: onDisabledTonal,
    side: BorderSide(color: outline, width: 1.5),
    disabledSide: BorderSide(color: disabledOutline, width: 1.5),
    hovered: onSurface.withValues(alpha: 0.07),
    pressed: onSurface.withValues(alpha: 0.14),
  );

  WidgetStateProperty<BorderSide?> get smallFocusRing =>
      WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.focused)
            ? BorderSide(color: focusRing, width: 2)
            : null,
      );

  ButtonStyle _style({
    required Color background,
    required Color foreground,
    required Color disabledBackground,
    required Color disabledForeground,
    BorderSide side = BorderSide.none,
    BorderSide disabledSide = BorderSide.none,
    Color? hovered,
    Color? pressed,
  }) => ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(Size(64, 52)),
    padding: const WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    ),
    elevation: const WidgetStatePropertyAll(0),
    animationDuration: Duration.zero,
    // Colour alone shows the state, so the ink effects stay out of the way.
    splashFactory: NoSplash.splashFactory,
    overlayColor: const WidgetStatePropertyAll(Colors.transparent),
    textStyle: const WidgetStatePropertyAll(
      TextStyle(
        fontFamily: 'Pretendard',
        fontSize: 17,
        fontWeight: FontWeight.w700,
      ),
    ),
    shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    backgroundColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.disabled)) return disabledBackground;
      if (states.contains(WidgetState.pressed)) {
        return pressed ?? Color.lerp(background, Colors.black, 0.24);
      }
      if (states.contains(WidgetState.hovered)) {
        return hovered ?? Color.lerp(background, Colors.black, 0.12);
      }
      return background;
    }),
    foregroundColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.disabled)
          ? disabledForeground
          : foreground,
    ),
    iconColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.disabled)
          ? disabledForeground
          : foreground,
    ),
    side: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.disabled)) return disabledSide;
      if (states.contains(WidgetState.focused)) {
        // Alignment 3 keeps a gap of one stroke between button and ring.
        return BorderSide(color: focusRing, width: 3, strokeAlign: 3);
      }
      return side;
    }),
  );
}
