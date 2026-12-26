import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 발견하기 어려운 기능이나 신기능을 최초 1회 자동 툴팁으로 안내한다.
///
/// [enabled]가 true인 동안 화면에 표시되면 [delay] 뒤에 툴팁을 한 번 띄우고
/// 기기에 이력을 저장한다. 이미 본 뒤에는 [passiveMessage]가 있을 때만
/// 일반 호버·길게 누르기 툴팁으로 동작한다.
class FeatureHintTooltip extends StatefulWidget {
  const FeatureHintTooltip({
    super.key,
    required this.hintId,
    required this.message,
    required this.child,
    this.enabled = true,
    this.passiveMessage,
    this.delay = defaultDelay,
    this.showDuration = defaultShowDuration,
  });

  static const defaultDelay = Duration(milliseconds: 500);
  static const defaultShowDuration = Duration(seconds: 4);

  static const _prefsKey = 'seen_feature_hints';
  static Set<String>? _seenCache;
  static Future<Set<String>>? _loadingSeen;
  static String? _activeHintId;
  static final _resetNotifier = ValueNotifier<int>(0);
  static final _replayNotifier = ValueNotifier<int>(0);

  final String hintId;
  final String message;
  final Widget child;
  final bool enabled;
  final String? passiveMessage;
  final Duration delay;
  final Duration showDuration;

  static Future<Set<String>> _loadSeen() {
    final cached = _seenCache;
    if (cached != null) return Future.value(cached);
    return _loadingSeen ??= () async {
      try {
        final prefs = await SharedPreferences.getInstance();
        final loaded = prefs.getStringList(_prefsKey)?.toSet() ?? <String>{};
        _seenCache = loaded;
        return loaded;
      } catch (_) {
        final empty = <String>{};
        _seenCache = empty;
        return empty;
      } finally {
        _loadingSeen = null;
      }
    }();
  }

  /// 사용자가 기능을 먼저 사용했을 때 1회성 안내를 생략하도록 기록한다.
  static Future<void> markSeen(String hintId) async {
    final seen = await _loadSeen();
    if (!seen.add(hintId)) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_prefsKey, seen.toList(growable: false));
    } catch (_) {
      // 메모리 캐시는 이미 갱신되어 같은 세션에서는 다시 띄우지 않는다.
    }
  }

  /// 저장된 1회성 힌트 노출 이력을 모두 지운다.
  static Future<void> clearSeen() async {
    _seenCache = <String>{};
    _loadingSeen = null;
    _activeHintId = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefsKey);
    } catch (_) {}
    _resetNotifier.value++;
  }

  /// 현재 화면에 표시 중인 힌트 툴팁을 디버그 미리보기용으로 다시 띄운다.
  static void replayVisible() {
    _activeHintId = null;
    _replayNotifier.value++;
  }

  @visibleForTesting
  static void resetForTesting() {
    _seenCache = null;
    _loadingSeen = null;
    _activeHintId = null;
  }

  @override
  State<FeatureHintTooltip> createState() => _FeatureHintTooltipState();
}

class _FeatureHintTooltipState extends State<FeatureHintTooltip> {
  final _tooltipKey = GlobalKey<TooltipState>();
  Timer? _delayTimer;
  Timer? _releaseTimer;
  bool _showingHint = false;
  bool _checked = false;

  @override
  void initState() {
    super.initState();
    FeatureHintTooltip._resetNotifier.addListener(_handleReset);
    FeatureHintTooltip._replayNotifier.addListener(_handleReplay);
    _maybeSchedule();
  }

  @override
  void didUpdateWidget(covariant FeatureHintTooltip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.hintId != widget.hintId) {
      _cancelTimers();
      _showingHint = false;
      _checked = false;
    }
    if (!widget.enabled) {
      _delayTimer?.cancel();
      _delayTimer = null;
      return;
    }
    if (!oldWidget.enabled || oldWidget.hintId != widget.hintId) {
      _maybeSchedule();
    }
  }

  @override
  void dispose() {
    FeatureHintTooltip._resetNotifier.removeListener(_handleReset);
    FeatureHintTooltip._replayNotifier.removeListener(_handleReplay);
    _cancelTimers();
    if (FeatureHintTooltip._activeHintId == widget.hintId) {
      FeatureHintTooltip._activeHintId = null;
    }
    super.dispose();
  }

  void _handleReset() {
    if (!mounted) return;
    _cancelTimers();
    if (_showingHint) setState(() => _showingHint = false);
    _checked = false;
    _maybeSchedule();
  }

  void _handleReplay() {
    if (!mounted || !TickerMode.valuesOf(context).enabled) return;
    if (FeatureHintTooltip._activeHintId != null &&
        FeatureHintTooltip._activeHintId != widget.hintId) {
      return;
    }
    _cancelTimers();
    _presentTooltip(persistSeen: false);
  }

  void _cancelTimers() {
    _delayTimer?.cancel();
    _delayTimer = null;
    _releaseTimer?.cancel();
    _releaseTimer = null;
  }

  void _maybeSchedule() {
    if (!widget.enabled || _checked || _delayTimer != null) return;
    _checked = true;
    unawaited(_prepareAndSchedule());
  }

  Future<void> _prepareAndSchedule() async {
    final seen = await FeatureHintTooltip._loadSeen();
    if (!mounted || !widget.enabled) return;
    if (seen.contains(widget.hintId)) return;

    _delayTimer?.cancel();
    _delayTimer = Timer(widget.delay, _showIfVisible);
  }

  void _showIfVisible() {
    _delayTimer = null;
    if (!mounted || !widget.enabled) return;
    if (!TickerMode.valuesOf(context).enabled) return;
    final seen = FeatureHintTooltip._seenCache;
    if (seen != null && seen.contains(widget.hintId)) return;
    // 한 화면에 1회성 힌트가 동시에 겹치지 않게 한다.
    if (FeatureHintTooltip._activeHintId != null &&
        FeatureHintTooltip._activeHintId != widget.hintId) {
      return;
    }

    _presentTooltip(persistSeen: true);
  }

  void _presentTooltip({required bool persistSeen}) {
    setState(() => _showingHint = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_showingHint) return;
      if (!TickerMode.valuesOf(context).enabled) {
        setState(() => _showingHint = false);
        return;
      }
      final shown = _tooltipKey.currentState?.ensureTooltipVisible() ?? false;
      if (!shown) {
        setState(() => _showingHint = false);
        return;
      }
      FeatureHintTooltip._activeHintId = widget.hintId;
      if (persistSeen) {
        unawaited(FeatureHintTooltip.markSeen(widget.hintId));
      }
      _releaseTimer?.cancel();
      _releaseTimer = Timer(widget.showDuration, () {
        if (FeatureHintTooltip._activeHintId == widget.hintId) {
          FeatureHintTooltip._activeHintId = null;
        }
        if (mounted && _showingHint) {
          setState(() => _showingHint = false);
        }
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final effectiveMessage = _showingHint
        ? widget.message
        : (widget.passiveMessage ?? '');
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    return Tooltip(
      key: _tooltipKey,
      message: effectiveMessage,
      showDuration: _showingHint ? widget.showDuration : null,
      verticalOffset: _showingHint ? 12 : null,
      textStyle: _showingHint
          ? TextStyle(
              fontFamily: 'Pretendard',
              fontSize: 13,
              fontWeight: FontWeight.w600,
              height: 1.35,
              color: colorScheme.onPrimary,
            )
          : null,
      decoration: _showingHint
          ? ShapeDecoration(
              color: colorScheme.primary,
              shape: const _TooltipBubbleBorder(),
              shadows: [
                BoxShadow(
                  color: isDark
                      ? const Color(0x52000000)
                      : const Color(0x3305014A),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
            )
          : null,
      child: widget.child,
    );
  }
}

class _TooltipBubbleBorder extends ShapeBorder {
  const _TooltipBubbleBorder();

  static const _radius = 10.0;
  static const _arrowWidth = 10.0;
  static const _arrowHeight = 5.0;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect, textDirection: textDirection);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    final bubble = RRect.fromRectAndRadius(
      rect,
      const Radius.circular(_radius),
    );
    final centerX = rect.center.dx;
    final tail = Path()
      ..moveTo(centerX - _arrowWidth / 2, rect.bottom - 0.5)
      ..lineTo(centerX, rect.bottom + _arrowHeight)
      ..lineTo(centerX + _arrowWidth / 2, rect.bottom - 0.5)
      ..close();
    return Path.combine(PathOperation.union, Path()..addRRect(bubble), tail);
  }

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {}

  @override
  ShapeBorder scale(double t) => this;
}
