import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_dialog.dart';
import 'package:hongik_ingan/core/presentation/widgets/keep_words_text.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:hongik_ingan/core/time/campus_clock.dart';
import 'package:hongik_ingan/features/seat/domain/seat.dart';
import 'package:hongik_ingan/features/seat/domain/seat_history.dart';
import 'package:hongik_ingan/features/seat/presentation/widgets/seat_history_chart.dart';
import 'package:hongik_ingan/features/seat/presentation/widgets/seat_status_cards.dart';

String seatForecastLabel(SeatForecast forecast) {
  final fullAt = forecast.fullAt;
  final relieveAt = forecast.relieveAt;
  if (forecast.full) {
    return relieveAt == null
        ? '당분간 붐벼요'
        : '${_roughTime(relieveAt)} 자리가 날 수 있어요';
  }
  return fullAt == null ? '당분간 자리가 있어요' : '${_roughTime(fullAt)} 붐빌 수 있어요';
}

// 예측 시각은 30분 단위로 맞출 만큼 정확하지 않아 시까지만 말한다.
String _roughTime(DateTime instant) => '${toCampusTime(instant).hour}시 무렵';

void showSeatHistory(
  BuildContext context,
  SeatLocation location,
  Seat seat,
  SeatHistory history,
) {
  final media = MediaQuery.of(context);
  final isSheet = media.size.width < 600;
  final content = _SeatHistoryDetail(
    location: location,
    seat: seat,
    history: history,
    sheetPresentation: isSheet,
  );
  if (isSheet) {
    unawaited(
      showAppBottomSheet<void>(
        context: context,
        showDragHandle: media.size.height >= 600,
        builder: (context) => content,
      ),
    );
  } else {
    unawaited(
      showAppDialog<void>(
        context: context,
        builder: (context) => Dialog(
          clipBehavior: Clip.antiAlias,
          child: Semantics(
            scopesRoute: true,
            explicitChildNodes: true,
            child: content,
          ),
        ),
      ),
    );
  }
}

class _SeatHistoryDetail extends StatelessWidget {
  const _SeatHistoryDetail({
    required this.location,
    required this.seat,
    required this.history,
    required this.sheetPresentation,
  });

  final SeatLocation location;
  final Seat seat;
  final SeatHistory history;
  final bool sheetPresentation;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = theme.extension<HongikPalette>() ?? HongikPalette.light;
    final meta = theme.textTheme.bodySmall?.copyWith(
      color: palette.textSecondary,
    );
    final stale = history.isStaleAt(DateTime.now());
    final forecast = stale ? null : history.forecast;
    final usual = stale ? null : history.usual;
    final observed = toCampusTime(history.observedAt);
    final date = stale ? '${observed.month}월 ${observed.day}일 ' : '';
    final stamp =
        '$date${observed.hour.toString().padLeft(2, '0')}:'
        '${observed.minute.toString().padLeft(2, '0')} 기준'
        '${stale ? ' · 이전 정보' : ''}';

    final fullAt = forecast?.fullAt;
    final relieveAt = forecast?.relieveAt;
    final String headline;
    if (forecast != null &&
        !forecast.full &&
        fullAt != null &&
        relieveAt != null) {
      final full = _roughTime(fullAt);
      final relieve = _roughTime(relieveAt);
      headline = full == relieve
          ? '$full 잠깐 붐빌 수 있어요'
          : '$full 붐비고\n$relieve 풀릴 수 있어요';
    } else {
      headline = forecast != null
          ? seatForecastLabel(forecast)
          : '지금 ${seat.availableSeats}석 남았어요';
    }
    final showCloseButton =
        !sheetPresentation || MediaQuery.sizeOf(context).height < 600;

    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              sheetPresentation ? (showCloseButton ? 8 : 0) : 16,
              showCloseButton ? 8 : 16,
              0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${location.label} · ${seat.name} · $stamp',
                        style: meta,
                      ),
                    ),
                    if (showCloseButton)
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(
                          Icons.close_rounded,
                          semanticLabel: '닫기',
                        ),
                      ),
                  ],
                ),
                Padding(
                  padding: EdgeInsets.only(right: showCloseButton ? 8 : 0),
                  child: Semantics(
                    namesRoute: true,
                    container: true,
                    child: KeepWordsText(
                      headline,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        height: 1.35,
                      ),
                    ),
                  ),
                ),
                if (usual != null) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: SeatPill(
                      label: usual.label,
                      color: usual == SeatUsualLevel.busy
                          ? palette.seatCrowded
                          : palette.textSecondary,
                      icon: switch (usual) {
                        SeatUsualLevel.busy => Icons.trending_up_rounded,
                        SeatUsualLevel.quiet => Icons.trending_down_rounded,
                        SeatUsualLevel.similar => Icons.trending_flat_rounded,
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              sheetPresentation ? 20 : 16,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (forecast != null) ...[
                  _stats(context, forecast, meta, palette.cardOutline),
                  const SizedBox(height: 20),
                ],
                if (history.today.isEmpty && history.average.isEmpty)
                  Text('표시할 기록이 충분하지 않아요.', style: meta)
                else
                  SeatHistoryChart(
                    today: history.today,
                    forecast: forecast,
                    average: history.average,
                    meta: meta!,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _stats(
    BuildContext context,
    SeatForecast forecast,
    TextStyle? meta,
    Color dividerColor,
  ) {
    final theme = Theme.of(context);
    final values = [
      ('지금', seat.availableSeats),
      ('30분 뒤', forecast.seats30),
      ('1시간 뒤', forecast.seats60),
    ];
    Widget stat((String, int) value) => Column(
      children: [
        Text(value.$1, style: meta),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '${value.$2}',
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              TextSpan(text: '석', style: theme.textTheme.bodyMedium),
            ],
          ),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        if (constraints.maxWidth < 240 * scale) {
          return Column(spacing: 12, children: [...values.map(stat)]);
        }
        return IntrinsicHeight(
          child: Row(
            children: [
              for (final (index, value) in values.indexed) ...[
                if (index > 0) VerticalDivider(width: 1, color: dividerColor),
                Expanded(child: stat(value)),
              ],
            ],
          ),
        );
      },
    );
  }
}
