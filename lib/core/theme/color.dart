import 'package:material_ui/material_ui.dart';

final class AppColor {
  // Hongik palette: original university colors.
  // Primary Color
  static const hkMidnightBlue = Color(0xFF05014A);
  static const hkMediumBlue = Color(0xFF1833DB);

  // Secondary Color
  static const hkWhite = Color(0xFFFFFFFF);
  static const hkBlack = Color(0xFF000000);

  // Shade Color
  static const hkBrightGray = Color(0xFFEEEEF0);
  static const hkLightGray = Color(0xFFD0D0D2);
  static const hkMediumGray = Color(0xFF989A9F);
  static const hkDarkGray = Color(0xFF53565F);
  static const hkStoneGray = Color(0xFF313339);

  // Highlight Color: Blue
  static const hkNavy = Color(0xFF020079);
  static const hkAzureBlue = Color(0xFF0381FE);
  static const hkMint = Color(0xFF69EBFF);

  // Highlight Color: Wow
  static const wowSealBrown = Color(0xFF3a1F04);
  static const wowBrick = Color(0xFF99522C);
  static const wowAutumn = Color(0xFFD2691E);
  static const wowSand = Color(0xFFC2B280);
  static const wowBeige = Color(0xFFF5F5DC);
  static const wowGreen = Color(0xFF22D979);
  static const wowSpringGreen = Color(0xFFC2F2D6);
  static const wowGoldenYellow = Color(0xFFF3E600);
  static const wowRed = Color(0xFFFF4433);

  // App additions: colors outside the original Hongik palette.
  // Light theme colors (existing hk-prefixed names kept for compatibility).
  static const hkActionBlue = Color(0xFF1F428F);
  static const hkCardOutline = Color(0xFFE6E8EB);
  static const hkSeatSurface = Color(0xFFE0F1EC);
  static const hkMenuSurface = Color(0xFFFFEED8);
  static const hkAccentSurface = Color(0xFFE8EBF0);
  static const hkTonalSurface = Color(0xFFE1E5EA);
  static const hkCanvas = Color(0xFFF2F4F6);

  // Dark theme neutrals
  static const darkBackground = Color(0xFF14161B);
  static const darkSurface = Color(0xFF22252B);
  static const darkSurfaceMuted = Color(0xFF2B2E35);
  static const darkSurfaceRaised = Color(0xFF333740);
  static const darkCardOutline = Color(0xFF3D424C);
  static const darkPanelOutline = Color(0xFF32363F);
  static const darkTextPrimary = Color(0xFFE4E7EC);
  static const darkTextSecondary = Color(0xFF9AA3B2);

  // Dark theme accents
  static const darkAccentBlue = Color(0xFF6399DE);
  static const darkOnAccent = Color(0xFF0E2035);
  static const darkAccentContainer = Color(0xFF263A51);
  static const darkOnAccentContainer = Color(0xFFD9E9FB);
  static const darkSeatSurface = Color(0xFF243C33);
  static const darkSeatIcon = Color(0xFF8BCBAA);
  static const darkMenuSurface = Color(0xFF463426);
  static const darkMenuIcon = Color(0xFFE7B477);
  static const darkAccentMint = Color(0xFF70BCC9);
  static const darkSuccess = Color(0xFF72C49A);
  static const darkWarning = Color(0xFFD8A25F);
  static const darkError = Color(0xFFE58E88);
}

// Semantic theme roles combining the Hongik palette and app additions.
@immutable
final class HongikPalette extends ThemeExtension<HongikPalette> {
  const HongikPalette({
    required this.brandNavy,
    this.brandName = AppColor.hkMidnightBlue,
    required this.brandBlue,
    required this.brandRed,
    required this.success,
    required this.warning,
    required this.cardSurface,
    required this.cardSurfaceMuted,
    required this.cardOutline,
    required this.controlOutline,
    required this.cardShadow,
    required this.textSecondary,
    required this.seatAvailable,
    required this.seatModerate,
    required this.seatCrowded,
    this.tonalSurface = AppColor.hkTonalSurface,
    this.onTonal = AppColor.hkStoneGray,
    this.onDisabledTonal = const Color(0xFF6B6E76),
    this.mutedCardOutline = Colors.transparent,
    this.selectorThumb = AppColor.hkWhite,
    this.selectorForeground = AppColor.hkActionBlue,
    this.seatIcon = const Color(0xFF08783E),
    this.menuIcon = AppColor.wowAutumn,
  });

  final Color brandNavy;
  final Color brandName;
  final Color brandBlue;
  final Color brandRed;
  final Color success;
  final Color warning;
  final Color cardSurface;
  final Color cardSurfaceMuted;
  final Color cardOutline;
  final Color controlOutline;
  final Color cardShadow;
  final Color textSecondary;
  final Color seatAvailable;
  final Color seatModerate;
  final Color seatCrowded;
  final Color tonalSurface;
  final Color onTonal;
  final Color onDisabledTonal;
  final Color mutedCardOutline;
  final Color selectorThumb;
  final Color selectorForeground;
  final Color seatIcon;
  final Color menuIcon;

  static const light = HongikPalette(
    brandNavy: AppColor.hkMidnightBlue,
    brandName: AppColor.hkMidnightBlue,
    brandBlue: AppColor.hkActionBlue,
    brandRed: Color(0xFFB3261E),
    success: Color(0xFF08783E),
    warning: Color(0xFF8A3B00),
    cardSurface: AppColor.hkWhite,
    cardSurfaceMuted: AppColor.hkBrightGray,
    cardOutline: AppColor.hkCardOutline,
    controlOutline: AppColor.hkDarkGray,
    cardShadow: Color(0x16000000),
    textSecondary: AppColor.hkDarkGray,
    seatAvailable: Color(0xFF08783E),
    seatModerate: AppColor.hkActionBlue,
    seatCrowded: Color(0xFFB3261E),
    tonalSurface: AppColor.hkTonalSurface,
    onTonal: AppColor.hkStoneGray,
    onDisabledTonal: Color(0xFF6B6E76),
    mutedCardOutline: Colors.transparent,
    selectorThumb: AppColor.hkWhite,
    selectorForeground: AppColor.hkActionBlue,
    seatIcon: Color(0xFF08783E),
    menuIcon: AppColor.wowAutumn,
  );

  static const dark = HongikPalette(
    brandNavy: AppColor.darkAccentBlue,
    brandName: AppColor.darkTextPrimary,
    brandBlue: AppColor.darkAccentBlue,
    brandRed: AppColor.darkError,
    success: AppColor.darkSuccess,
    warning: AppColor.darkWarning,
    cardSurface: AppColor.darkSurface,
    cardSurfaceMuted: AppColor.darkSurfaceMuted,
    cardOutline: AppColor.darkPanelOutline,
    controlOutline: AppColor.darkTextSecondary,
    cardShadow: Colors.transparent,
    textSecondary: AppColor.darkTextSecondary,
    seatAvailable: AppColor.darkSuccess,
    seatModerate: AppColor.darkAccentMint,
    seatCrowded: AppColor.darkError,
    tonalSurface: AppColor.darkAccentContainer,
    onTonal: AppColor.darkOnAccentContainer,
    onDisabledTonal: AppColor.darkTextSecondary,
    mutedCardOutline: AppColor.darkPanelOutline,
    selectorThumb: AppColor.darkCardOutline,
    selectorForeground: AppColor.darkOnAccentContainer,
    seatIcon: AppColor.darkSeatIcon,
    menuIcon: AppColor.darkMenuIcon,
  );

  @override
  HongikPalette copyWith({
    Color? brandNavy,
    Color? brandName,
    Color? brandBlue,
    Color? brandRed,
    Color? success,
    Color? warning,
    Color? cardSurface,
    Color? cardSurfaceMuted,
    Color? cardOutline,
    Color? controlOutline,
    Color? cardShadow,
    Color? textSecondary,
    Color? seatAvailable,
    Color? seatModerate,
    Color? seatCrowded,
    Color? tonalSurface,
    Color? onTonal,
    Color? onDisabledTonal,
    Color? mutedCardOutline,
    Color? selectorThumb,
    Color? selectorForeground,
    Color? seatIcon,
    Color? menuIcon,
  }) {
    return HongikPalette(
      brandNavy: brandNavy ?? this.brandNavy,
      brandName: brandName ?? this.brandName,
      brandBlue: brandBlue ?? this.brandBlue,
      brandRed: brandRed ?? this.brandRed,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      cardSurface: cardSurface ?? this.cardSurface,
      cardSurfaceMuted: cardSurfaceMuted ?? this.cardSurfaceMuted,
      cardOutline: cardOutline ?? this.cardOutline,
      controlOutline: controlOutline ?? this.controlOutline,
      cardShadow: cardShadow ?? this.cardShadow,
      textSecondary: textSecondary ?? this.textSecondary,
      seatAvailable: seatAvailable ?? this.seatAvailable,
      seatModerate: seatModerate ?? this.seatModerate,
      seatCrowded: seatCrowded ?? this.seatCrowded,
      tonalSurface: tonalSurface ?? this.tonalSurface,
      onTonal: onTonal ?? this.onTonal,
      onDisabledTonal: onDisabledTonal ?? this.onDisabledTonal,
      mutedCardOutline: mutedCardOutline ?? this.mutedCardOutline,
      selectorThumb: selectorThumb ?? this.selectorThumb,
      selectorForeground: selectorForeground ?? this.selectorForeground,
      seatIcon: seatIcon ?? this.seatIcon,
      menuIcon: menuIcon ?? this.menuIcon,
    );
  }

  @override
  HongikPalette lerp(ThemeExtension<HongikPalette>? other, double t) {
    if (other is! HongikPalette) {
      return this;
    }
    return HongikPalette(
      brandNavy: Color.lerp(brandNavy, other.brandNavy, t)!,
      brandName: Color.lerp(brandName, other.brandName, t)!,
      brandBlue: Color.lerp(brandBlue, other.brandBlue, t)!,
      brandRed: Color.lerp(brandRed, other.brandRed, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      cardSurface: Color.lerp(cardSurface, other.cardSurface, t)!,
      cardSurfaceMuted: Color.lerp(
        cardSurfaceMuted,
        other.cardSurfaceMuted,
        t,
      )!,
      cardOutline: Color.lerp(cardOutline, other.cardOutline, t)!,
      controlOutline: Color.lerp(controlOutline, other.controlOutline, t)!,
      cardShadow: Color.lerp(cardShadow, other.cardShadow, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      seatAvailable: Color.lerp(seatAvailable, other.seatAvailable, t)!,
      seatModerate: Color.lerp(seatModerate, other.seatModerate, t)!,
      seatCrowded: Color.lerp(seatCrowded, other.seatCrowded, t)!,
      tonalSurface: Color.lerp(tonalSurface, other.tonalSurface, t)!,
      onTonal: Color.lerp(onTonal, other.onTonal, t)!,
      onDisabledTonal: Color.lerp(onDisabledTonal, other.onDisabledTonal, t)!,
      mutedCardOutline: Color.lerp(
        mutedCardOutline,
        other.mutedCardOutline,
        t,
      )!,
      selectorThumb: Color.lerp(selectorThumb, other.selectorThumb, t)!,
      selectorForeground: Color.lerp(
        selectorForeground,
        other.selectorForeground,
        t,
      )!,
      seatIcon: Color.lerp(seatIcon, other.seatIcon, t)!,
      menuIcon: Color.lerp(menuIcon, other.menuIcon, t)!,
    );
  }
}
