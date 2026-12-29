import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:hongik_ingan/features/auth/application/session_controller.dart';
import 'package:hongik_ingan/features/update/domain/update_check_result.dart';
import 'package:material_ui/material_ui.dart';

import '../home_splash_messages.dart';
import 'home_splash_brand.dart';
import 'home_splash_space.dart';

/// Sizes of the one-row header. The name never outgrows the lecture below it.
@immutable
class HomeHeaderMetrics {
  const HomeHeaderMetrics({
    required this.titleSize,
    required this.logoSize,
    required this.gapBelow,
  });

  static const mobile = HomeHeaderMetrics(
    titleSize: 32,
    logoSize: 61,
    gapBelow: 36,
  );
  static const narrow = HomeHeaderMetrics(
    titleSize: 30,
    logoSize: 57,
    gapBelow: 28,
  );
  static const compact = HomeHeaderMetrics(
    titleSize: 27,
    logoSize: 45,
    gapBelow: 14,
  );
  static const wide = HomeHeaderMetrics(
    titleSize: 35,
    logoSize: 67,
    gapBelow: 56,
  );
  static const stacked = HomeHeaderMetrics(
    titleSize: 36,
    logoSize: 68,
    gapBelow: 56,
  );

  static const infoButtonSize = 48.0;

  final double titleSize;
  final double logoSize;

  /// Distance to the cards when the screen is not short of space.
  final double gapBelow;

  double get height => math.max(logoSize, infoButtonSize);

  static HomeHeaderMetrics lerp(
    HomeHeaderMetrics a,
    HomeHeaderMetrics b,
    double t,
  ) => HomeHeaderMetrics(
    titleSize: lerpDouble(a.titleSize, b.titleSize, t)!,
    logoSize: lerpDouble(a.logoSize, b.logoSize, t)!,
    gapBelow: lerpDouble(a.gapBelow, b.gapBelow, t)!,
  );

  @override
  bool operator ==(Object other) =>
      other is HomeHeaderMetrics &&
      other.titleSize == titleSize &&
      other.logoSize == logoSize &&
      other.gapBelow == gapBelow;

  @override
  int get hashCode => Object.hash(titleSize, logoSize, gapBelow);
}

typedef HomeHeaderBuilder = Widget Function(HomeHeaderMetrics metrics);

/// Moves and resizes the header on the same timeline as the cards.
class HomeAnimatedHeader extends StatelessWidget {
  const HomeAnimatedHeader({
    super.key,
    required this.metrics,
    required this.duration,
    this.curve = Curves.easeInOutCubic,
    required this.builder,
  });

  final HomeHeaderMetrics metrics;
  final Duration duration;
  final Curve curve;
  final HomeHeaderBuilder builder;

  @override
  Widget build(BuildContext context) =>
      TweenAnimationBuilder<HomeHeaderMetrics>(
        tween: _HeaderMetricsTween(end: metrics),
        duration: duration,
        curve: curve,
        builder: (context, metrics, _) => builder(metrics),
      );
}

class _HeaderMetricsTween extends Tween<HomeHeaderMetrics> {
  _HeaderMetricsTween({required HomeHeaderMetrics end}) : super(end: end);

  @override
  HomeHeaderMetrics lerp(double t) => HomeHeaderMetrics.lerp(begin!, end!, t);
}

/// Logo, name and the app info button in one row.
class HomeHeader extends ConsumerStatefulWidget {
  const HomeHeader({
    super.key,
    required this.metrics,
    required this.centered,
    required this.onShowAppInfo,
  });

  final HomeHeaderMetrics metrics;

  /// Groups the info button with the name instead of using the full width.
  final bool centered;
  final VoidCallback onShowAppInfo;

  @override
  ConsumerState<HomeHeader> createState() => _HomeHeaderState();
}

class _HomeHeaderState extends ConsumerState<HomeHeader> {
  int _messageRevision = 0;

  // Keeps a full-length phrase between the name and the info button.
  static const _groupedInfoGap = 100.0;

  @override
  Widget build(BuildContext context) {
    final metrics = widget.metrics;
    final content = Stack(
      key: const ValueKey('home-page-header'),
      clipBehavior: Clip.none,
      children: [
        // Paint below the splash; its IgnorePointer keeps this target clickable.
        Positioned(
          top: (metrics.height - HomeHeaderMetrics.infoButtonSize) / 2,
          right: 0,
          child: _InfoButton(onPressed: widget.onShowAppInfo),
        ),
        SizedBox(
          height: metrics.height,
          child: Row(
            mainAxisSize: widget.centered ? MainAxisSize.min : MainAxisSize.max,
            children: [
              _buildLogo(context),
              SizedBox(width: metrics.titleSize * 0.4),
              HomeSplashBrand(
                titleSize: metrics.titleSize,
                messages: ref.watch(homeSplashMessagesProvider),
                event: ref.watch(homeSplashEventProvider),
                messageRevision: _messageRevision,
                hidden: MediaQuery.viewInsetsOf(context).bottom > 0,
              ),
              if (widget.centered) const SizedBox(width: _groupedInfoGap),
              if (!widget.centered) const Spacer(),
              const SizedBox(width: HomeHeaderMetrics.infoButtonSize),
            ],
          ),
        ),
      ],
    );
    return widget.centered ? Center(child: content) : content;
  }

  Widget _buildLogo(BuildContext context) {
    final palette =
        Theme.of(context).extension<HongikPalette>() ?? HongikPalette.light;
    final size = widget.metrics.logoSize;
    final radius = BorderRadius.circular(size * 0.27);
    return HomeSplashObstacle(
      child: Semantics(
        label: '홍익인간 앱 로고',
        hint: '누르면 스플래시 문구를 바꿔요',
        image: true,
        button: true,
        child: Material(
          color: palette.brandNavy,
          borderRadius: radius,
          child: InkWell(
            onTap: () => setState(() => _messageRevision++),
            borderRadius: radius,
            child: SizedBox.square(
              dimension: size,
              child: Padding(
                padding: EdgeInsets.all(size * 0.07),
                child: Image.asset(
                  'assets/images/icon_foreground.png',
                  excludeFromSemantics: true,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoButton extends StatelessWidget {
  const _InfoButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = theme.extension<HongikPalette>() ?? HongikPalette.light;
    return SizedBox.square(
      dimension: HomeHeaderMetrics.infoButtonSize,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: palette.cardSurface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: palette.cardOutline),
        ),
        child: Consumer(
          builder: (context, ref, child) {
            final hasUpdate =
                !kIsWeb &&
                ref.watch(
                  sessionControllerProvider.select(
                    (state) =>
                        state.updateCheck.status == UpdateCheckStatus.available,
                  ),
                );
            return IconButton(
              tooltip: hasUpdate ? '앱 정보 · 새 버전이 있어요' : '앱 정보 및 문제 해결',
              onPressed: onPressed,
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              padding: EdgeInsets.zero,
              style: ButtonStyle(
                shape: WidgetStatePropertyAll(
                  RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              // 새 버전이 있으면 앱 정보에서 확인하도록 점을 붙인다.
              icon: Badge(
                key: const ValueKey('app-info-update-badge'),
                isLabelVisible: hasUpdate,
                smallSize: 8,
                backgroundColor: theme.colorScheme.primary,
                child: Icon(
                  Icons.info_outline_rounded,
                  size: 26,
                  color: theme.colorScheme.onSurface,
                  semanticLabel: hasUpdate ? '업데이트 가능' : null,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
