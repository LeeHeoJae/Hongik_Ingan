import 'package:hongik_ingan/core/presentation/widgets/keep_words_text.dart';
import 'package:material_ui/material_ui.dart';

/// Shows a short floating notice using the app's shared SnackBar theme.
void showAppSnackBar(
  BuildContext context,
  String message, {
  Duration duration = const Duration(seconds: 3),
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  final screenWidth = MediaQuery.sizeOf(context).width;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: KeepWordsText(message),
        behavior: SnackBarBehavior.floating,
        width: screenWidth >= 480 ? 320 : null,
        duration: duration,
      ),
    );
}
