import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

/// 큰 버튼이나 전체가 하나의 버튼인 카드를 누르는 동안 살짝 줄였다가 손을 떼면
/// 되돌린다.
///
/// 스크롤 영역에서는 버튼의 눌림 상태가 늦게 켜져 짧은 탭에 보이지 않으므로
/// 포인터를 직접 따른다.
class PressScale extends StatefulWidget {
  const PressScale({super.key, required ButtonStyleButton this.child})
    : _enabled = null,
      scale = pressedScale;

  /// 카드는 버튼보다 커서 같은 배율이면 더 많이 움직여 보이므로 덜 줄인다.
  const PressScale.card({
    super.key,
    required bool this._enabled,
    required this.child,
  }) : scale = cardPressedScale;

  static const pressedScale = 0.97;
  static const cardPressedScale = 0.98;
  static const pressDuration = Duration(milliseconds: 100);
  static const releaseDuration = Duration(milliseconds: 160);

  final Widget child;
  final double scale;
  final bool? _enabled;

  bool get enabled => _enabled ?? (child as ButtonStyleButton).enabled;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  Offset? _origin;

  void _release() {
    if (_origin != null) setState(() => _origin = null);
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final pressed = _origin != null && widget.enabled && !reduceMotion;
    return Listener(
      onPointerDown: (event) => setState(() => _origin = event.position),
      // 버튼의 탭이 취소되는 거리와 같다. 스크롤을 시작하면 바로 되돌린다.
      onPointerMove: (event) {
        final origin = _origin;
        if (origin != null && (event.position - origin).distance > kTouchSlop) {
          _release();
        }
      },
      onPointerUp: (_) => _release(),
      onPointerCancel: (_) => _release(),
      child: AnimatedScale(
        scale: pressed ? widget.scale : 1,
        duration: reduceMotion
            ? Duration.zero
            : pressed
            ? PressScale.pressDuration
            : PressScale.releaseDuration,
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}
