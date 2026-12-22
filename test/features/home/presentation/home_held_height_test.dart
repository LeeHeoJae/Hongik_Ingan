import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hongik_ingan/features/home/presentation/widgets/home_held_height.dart';

void main() {
  testWidgets('조회 중에는 이전 높이를 유지하고 결과가 오면 내용에 맞춘다', (tester) async {
    Future<double> heightOf(double content, {required bool hold}) async {
      await tester.pumpWidget(
        Align(
          alignment: Alignment.topLeft,
          child: HomeHeldHeight(
            hold: hold,
            child: SizedBox(width: 300, height: content),
          ),
        ),
      );
      return tester.getSize(find.byType(HomeHeldHeight)).height;
    }

    expect(await heightOf(80, hold: true), 80);
    expect(await heightOf(400, hold: false), 400);
    expect(await heightOf(80, hold: true), 400);
    expect(await heightOf(120, hold: false), 120);
  });
}
