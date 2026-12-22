import 'package:material_ui/material_ui.dart';
import 'package:hongik_ingan/core/presentation/app_motion.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_notice_transition.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:hongik_ingan/features/seat/domain/seat.dart';

class SeatCard extends StatelessWidget {
  const SeatCard({
    super.key,
    required this.seat,
    this.note,
    this.alert = false,
    this.onDetail,
  });

  final Seat seat;

  /// 예측이나 평소 비교 한 줄.
  final String? note;

  /// 붐비거나 붐빌 것으로 예상할 때만 [note]를 색 띠로 강조한다.
  final bool alert;
  final VoidCallback? onDetail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = theme.extension<HongikPalette>() ?? HongikPalette.light;
    final color = seatUsageColor(context, seat);
    final noteColor = alert ? palette.seatCrowded : palette.textSecondary;
    final number = Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '${seat.availableSeats}',
            style: theme.textTheme.headlineLarge?.copyWith(
              fontSize: 32,
              color: theme.colorScheme.onSurface,
              fontWeight: FontWeight.w800,
              height: 1.2,
            ),
          ),
          TextSpan(
            text: ' / ${seat.totalSeats}석 남음',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: palette.textSecondary,
            ),
          ),
        ],
      ),
    );

    return Material(
      color: palette.cardSurface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: palette.cardOutline),
      ),
      child: InkWell(
        onTap: onDetail,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          seat.name,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SeatPill(label: _statusLabel(seat), color: color),
                    ],
                  ),
                  const SizedBox(height: 4),
                  number,
                  const SizedBox(height: 8),
                  _AnimatedSeatProgress(
                    value: (seat.usageRate / 100).clamp(0.0, 1.0).toDouble(),
                    minHeight: 6,
                    color: color,
                    backgroundColor: palette.cardSurfaceMuted,
                  ),
                ],
              ),
            ),
            AppNoticeTransition(
              child: note != null || onDetail != null
                  ? Container(
                      margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: alert ? noteColor.withValues(alpha: 0.1) : null,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          if (alert) ...[
                            Icon(
                              Icons.schedule_rounded,
                              size: 16,
                              color: noteColor,
                            ),
                            const SizedBox(width: 6),
                          ],
                          Expanded(
                            child: Text(
                              note ?? '',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: noteColor,
                                fontWeight: alert
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                          ),
                          if (onDetail != null)
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 20,
                              color: noteColor,
                              semanticLabel: '자세히',
                            ),
                        ],
                      ),
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  String _statusLabel(Seat seat) {
    if (seat.availableSeats <= 0) return '만석';
    if (seat.usageRate >= 85) return '혼잡';
    if (seat.usageRate >= 65) return '다소 혼잡';
    if (seat.usageRate >= 40) return '보통';
    return '여유';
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
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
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
