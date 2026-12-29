import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/color.dart';
import '../home_splash_messages.dart';
import 'home_splash_space.dart';

// Freeze only decorative motion in tests of unrelated home flows.
final homeSplashAnimationProvider = Provider<bool>((ref) => true);

class HomeSplashBrand extends ConsumerStatefulWidget {
  const HomeSplashBrand({
    super.key,
    this.titleSize = 27,
    this.messages = homeSplashMessages,
    this.event,
    this.hidden = false,
    this.messageRevision = 0,
  });

  final double titleSize;
  final List<String> messages;

  /// Shown first; changing the phrase returns to [messages].
  final String? event;
  final bool hidden;
  final int messageRevision;

  @override
  ConsumerState<HomeSplashBrand> createState() => _HomeSplashBrandState();
}

class _HomeSplashBrandState extends ConsumerState<HomeSplashBrand> {
  String? _selected;
  bool _fits = true;

  void _visibilityChanged(bool visible) {
    if (mounted && _fits != visible) setState(() => _fits = visible);
  }

  @override
  void initState() {
    super.initState();
    _selected = widget.event ?? _random();
  }

  @override
  void didUpdateWidget(covariant HomeSplashBrand oldWidget) {
    super.didUpdateWidget(oldWidget);
    final event = widget.event;
    if (event != oldWidget.event &&
        (event != null || _selected == oldWidget.event)) {
      _selected = event ?? _random();
    } else if (oldWidget.messageRevision != widget.messageRevision ||
        // Messages added while a phrase is showing must not replace it.
        ((event == null || _selected != event) &&
            !widget.messages.contains(_selected))) {
      _selected = _random();
    }
  }

  String? _random() {
    final candidates =
        widget.messages
            .where(
              (text) =>
                  text.trim().isNotEmpty && !text.contains(RegExp(r'[\r\n]')),
            )
            .toList()
          ..shuffle();
    return candidates.isEmpty
        ? null
        : candidates.firstWhere(
            (text) => text != _selected,
            orElse: () => candidates.first,
          );
  }

  Size _measure(
    BuildContext context,
    String text,
    TextStyle style,
    TextScaler scaler,
  ) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: scaler,
      locale: Localizations.maybeLocaleOf(context),
    )..layout();
    final size = painter.size;
    painter.dispose();
    return size;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = theme.extension<HongikPalette>() ?? HongikPalette.light;
    // The app name is the only text in this typeface: it belongs to the logo.
    final titleStyle = TextStyle(
      fontFamily: 'DoHyeon',
      fontSize: widget.titleSize,
      height: 1.1,
      letterSpacing: 0,
      color: palette.brandName,
    );
    // Brand text yields to the content when text is enlarged, so the phrase
    // stays clear of the info button and the card title.
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3);
    final style = theme.textTheme.bodySmall!.copyWith(
      fontFamily: 'Pretendard',
      fontSize: 16,
      height: 1,
      letterSpacing: 0,
      fontWeight: FontWeight.w800,
      color: const Color(0xFFFFFF00),
    );
    final animate = ref.watch(homeSplashAnimationProvider);
    final title = _measure(context, '홍익인간', titleStyle, scaler);
    final anchor = title.bottomRight(Offset.zero);
    String? visible;
    Size? padded;
    Rect? envelope;
    Rect? placement;
    final allowed =
        !widget.hidden && MediaQuery.viewInsetsOf(context).bottom == 0;
    if (allowed) {
      final text = _selected;
      if (text != null) {
        final size = _measure(context, text, style, scaler);
        final candidate = Size(size.width + 8, size.height + 8);
        final bounds = _splashEnvelope(candidate);
        visible = text;
        padded = candidate;
        envelope = bounds;
        placement = bounds.shift(anchor);
      }
    }
    return SizedBox.fromSize(
      size: title,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Text(
            '홍익인간',
            style: titleStyle,
            textScaler: scaler,
            maxLines: 1,
            softWrap: false,
          ),
          if (visible != null)
            Positioned(
              key: const ValueKey('home-splash-bounds'),
              left: placement!.left,
              top: placement.top,
              width: placement.width,
              height: placement.height,
              child: HomeSplashGuard(
                polygon: _splashPolygon(padded!)
                    .map((point) => point - envelope!.topLeft)
                    .toList(),
                onVisibilityChanged: _visibilityChanged,
                child: IgnorePointer(
                  child: Semantics(
                    container: true,
                    label: visible,
                    child: ExcludeSemantics(
                      child: _fits
                          ? MediaQuery.withClampedTextScaling(
                              maxScaleFactor: 1.3,
                              child: RepaintBoundary(
                                child: _PulsingSplash(
                                  text: visible,
                                  style: style,
                                  size: padded,
                                  anchor: -envelope!.topLeft,
                                  animate: animate,
                                ),
                              ),
                            )
                          : const SizedBox.expand(),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

const _angle = -20 * math.pi / 180;

List<Offset> _splashPolygon(Size size) =>
    [
          Offset(-size.width / 2, -4),
          Offset(size.width / 2, -4),
          Offset(size.width / 2, size.height - 4),
          Offset(-size.width / 2, size.height - 4),
        ]
        .map(
          (point) => Offset(
            point.dx * math.cos(_angle) - point.dy * math.sin(_angle),
            point.dx * math.sin(_angle) + point.dy * math.cos(_angle),
          ),
        )
        .toList();

// Bounds relative to the text's top-edge midpoint, excluding the 4px padding.
Rect _splashEnvelope(Size size) {
  final cosine = math.cos(_angle);
  final sine = math.sin(_angle);
  return Rect.fromLTRB(
    -size.width / 2 * cosine + 4 * sine,
    size.width / 2 * sine - 4 * cosine,
    size.width / 2 * cosine - (size.height - 4) * sine,
    -size.width / 2 * sine + (size.height - 4) * cosine,
  );
}

class _PulsingSplash extends StatefulWidget {
  const _PulsingSplash({
    required this.text,
    required this.style,
    required this.size,
    required this.animate,
    required this.anchor,
  });
  final String text;
  final TextStyle style;
  final Size size;
  final bool animate;
  final Offset anchor;

  @override
  State<_PulsingSplash> createState() => _PulsingSplashState();
}

class _PulsingSplashState extends State<_PulsingSplash>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  void _updateMotion() {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    final enabled =
        widget.animate &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled &&
        (lifecycle == null || lifecycle == AppLifecycleState.resumed);
    if (enabled && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!enabled) {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateMotion();
  }

  @override
  void didUpdateWidget(covariant _PulsingSplash oldWidget) {
    super.didUpdateWidget(oldWidget);
    _updateMotion();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _updateMotion();

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final outline = Paint()
      ..color = const Color(0xFF252525)
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 3;
    final alignment = Alignment(0, -1 + 8 / widget.size.height);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: widget.anchor.dx - widget.size.width / 2,
          top: widget.anchor.dy - 4,
          width: widget.size.width,
          height: widget.size.height,
          child: Transform.rotate(
            angle: _angle,
            alignment: alignment,
            child: _AnimatedSplashScale(
              animation: _controller,
              alignment: alignment,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Stack(
                  children: [
                    Text(
                      widget.text,
                      maxLines: 1,
                      softWrap: false,
                      style: widget.style.copyWith(
                        color: null,
                        foreground: outline,
                      ),
                    ),
                    Text(
                      widget.text,
                      key: const ValueKey('home-splash-text'),
                      maxLines: 1,
                      softWrap: false,
                      style: widget.style.copyWith(
                        shadows: const [
                          Shadow(
                            color: Color(0xFF252525),
                            offset: Offset(1.5, 1.5),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _AnimatedSplashScale extends SingleChildRenderObjectWidget {
  const _AnimatedSplashScale({
    required this.animation,
    required this.alignment,
    required super.child,
  });

  final Animation<double> animation;
  final Alignment alignment;

  @override
  _RenderAnimatedSplashScale createRenderObject(BuildContext context) =>
      _RenderAnimatedSplashScale(animation: animation, alignment: alignment);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderAnimatedSplashScale renderObject,
  ) {
    renderObject
      ..animation = animation
      ..alignment = alignment;
  }
}

class _RenderAnimatedSplashScale extends RenderTransform {
  _RenderAnimatedSplashScale({
    required Animation<double> animation,
    required Alignment alignment,
  }) : _animation = animation,
       super(
         transform: _matrixFor(animation.value),
         alignment: alignment,
         transformHitTests: false,
       );

  Animation<double> _animation;

  static Matrix4 _matrixFor(double value) {
    final scale = (1.8 - 0.1 * math.sin(value * 2 * math.pi).abs()) / 1.8;
    return Matrix4.diagonal3Values(scale, scale, 1.0);
  }

  set animation(Animation<double> value) {
    if (identical(_animation, value)) return;
    if (attached) _animation.removeListener(_updateTransform);
    _animation = value;
    if (attached) _animation.addListener(_updateTransform);
    _updateTransform();
  }

  void _updateTransform() {
    transform = _matrixFor(_animation.value);
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _animation.addListener(_updateTransform);
    _updateTransform();
  }

  @override
  void detach() {
    _animation.removeListener(_updateTransform);
    super.detach();
  }
}
