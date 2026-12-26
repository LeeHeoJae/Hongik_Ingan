import 'package:material_ui/material_ui.dart';

import '../../theme/color.dart';

class AppErrorView extends StatelessWidget {
  const AppErrorView({super.key});

  @override
  Widget build(BuildContext context) {
    final brightness =
        MediaQuery.maybePlatformBrightnessOf(context) ??
        WidgetsBinding.instance.platformDispatcher.platformBrightness;
    final isDark = brightness == Brightness.dark;
    final background = isDark ? AppColor.darkBackground : AppColor.hkCanvas;
    final primaryText = isDark
        ? AppColor.darkTextPrimary
        : AppColor.hkStoneGray;
    final secondaryText = isDark
        ? AppColor.darkTextSecondary
        : AppColor.hkDarkGray;

    final content = ColoredBox(
      color: background,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '화면을 표시하지 못했어요',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Pretendard',
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  height: 1.4,
                  color: primaryText,
                  decoration: TextDecoration.none,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '앱을 다시 열거나 잠시 후 다시 시도해 주세요.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Pretendard',
                  fontSize: 14,
                  fontWeight: FontWeight.w400,
                  height: 1.4,
                  color: secondaryText,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (Directionality.maybeOf(context) != null) return content;
    return Directionality(textDirection: TextDirection.ltr, child: content);
  }
}
