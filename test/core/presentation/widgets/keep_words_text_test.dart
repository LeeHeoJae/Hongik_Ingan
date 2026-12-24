import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hongik_ingan/core/presentation/widgets/keep_words_text.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('단어 안에만 결합 문자를 넣고 띄어쓰기와 가운뎃점 뒤는 남긴다', () {
    expect(
      keepWords('QR을 눌러 배정·반납').replaceAll('\u2060', '|'),
      'QR|을 눌|러 배|정·반|납',
    );
    expect(keepWords('v1.7.0 OK'), 'v1.7.0 OK');
  });

  testWidgets('마지막 글자만 다음 줄로 넘어가지 않고 원문을 읽어준다', (tester) async {
    const text = '공유 버튼을 눌러 주세요.';
    const style = TextStyle(fontSize: 10, height: 1);
    Future<double> lastLineWidth(Widget child) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(child: SizedBox(width: 125, child: child)),
        ),
      );
      final paragraph = tester.renderObject<RenderParagraph>(
        find.byType(RichText),
      );
      final plain = paragraph.text.toPlainText();
      return paragraph
          .getBoxesForSelection(
            TextSelection(
              baseOffset: plain.length - 2,
              extentOffset: plain.length,
            ),
          )
          .last
          .right;
    }

    expect(await lastLineWidth(const Text(text, style: style)), 20);
    expect(await lastLineWidth(const KeepWordsText(text, style: style)), 40);
    expect(find.text(text), findsOneWidget);
    expect(find.bySemanticsLabel(text), findsOneWidget);
  });

  testWidgets('문장 속 메뉴 이름만 굵게 표시하고 원문을 읽어준다', (tester) async {
    const text = '파일 → Dock에 추가를 선택한 뒤 추가를 눌러 주세요.';
    await tester.pumpWidget(
      const MaterialApp(
        home: KeepWordsText(text, boldNames: ['Dock에 추가', '파일', '추가']),
      ),
    );
    final bold = <String>[];
    tester
        .renderObject<RenderParagraph>(find.byType(RichText))
        .text
        .visitChildren((span) {
          if (span is TextSpan && span.style?.fontWeight == FontWeight.w700) {
            bold.add(span.text!.replaceAll('\u2060', ''));
          }
          return true;
        });
    expect(bold, ['파일', 'Dock에 추가', '추가']);
    expect(find.text(text), findsOneWidget);
    expect(find.bySemanticsLabel(text), findsOneWidget);
  });
}
