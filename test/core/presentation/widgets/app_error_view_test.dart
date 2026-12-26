import 'package:flutter_test/flutter_test.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_error_view.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:hongik_ingan/core/theme/theme.dart';

void main() {
  testWidgets('AppErrorView renders without MaterialApp or Directionality', (
    tester,
  ) async {
    await tester.pumpWidget(const AppErrorView());

    expect(find.text('화면을 표시하지 못했어요'), findsOneWidget);
    expect(find.text('앱을 다시 열거나 잠시 후 다시 시도해 주세요.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('light and dark themes define brand textSelectionTheme', () {
    expect(themeData.textSelectionTheme.cursorColor, AppColor.hkActionBlue);
    expect(
      themeData.textSelectionTheme.selectionHandleColor,
      AppColor.hkActionBlue,
    );
    expect(themeData.textSelectionTheme.selectionColor, isNotNull);

    expect(
      darkThemeData.textSelectionTheme.cursorColor,
      AppColor.darkAccentBlue,
    );
    expect(
      darkThemeData.textSelectionTheme.selectionHandleColor,
      AppColor.darkAccentBlue,
    );
    expect(darkThemeData.textSelectionTheme.selectionColor, isNotNull);
  });
}
