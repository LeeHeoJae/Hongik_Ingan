import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hongik_ingan/core/theme/theme.dart';
import 'package:hongik_ingan/features/cafeteria_menu/domain/cafeteria_menu.dart';
import 'package:hongik_ingan/features/cafeteria_menu/presentation/widgets/cafeteria_menu_section.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  String? copiedText;

  setUp(() {
    copiedText = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            final args = call.arguments as Map;
            copiedText = args['text'] as String?;
            return null;
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  testWidgets('long-pressing a meal copies formatted text and shows snackbar', (
    tester,
  ) async {
    const cafeteria = CafeteriaMenu(
      name: '제2기숙사 학생식당',
      priceInfo: '',
      meals: [
        MealMenu(
          type: MealType.breakfast,
          time: '08:00~09:00',
          items: ['미역국', '계란말이'],
        ),
        MealMenu(
          type: MealType.dinner,
          time: '17:30~18:50',
          items: ['제육볶음', '콩나물국'],
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: themeData,
          home: Scaffold(
            body: SelectionArea(
              child: SingleChildScrollView(
                child: CafeteriaMenuSection(
                  cafeteria: cafeteria,
                  voteDate: DateTime(2026, 12, 7),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('식단을 길게 누르면 복사돼요.'), findsOneWidget);

    await tester.longPress(find.byKey(const ValueKey('meal-copy-breakfast-0')));
    await tester.pump();

    expect(copiedText, '12월 07일 (월) 기숙사 식당 조식: 미역국, 계란말이');
    expect(find.text('조식 메뉴를 복사했어요.'), findsOneWidget);

    await tester.longPress(find.byKey(const ValueKey('meal-copy-dinner-0')));
    await tester.pump();

    expect(copiedText, '12월 07일 (월) 기숙사 식당 석식: 제육볶음, 콩나물국');
    expect(find.text('석식 메뉴를 복사했어요.'), findsOneWidget);
  });
}
