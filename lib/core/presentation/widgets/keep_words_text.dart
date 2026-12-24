import 'package:material_ui/material_ui.dart';

// 한글과 이어진 글자 사이. 가운뎃점 뒤처럼 끊어도 되는 자리는 남긴다.
final _insideWord = RegExp(
  r'(?<=[가-힣])(?=[가-힣\d.,!?)’])|(?<=[\dA-Za-z(‘])(?=[가-힣])',
);

/// 한글은 글자마다 줄이 바뀔 수 있어, 단어 안에 U+2060을 넣어 띄어쓰기에서만 나눈다.
String keepWords(String text) => text.replaceAll(_insideWord, '\u2060');

/// 단어 중간에서 줄이 바뀌지 않는 안내 문구. [data]는 원문이고 그릴 때만 바꾼다.
class KeepWordsText extends Text {
  const KeepWordsText(super.data, {super.key, super.style, super.textAlign});

  @override
  Widget build(BuildContext context) => Text(
    keepWords(data!),
    style: style,
    textAlign: textAlign,
    semanticsLabel: data,
  );
}
