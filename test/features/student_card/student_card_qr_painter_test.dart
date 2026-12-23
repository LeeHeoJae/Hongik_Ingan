import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hongik_ingan/features/student_card/presentation/student_card_qr_painter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';

void main() {
  for (final (ratio, side) in [(2.0, 288.0), (2.625, 320.0), (2.75, 320.0)]) {
    testWidgets('draws every module equally wide at $ratio x', (tester) async {
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);
      final data = 'aB3' * 30;
      final expected = QrImage(QrCode(payload: QrPayload.fromString(data)));

      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: RepaintBoundary(
              key: const ValueKey('capture'),
              child: ColoredBox(
                color: Colors.white,
                // Lands on a half pixel at 2.625x.
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: SizedBox.square(
                    dimension: side,
                    child: StudentCardQrCode(data: data),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('capture')),
      );
      final (pixels, width) = (await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: ratio);
        final bytes = await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        final width = image.width;
        image.dispose();
        return (bytes!, width);
      }))!;
      bool isDark(int x, int y) => pixels.getUint8((y * width + x) * 4) < 128;

      final count = expected.moduleCount;
      final module = (side * ratio / (count + 8)).floor();
      var start = 0;
      while (!isDark(start, width ~/ 2 - count * module ~/ 2 + module ~/ 2)) {
        start++;
      }
      expect(start - 20 * ratio, greaterThanOrEqualTo(module * 4 - 1));

      for (var row = 0; row < count; row++) {
        final y = start + row * module + module ~/ 2;
        for (var x = 0; x < count * module; x++) {
          expect(
            isDark(start + x, y),
            expected.isDark(row, x ~/ module),
            reason: 'row $row, pixel $x',
          );
        }
      }
    });
  }
}
