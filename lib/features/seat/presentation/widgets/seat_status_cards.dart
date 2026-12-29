import 'package:material_ui/material_ui.dart';
import 'package:hongik_ingan/core/presentation/app_motion.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_animated_switcher.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_notice_transition.dart';
import 'package:hongik_ingan/core/presentation/widgets/loading_wave.dart';
import 'package:hongik_ingan/core/presentation/widgets/press_scale.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:hongik_ingan/features/seat/domain/seat.dart';

class SeatCard extends StatelessWidget {
  const SeatCard({
    super.key,
    required this.seat,
    this.note,
    this.noteLoading = false,
    this.alert = false,
    this.onDetail,
  });

  final Seat seat;

  /// 예측이나 평소 비교 한 줄.
  final String? note;

  /// [note]가 아직 준비되지 않아 영역을 먼저 잡아 두고 물결로 표시할지 여부.
  final bool noteLoading;

  /// 붐비거나 붐빌 것으로 예상할 때만 [note]를 색 띠로 강조한다.
  final bool alert;
  final VoidCallback? onDetail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = theme.extension<HongikPalette>() ?? HongikPalette.light;
    final color = seatUsageColor(context, seat);
    final noteColor = alert ? palette.seatCrowded : palette.textSecondary;
    final hasFooter = note != null || onDetail != null || noteLoading;
    final number = Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '${seat.availableSeats}',
            style: theme.textTheme.headlineLarge?.copyWith(
              fontSize: 22,
              color: theme.colorScheme.onSurface,
              fontWeight: FontWeight.w800,
              height: 1.1,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          TextSpan(
            text: ' / ${seat.totalSeats}석 남음',
            style: theme.textTheme.bodyMedium?.copyWith(
              fontSize: 13,
              color: palette.textSecondary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
    final noteStyle = theme.textTheme.bodyMedium?.copyWith(
      fontSize: 12,
      height: 1.25,
      color: noteColor,
      fontWeight: alert ? FontWeight.w700 : FontWeight.w500,
    );
    final waveHeight = MediaQuery.textScalerOf(context).scale(12) * 1.25;
    final showWave = noteLoading && note == null;

    return PressScale.card(
      enabled: onDetail != null,
      child: Material(
        color: palette.cardSurface,
        animationDuration: Duration.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: palette.cardOutline),
        ),
        child: Semantics(
          button: onDetail != null,
          hint: onDetail != null ? '시간대별 추이 보기' : null,
          child: InkWell(
            onTap: onDetail,
            // 눌림은 카드 축소와 배경색으로 보여준다.
            splashFactory: NoSplash.splashFactory,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(12, 8, 12, hasFooter ? 4 : 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              seat.name,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                height: 1.2,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          SeatPill(label: seatStatusLabel(seat), color: color),
                        ],
                      ),
                      const SizedBox(height: 2),
                      number,
                      const SizedBox(height: 5),
                      ExcludeSemantics(
                        child: _AnimatedSeatProgress(
                          value: (seat.usageRate / 100)
                              .clamp(0.0, 1.0)
                              .toDouble(),
                          minHeight: 4,
                          color: color,
                          backgroundColor: palette.cardSurfaceMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                AppNoticeTransition(
                  child: hasFooter
                      ? Container(
                          margin: const EdgeInsets.fromLTRB(6, 0, 6, 4),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: alert
                                ? noteColor.withValues(alpha: 0.1)
                                : null,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            children: [
                              if (alert) ...[
                                Icon(
                                  Icons.schedule_rounded,
                                  size: 14,
                                  color: noteColor,
                                ),
                                const SizedBox(width: 4),
                              ],
                              Expanded(
                                child: LayoutBuilder(
                                  builder: (context, constraints) =>
                                      AppAnimatedSwitcher(
                                        duration: const Duration(
                                          milliseconds: 180,
                                        ),
                                        layoutBuilder:
                                            AppAnimatedSwitcher.layoutForCurrentChild(
                                              constraints.maxWidth,
                                            ),
                                        child: showWave
                                            ? Align(
                                                key: const ValueKey(
                                                  'seat-note-loading',
                                                ),
                                                alignment: Alignment.centerLeft,
                                                child: Semantics(
                                                  label: '추이 확인 중',
                                                  excludeSemantics: true,
                                                  child: RepaintBoundary(
                                                    key: const ValueKey(
                                                      'seat-note-wave',
                                                    ),
                                                    child: LoadingWave(
                                                      color:
                                                          palette.textSecondary,
                                                      width: waveHeight * 5.0,
                                                      height: waveHeight,
                                                      periods: 5.0,
                                                    ),
                                                  ),
                                                ),
                                              )
                                            : Align(
                                                key: ValueKey(
                                                  'seat-note-${note ?? ''}',
                                                ),
                                                alignment: Alignment.centerLeft,
                                                child: Text(
                                                  note ?? '',
                                                  style: noteStyle,
                                                ),
                                              ),
                                      ),
                                ),
                              ),
                              if (onDetail != null)
                                ExcludeSemantics(
                                  child: Icon(
                                    Icons.chevron_right_rounded,
                                    size: 16,
                                    color: noteColor,
                                  ),
                                )
                              else if (showWave)
                                const SizedBox(height: 16),
                            ],
                          ),
                        )
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class SeatPill extends StatelessWidget {
  const SeatPill({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.background,
  });

  final String label;
  final Color color;
  final IconData? icon;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: background ?? color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelMedium
                  ?.copyWith(color: color, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _AnimatedSeatProgress extends StatelessWidget {
  const _AnimatedSeatProgress({
    required this.value,
    required this.color,
    required this.backgroundColor,
    required this.minHeight,
  });

  final double value;
  final Color color;
  final Color backgroundColor;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: value),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : AppMotion.layoutDuration,
      curve: Curves.easeOutCubic,
      builder: (context, animatedValue, child) {
        return LinearProgressIndicator(
          value: animatedValue,
          minHeight: minHeight,
          borderRadius: BorderRadius.circular(999),
          color: color,
          backgroundColor: backgroundColor,
        );
      },
    );
  }
}

String seatStatusLabel(Seat seat) {
  if (seat.availableSeats <= 0) return '만석';
  if (seat.usageRate >= 85) return '혼잡';
  if (seat.usageRate >= 65) return '다소 혼잡';
  if (seat.usageRate >= 40) return '보통';
  return '여유';
}

Color seatUsageColor(BuildContext context, Seat seat) {
  final palette =
      Theme.of(context).extension<HongikPalette>() ?? HongikPalette.light;
  if (seat.availableSeats <= 0 || seat.usageRate >= 85) {
    return palette.seatCrowded;
  }
  if (seat.usageRate >= 65) {
    return palette.warning;
  }
  if (seat.usageRate >= 40) {
    return palette.seatModerate;
  }
  return palette.seatAvailable;
}
