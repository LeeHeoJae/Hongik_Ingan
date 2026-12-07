import 'package:flutter_test/flutter_test.dart';
import 'package:hongik_ingan/features/cafeteria_menu/domain/cafeteria_menu.dart';
import 'package:hongik_ingan/features/cafeteria_menu/presentation/cafeteria_menu_display_formatter.dart';

void main() {
  for (final (type, expected) in [
    (MealType.breakfast, '조식 (8:00~9:00)'),
    (MealType.lunch, '중식 (11:30~14:00)'),
    (MealType.dinner, '석식 (17:30~18:50)'),
  ]) {
    test('missing time preserves the existing title for $type', () {
      expect(CafeteriaMenuDisplayFormatter.mealTitle(type, null), expected);
      expect(CafeteriaMenuDisplayFormatter.mealTitle(type, ''), expected);
    });
  }

  test('a server-provided time is displayed unchanged', () {
    expect(
      CafeteriaMenuDisplayFormatter.mealTitle(MealType.dinner, '17:00~19:00'),
      '석식 (17:00~19:00)',
    );
  });

  test('mealCopyText formats single and optioned meals in one line', () {
    final date = DateTime(2026, 12, 7);
    const breakfast = MealMenu(
      type: MealType.breakfast,
      time: '08:00~09:00',
      items: ['미역국', '계란말이', '김치'],
    );
    const lunch = MealMenu(
      type: MealType.lunch,
      time: '11:30~14:00',
      items: ['돈까스', '샐러드', '미소된장국'],
      option: 'A',
    );

    expect(
      CafeteriaMenuDisplayFormatter.mealCopyText(
        cafeteriaName: '제2기숙사 학생식당',
        meal: breakfast,
        date: date,
      ),
      '12월 07일 (월) 기숙사 식당 조식: 미역국, 계란말이, 김치',
    );
    expect(
      CafeteriaMenuDisplayFormatter.mealCopyText(
        cafeteriaName: '제2기숙사 학생식당',
        meal: lunch,
        date: date,
        optionLabel: 'A안',
      ),
      '12월 07일 (월) 기숙사 식당 중식 A안: 돈까스, 샐러드, 미소된장국',
    );
  });
}
