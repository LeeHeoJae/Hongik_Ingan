import 'package:material_ui/material_ui.dart';
import 'package:hongik_ingan/core/theme/color.dart';

/// 공간이 부족한 영역에서 경고 문구를 호버 툴팁과 탭 재시도로 축약해 표시한다.
class CompactWarningIcon extends StatelessWidget {
  const CompactWarningIcon({
    super.key,
    required this.message,
    this.onRetry,
    this.semanticLabel,
  });

  static const waitDuration = Duration(milliseconds: 200);

  final String message;
  final VoidCallback? onRetry;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final palette =
        Theme.of(context).extension<HongikPalette>() ?? HongikPalette.light;
    final icon = Padding(
      padding: const EdgeInsets.all(4),
      child: Icon(
        Icons.warning_amber_rounded,
        size: 16,
        color: palette.warning,
      ),
    );
    return Tooltip(
      message: message,
      waitDuration: waitDuration,
      child: Semantics(
        button: onRetry != null,
        label: semanticLabel ?? message,
        child: onRetry == null
            ? icon
            : InkResponse(onTap: onRetry, radius: 18, child: icon),
      ),
    );
  }
}
