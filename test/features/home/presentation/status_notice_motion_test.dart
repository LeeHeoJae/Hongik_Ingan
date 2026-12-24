import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_notice_transition.dart';

void main() {
  testWidgets(
    'notice fades while its layout and semantics change immediately',
    (tester) async {
      Widget subject(bool visible, {bool reduced = false}) => MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduced),
          child: Scaffold(
            body: Column(
              children: [
                AppNoticeTransition(
                  child: visible
                      ? const SizedBox(height: 40, child: Text('Notice'))
                      : null,
                ),
                const Text('Content'),
              ],
            ),
          ),
        ),
      );

      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(subject(false));
      final before = tester.getTopLeft(find.text('Content'));
      await tester.pumpWidget(subject(true));
      await tester.pump(const Duration(milliseconds: 90));
      expect(tester.getTopLeft(find.text('Content')).dy, before.dy + 40);
      final fade = tester.widget<FadeTransition>(
        find
            .ancestor(
              of: find.text('Notice'),
              matching: find.byType(FadeTransition),
            )
            .first,
      );
      expect(fade.opacity.value, inExclusiveRange(0.0, 1.0));
      await tester.pumpWidget(subject(false));
      expect(tester.getTopLeft(find.text('Content')), before);
      expect(find.bySemanticsLabel('Notice'), findsNothing);
      await tester.pumpAndSettle();
      await tester.pumpWidget(subject(true, reduced: true));
      await tester.pump();
      expect(find.bySemanticsLabel('Notice'), findsOneWidget);
      expect(tester.getTopLeft(find.text('Content')).dy, before.dy + 40);
      semantics.dispose();
    },
  );
}
