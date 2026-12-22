import 'package:material_ui/material_ui.dart';
import 'package:hongik_ingan/core/presentation/app_motion.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:hongik_ingan/features/seat/domain/seat.dart';

class SeatCard extends StatelessWidget {
  const SeatCard({super.key, required this.seat});

  final Seat seat;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = theme.extension<HongikPalette>() ?? HongikPalette.light;

    final usageValue = (seat.usageRate / 100).clamp(0.0, 1.0).toDouble();
    final usageColor = _usageColor(context, seat);
    final statusLabel = _statusLabel(seat);

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: BoxDecoration(
        color: palette.cardSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.cardOutline),
      ),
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
                    height: 1.1,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: usageColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  statusLabel,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: usageColor,
                    fontWeight: FontWeight.w600,
                    height: 1,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text.rich(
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
          ),
          const SizedBox(height: 8),
          _AnimatedSeatProgress(
            value: usageValue,
            minHeight: 6,
            color: usageColor,
            backgroundColor: palette.cardSurfaceMuted,
          ),
        ],
      ),
    );
  }

  String _statusLabel(Seat seat) {
    if (seat.availableSeats <= 0) {
      return '만석';
    }

    final usageRate = seat.usageRate;
    if (usageRate >= 85) {
      return '혼잡';
    }
    if (usageRate >= 65) {
      return '다소 혼잡';
    }
    if (usageRate >= 40) {
      return '보통';
    }
    return '여유';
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

Color _usageColor(BuildContext context, Seat seat) {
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
