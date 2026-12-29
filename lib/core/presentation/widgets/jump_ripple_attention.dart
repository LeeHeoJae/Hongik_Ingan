import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// 출결 가능 등 주목이 필요한 대상이 주기적으로 살짝 점프한 뒤
/// 착지 순간 바깥으로 링 파동을 퍼뜨린다.
class JumpRippleAttention extends StatefulWidget {
  const JumpRippleAttention({
    super.key,
    required this.active,
    required this.borderRadius,
    required this.child,
    this.peakScale = 1.04,
    this.lift = 3.0,
    this.ringOutset = 10.0,
    this.ringWidth = 2.0,
    this.ringOpacity = 0.75,
    this.period = defaultPeriod,
  });

  static const defaultPeriod = Duration(milliseconds: 2500);
  static const cycleDuration = Duration(milliseconds: 920);

  final bool active;
  final double borderRadius;
  final Widget child;
  final double peakScale;
  final double lift;
  final double ringOutset;
  final double ringWidth;
  final double ringOpacity;
  final Duration period;

  @override
  State<JumpRippleAttention> createState() => _JumpRippleAttentionState();
}

class _JumpRippleAttentionState extends State<JumpRippleAttention>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const _jumpEnd = 450 / 920;
  static const _jumpPeak = _jumpEnd * 0.42;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: JumpRippleAttention.cycleDuration,
  );
  Timer? _nextCycleTimer;
  bool _running = false;
  bool _resumed = true;
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _resumed = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    _controller.addStatusListener(_handleAnimationStatus);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncPlayback(triggerImmediately: false);
  }

  @override
  void didUpdateWidget(covariant JumpRippleAttention oldWidget) {
    super.didUpdateWidget(oldWidget);
    final becameActive = !oldWidget.active && widget.active;
    _syncPlayback(triggerImmediately: becameActive);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final nextResumed = state == AppLifecycleState.resumed;
    if (_resumed == nextResumed) return;
    _resumed = nextResumed;
    _syncPlayback(triggerImmediately: nextResumed);
  }

  @override
  void dispose() {
    _nextCycleTimer?.cancel();
    _controller.removeStatusListener(_handleAnimationStatus);
    _controller.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  bool get _canAnimate =>
      mounted &&
      widget.active &&
      _resumed &&
      TickerMode.valuesOf(context).enabled &&
      !MediaQuery.disableAnimationsOf(context);

  void _syncPlayback({required bool triggerImmediately}) {
    if (!_canAnimate) {
      final hardStop =
          !mounted ||
          !_resumed ||
          !TickerMode.valuesOf(context).enabled ||
          MediaQuery.disableAnimationsOf(context);
      _stop(immediate: hardStop);
      return;
    }
    if (!_running) {
      _running = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_canAnimate && _running && !_controller.isAnimating) {
          _playOnce();
        }
      });
      return;
    }
    if (triggerImmediately && !_controller.isAnimating) {
      _nextCycleTimer?.cancel();
      _playOnce();
    }
  }

  void _stop({required bool immediate}) {
    _running = false;
    _nextCycleTimer?.cancel();
    _nextCycleTimer = null;
    if (immediate && (_controller.isAnimating || _controller.value != 0)) {
      _controller.reset();
    }
  }

  void _playOnce() {
    if (!_canAnimate || _pressed) return;
    _nextCycleTimer?.cancel();
    _controller.forward(from: 0);
  }

  void _handleAnimationStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    if (!_running || !_canAnimate) {
      _controller.value = 0;
      return;
    }
    if (!_pressed) _scheduleNextCycle();
  }

  /// 누르는 동안 점프가 눌림 표현과 겹치거나 버튼이 손끝에서 움직이지 않게 한다.
  void _handlePress(bool pressed) {
    if (_pressed == pressed) return;
    _pressed = pressed;
    if (!pressed) {
      if (_running) _scheduleNextCycle();
      return;
    }
    _nextCycleTimer?.cancel();
    // 떠오르던 중이면 되돌리고, 이미 내려오는 중이면 그대로 착지시킨다.
    if (_controller.isAnimating && _controller.value < _jumpPeak) {
      _controller.reverse();
    }
  }

  void _scheduleNextCycle() {
    final wait = widget.period - JumpRippleAttention.cycleDuration;
    _nextCycleTimer?.cancel();
    _nextCycleTimer = Timer(wait.isNegative ? Duration.zero : wait, _playOnce);
  }

  double _scaleAt(double t) {
    // 0 ~ 0.49 (450ms): 점프 후 착지
    if (t <= 0 || t >= _jumpEnd) return 1.0;
    final p = t / _jumpEnd;
    if (p < 0.42) {
      final eased = Curves.easeOutCubic.transform(p / 0.42);
      return 1.0 + (widget.peakScale - 1.0) * eased;
    }
    if (p < 0.74) {
      final eased = Curves.easeInCubic.transform((p - 0.42) / 0.32);
      return widget.peakScale + (0.992 - widget.peakScale) * eased;
    }
    final eased = Curves.easeOutCubic.transform((p - 0.74) / 0.26);
    return 0.992 + (1.0 - 0.992) * eased;
  }

  double _liftAt(double t) {
    if (t <= 0 || t >= _jumpEnd) return 0.0;
    final p = t / _jumpEnd;
    if (p < 0.42) {
      return -widget.lift * Curves.easeOutCubic.transform(p / 0.42);
    }
    if (p < 0.74) {
      return -widget.lift *
          (1.0 - Curves.easeInCubic.transform((p - 0.42) / 0.32));
    }
    return 0.0;
  }

  double _rippleProgressAt(double t) {
    // 300ms(착지 시점) ~ 920ms: 바깥 링 파동 확산
    const start = 300 / 920;
    if (t < start || t >= 1.0) return 0.0;
    return Curves.easeOutCubic.transform((t - start) / (1.0 - start));
  }

  @override
  Widget build(BuildContext context) {
    final ringColor = Theme.of(context).colorScheme.primary;
    return Listener(
      onPointerDown: (_) => _handlePress(true),
      onPointerUp: (_) => _handlePress(false),
      onPointerCancel: (_) => _handlePress(false),
      child: AnimatedBuilder(
        animation: _controller,
        child: widget.child,
        builder: (context, child) {
          final t = _controller.value;
          final scale = _scaleAt(t);
          final dy = _liftAt(t);
          final ripple = _rippleProgressAt(t);
          return CustomPaint(
            painter: ripple > 0
                ? _LandingRipplePainter(
                    progress: ripple,
                    color: ringColor,
                    borderRadius: widget.borderRadius,
                    outset: widget.ringOutset,
                    strokeWidth: widget.ringWidth,
                    maxOpacity: widget.ringOpacity,
                  )
                : null,
            child: Transform.translate(
              offset: Offset(0, dy),
              child: Transform.scale(scale: scale, child: child),
            ),
          );
        },
      ),
    );
  }
}

class _LandingRipplePainter extends CustomPainter {
  const _LandingRipplePainter({
    required this.progress,
    required this.color,
    required this.borderRadius,
    required this.outset,
    required this.strokeWidth,
    required this.maxOpacity,
  });

  final double progress;
  final Color color;
  final double borderRadius;
  final double outset;
  final double strokeWidth;
  final double maxOpacity;

  @override
  void paint(Canvas canvas, Size size) {
    final opacity = (1.0 - progress) * maxOpacity;
    if (opacity <= 0.005) return;
    final expand = outset * progress;
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.inflate(expand),
      Radius.circular(borderRadius + expand * 0.6),
    );
    final paint = Paint()
      ..color = color.withValues(alpha: opacity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(_LandingRipplePainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.color != color ||
      oldDelegate.borderRadius != borderRadius ||
      oldDelegate.outset != outset ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.maxOpacity != maxOpacity;
}
