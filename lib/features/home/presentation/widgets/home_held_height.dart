import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Keeps the last height while [hold] is set, so a short loading message does
/// not shrink the card right before the results grow it again.
class HomeHeldHeight extends SingleChildRenderObjectWidget {
  const HomeHeldHeight({super.key, required this.hold, required super.child});

  final bool hold;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderHeldHeight(hold);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderObject renderObject,
  ) => (renderObject as _RenderHeldHeight).hold = hold;
}

class _RenderHeldHeight extends RenderProxyBox {
  _RenderHeldHeight(this._hold);

  bool _hold;
  Size? _settled;

  set hold(bool value) {
    if (_hold == value) return;
    _hold = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    super.performLayout();
    final settled = _settled;
    if (!_hold) {
      _settled = size;
    } else if (settled != null && settled.width == size.width) {
      size = constraints.constrain(
        Size(size.width, math.max(size.height, settled.height)),
      );
    }
  }
}
