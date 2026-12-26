import 'package:material_ui/material_ui.dart';
import 'package:hongik_ingan/core/theme/color.dart';

/// 공간이 부족한 영역에서 경고 문구를 툴팁과 탭 재시도로 축약해 표시한다.
class CompactWarningIcon extends StatefulWidget {
  const CompactWarningIcon({
    super.key,
    required this.message,
    this.onRetry,
    this.semanticLabel,
  });

  static const waitDuration = Duration(milliseconds: 200);
  static const showDuration = Duration(seconds: 2);

  final String message;
  final VoidCallback? onRetry;
  final String? semanticLabel;

  @override
  State<CompactWarningIcon> createState() => _CompactWarningIconState();
}

class _CompactWarningIconState extends State<CompactWarningIcon> {
  final _tooltipKey = GlobalKey<TooltipState>();
  bool _didAutoShow = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _didAutoShow) return;
      if (!TickerMode.valuesOf(context).enabled) return;
      _didAutoShow = true;
      _tooltipKey.currentState?.ensureTooltipVisible();
    });
  }

  void _handleTap() {
    _tooltipKey.currentState?.ensureTooltipVisible();
    widget.onRetry?.call();
  }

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
      key: _tooltipKey,
      message: widget.message,
      waitDuration: CompactWarningIcon.waitDuration,
      showDuration: CompactWarningIcon.showDuration,
      child: Semantics(
        button: true,
        label: widget.semanticLabel ?? widget.message,
        child: InkResponse(onTap: _handleTap, radius: 18, child: icon),
      ),
    );
  }
}
