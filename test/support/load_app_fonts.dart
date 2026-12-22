import 'package:flutter/services.dart';

Future<void> loadAppFonts() async {
  final loader = FontLoader('Pretendard');
  for (final weight in [
    'Regular',
    'Medium',
    'SemiBold',
    'Bold',
    'ExtraBold',
  ]) {
    loader.addFont(rootBundle.load('assets/fonts/Pretendard-$weight.otf'));
  }
  await loader.load();
  final wordmark = FontLoader('DoHyeon')
    ..addFont(rootBundle.load('assets/fonts/DoHyeon-Wordmark.ttf'));
  await wordmark.load();
}
