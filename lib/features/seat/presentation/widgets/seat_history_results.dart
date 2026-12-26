import 'dart:async';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_content_fade.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_dialog.dart';
import 'package:hongik_ingan/core/presentation/widgets/compact_warning_icon.dart';
import 'package:hongik_ingan/core/presentation/widgets/keep_words_text.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:hongik_ingan/features/seat/domain/seat.dart';
import 'package:hongik_ingan/features/seat/presentation/widgets/seat_status_cards.dart';

// 15분 수집 주기에 수집 지연 여유 5분을 더한 값
const _maxGap = Duration(minutes: 20);

class SeatHistoryResults extends StatefulWidget {
  const SeatHistoryResults({
    super.key,
    required this.location,
    required this.rooms,
    required this.updatedAt,
    required this.roomWidth,
    this.fetchHistory,
    this.retryNotifier,
  });
  final SeatLocation location;
  final List<Seat> rooms;
  final DateTime updatedAt;
  final double roomWidth;
  final Future<Map<String, dynamic>> Function(SeatLocation)? fetchHistory;
  final ValueNotifier<VoidCallback?>? retryNotifier;

  @override
  State<SeatHistoryResults> createState() => _SeatHistoryResultsState();
}

class _SeatHistoryResultsState extends State<SeatHistoryResults> {
  static final Map<SeatLocation, ({Map<String, dynamic> data, DateTime at})>
  _sharedCache = {};
  final Map<SeatLocation, ({Map<String, dynamic> data, DateTime at})>
  _localCache = {};
  Map<SeatLocation, ({Map<String, dynamic> data, DateTime at})> get _cache =>
      widget.fetchHistory == null ? _sharedCache : _localCache;

  // 갱신하는 동안에는 이전 결과를 유지해 카드 높이가 바뀌지 않게 한다.
  Map<String, dynamic>? _history;
  bool _failed = false;
  int _request = 0;
  DateTime? _requestedAt;
  final Dio _dio = Dio(
    BaseOptions(
      baseUrl: kIsWeb
          ? ''
          : const String.fromEnvironment(
              'VOTE_API_BASE_URL',
              defaultValue: 'https://hongik-ingan.vercel.app',
            ),
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 15),
    ),
  );

  @override
  void initState() {
    super.initState();
    _restoreOrLoad(deferredNotify: true);
  }

  void _syncRetryNotifier({bool deferred = false}) {
    final notifier = widget.retryNotifier;
    if (notifier == null) return;
    final next = _failed ? _retry : null;
    if (deferred) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || widget.retryNotifier != notifier) return;
        notifier.value = _failed ? _retry : null;
      });
    } else {
      notifier.value = next;
    }
  }

  void _retry() {
    if (!mounted) return;
    setState(() => _failed = false);
    _syncRetryNotifier();
    _load(manual: true);
  }

  void _restoreOrLoad({bool deferredNotify = false}) {
    final cached = _cache[widget.location];
    if (cached != null) {
      _history = cached.data;
      _requestedAt = cached.at;
      _failed = false;
      _syncRetryNotifier(deferred: deferredNotify);
      if (DateTime.now().difference(cached.at) < const Duration(minutes: 5)) {
        return;
      }
    } else {
      _history = null;
      _requestedAt = null;
      _failed = false;
      _syncRetryNotifier(deferred: deferredNotify);
    }
    _load();
  }

  Future<void> _load({bool manual = false}) async {
    final request = ++_request;
    final location = widget.location;
    final requestedAt = DateTime.now();
    _requestedAt = requestedAt;
    try {
      final history =
          await (widget.fetchHistory?.call(location) ??
              _dio
                  .get<Map<String, dynamic>>(
                    '/api/seat-history',
                    queryParameters: {'location': location.name},
                  )
                  .then(
                    (response) => Map<String, dynamic>.from(
                      response.data!['rooms'] as Map,
                    ),
                  ));
      _cache[location] = (data: history, at: requestedAt);
      if (!mounted || request != _request) return;
      setState(() {
        _history = history;
        _failed = false;
      });
      _syncRetryNotifier();
    } catch (_) {
      if (!mounted || request != _request) return;
      setState(() => _failed = true);
      _syncRetryNotifier();
    }
  }

  @override
  void didUpdateWidget(covariant SeatHistoryResults oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.location != oldWidget.location) {
      _request++;
      _restoreOrLoad(deferredNotify: true);
    } else if (widget.updatedAt != oldWidget.updatedAt &&
        (_requestedAt == null ||
            DateTime.now().difference(_requestedAt!) >=
                const Duration(minutes: 5))) {
      _load();
    }
  }

  @override
  void dispose() {
    _dio.close(force: true);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cards = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final room in widget.rooms)
          SizedBox(width: widget.roomWidth, child: _card(context, room)),
      ],
    );
    if (widget.retryNotifier != null || !_failed) {
      return cards;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: CompactWarningIcon(
            message: '좌석 추이를 불러오지 못했어요. 눌러서 다시 시도해요.',
            semanticLabel: '좌석 추이를 불러오지 못했어요. 다시 시도',
            onRetry: _retry,
          ),
        ),
        cards,
      ],
    );
  }

  Widget _card(BuildContext context, Seat room) {
    final raw = _history?[room.name];
    final data = raw is Map ? Map<String, dynamic>.from(raw) : null;
    final forecast = data == null || _isStale(data)
        ? null
        : data['forecast'] as Map?;
    return SeatCard(
      seat: room,
      noteLoading: _history == null && !_failed,
      alert:
          forecast != null &&
          (forecast['full'] as bool || forecast['fullAt'] != null),
      note: _history == null
          ? null
          : forecast != null
          ? _cardForecastLabel(room, forecast)
          : data == null || _isStale(data)
          ? null
          : _usualLabel(data['usual']),
      onDetail: data == null
          ? null
          : () => _showHistory(context, widget.location, room, data),
    );
  }
}

bool _isStale(Map<String, dynamic> data) =>
    DateTime.now().toUtc().difference(
      DateTime.parse(data['observedAt'] as String),
    ) >
    _maxGap;

String _forecastLabel(Map forecast) {
  final fullAt = forecast['fullAt'] as String?;
  final relieveAt = forecast['relieveAt'] as String?;
  if (forecast['full'] as bool) {
    return relieveAt == null
        ? '당분간 붐벼요'
        : '${_roughTime(relieveAt)} 자리가 날 수 있어요';
  }
  return fullAt == null ? '당분간 자리가 있어요' : '${_roughTime(fullAt)} 붐빌 수 있어요';
}

// `여유` 배지가 붙은 카드는 같은 말 대신 상세로 가는 이름을 보여준다.
String _cardForecastLabel(Seat room, Map forecast) =>
    seatStatusLabel(room) == '여유' &&
        !(forecast['full'] as bool) &&
        forecast['fullAt'] == null
    ? '시간대별 추이'
    : _forecastLabel(forecast);

String? _usualLabel(Object? level) => switch (level) {
  'busy' => '평소보다 붐빔',
  'quiet' => '평소보다 여유',
  'similar' => '평소와 비슷',
  _ => null,
};

DateTime _kst(String value) =>
    DateTime.parse(value).toUtc().add(const Duration(hours: 9));

// 예측 시각은 30분 단위로 맞출 만큼 정확하지 않아 시까지만 말한다.
String _roughTime(String value) => '${_kst(value).hour}시 무렵';

// 그래프의 처음(09시)과 끝(24시) 슬롯. 서버의 chartStart, chartEnd와 같다.
const _chartStart = 18;
const _chartEnd = 48;

/// 30분 단위 슬롯과 사용률(%).
List<(int, int)> _points(Object? raw) => [
  for (final point in raw as List? ?? const [])
    ((point as List)[0] as int, point[1] as int),
];

int _slot(String value) {
  final time = _kst(value);
  return time.hour * 2 + time.minute ~/ 30;
}

String _slotClock(int slot) =>
    '${(slot ~/ 2).toString().padLeft(2, '0')}:${slot.isOdd ? '30' : '00'}';

_ChartPainter _chartPainter(
  BuildContext context,
  Seat seat, {
  required List<(int, int)> today,
  required Map? forecast,
  required List<(int, int)> average,
  required TextStyle labelStyle,
  int? selectedSlot,
}) {
  final theme = Theme.of(context);
  final palette = theme.extension<HongikPalette>() ?? HongikPalette.light;
  // 상태 색과 구분되도록 그래프의 사용률은 주요 색상으로 그린다.
  final color = theme.colorScheme.primary;
  final predicted = _points(forecast?['points']);
  final full = forecast?['full'] as bool? ?? false;
  final fullAt = forecast?['fullAt'] as String?;
  final relieveAt = forecast?['relieveAt'] as String?;
  // 붐빌 것으로 예상하는 구간
  (int, int)? crowded;
  if (predicted.isNotEmpty && (full || fullAt != null)) {
    final start = full ? predicted.first.$1 : _slot(fullAt!);
    final end = relieveAt == null ? predicted.last.$1 : _slot(relieveAt);
    if (start < _chartEnd && end > start) {
      crowded = (start, end > _chartEnd ? _chartEnd : end);
    }
  }
  return _ChartPainter(
    today: today,
    predicted: predicted,
    average: average,
    color: color,
    // 구간 이음매가 겹쳐 보이지 않게 불투명 색을 쓴다.
    usualColor: Color.alphaBlend(
      palette.textSecondary.withValues(alpha: 0.45),
      palette.cardSurface,
    ),
    gridColor: palette.cardOutline,
    fullColor: palette.seatCrowded,
    surfaceColor: palette.cardSurface,
    crowded: crowded,
    endsCrowded: relieveAt == null,
    labelStyle: labelStyle,
    textScaler: MediaQuery.textScalerOf(context),
    selectedSlot: selectedSlot,
  );
}

void _showHistory(
  BuildContext context,
  SeatLocation location,
  Seat seat,
  Map<String, dynamic> data,
) {
  final media = MediaQuery.of(context);
  final isSheet = media.size.width < 600;
  final content = _SeatHistoryDetail(
    location: location,
    seat: seat,
    data: data,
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
    required this.data,
    required this.sheetPresentation,
  });
  final SeatLocation location;
  final Seat seat;
  final Map<String, dynamic> data;
  final bool sheetPresentation;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = theme.extension<HongikPalette>() ?? HongikPalette.light;
    final meta = theme.textTheme.bodySmall?.copyWith(
      color: palette.textSecondary,
    );
    final stale = _isStale(data);
    final forecast = stale ? null : data['forecast'] as Map?;
    final level = stale ? null : data['usual'];
    final usual = _usualLabel(level);
    final observed = _kst(data['observedAt'] as String);
    final date = stale ? '${observed.month}월 ${observed.day}일 ' : '';
    final stamp =
        '$date${observed.hour.toString().padLeft(2, '0')}:'
        '${observed.minute.toString().padLeft(2, '0')} 기준'
        '${stale ? ' · 이전 정보' : ''}';

    final String headline;
    if (forecast != null &&
        !(forecast['full'] as bool) &&
        forecast['fullAt'] != null &&
        forecast['relieveAt'] != null) {
      final full = _roughTime(forecast['fullAt'] as String);
      final relieve = _roughTime(forecast['relieveAt'] as String);
      headline = full == relieve
          ? '$full 잠깐 붐빌 수 있어요'
          : '$full 붐비고\n$relieve 풀릴 수 있어요';
    } else {
      headline = forecast != null
          ? _forecastLabel(forecast)
          : '지금 ${seat.availableSeats}석 남았어요';
    }
    final today = _points(data['today']);
    final average = _points(data['average']);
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
                      label: usual,
                      color: level == 'busy'
                          ? palette.seatCrowded
                          : palette.textSecondary,
                      icon: switch (level) {
                        'busy' => Icons.trending_up_rounded,
                        'quiet' => Icons.trending_down_rounded,
                        _ => Icons.trending_flat_rounded,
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
                _chart(context, today, forecast, average, meta),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _stats(
    BuildContext context,
    Map forecast,
    TextStyle? meta,
    Color dividerColor,
  ) {
    final theme = Theme.of(context);
    final values = [
      ('지금', seat.availableSeats),
      ('30분 뒤', forecast['seats30'] as int),
      ('1시간 뒤', forecast['seats60'] as int),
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

  Widget _chart(
    BuildContext context,
    List<(int, int)> today,
    Map? forecast,
    List<(int, int)> average,
    TextStyle? meta,
  ) {
    if (today.isEmpty && average.isEmpty) {
      return Text('표시할 기록이 충분하지 않아요.', style: meta);
    }
    return _SeatHistoryChart(
      seat: seat,
      today: today,
      forecast: forecast,
      average: average,
      meta: meta!,
    );
  }
}

class _SeatHistoryChart extends StatefulWidget {
  const _SeatHistoryChart({
    required this.seat,
    required this.today,
    required this.forecast,
    required this.average,
    required this.meta,
  });
  final Seat seat;
  final List<(int, int)> today;
  final Map? forecast;
  final List<(int, int)> average;
  final TextStyle meta;

  @override
  State<_SeatHistoryChart> createState() => _SeatHistoryChartState();
}

class _SeatHistoryChartState extends State<_SeatHistoryChart> {
  static const _inset = 6.0;
  int? _activeSlot;
  bool _fromHover = false;

  late final List<int> _availableSlots = ({
    for (final p in widget.today)
      if (p.$1 >= _chartStart && p.$1 <= _chartEnd) p.$1,
    for (final p in _points(widget.forecast?['points']))
      if (p.$1 >= _chartStart && p.$1 <= _chartEnd) p.$1,
    for (final p in widget.average)
      if (p.$1 >= _chartStart && p.$1 <= _chartEnd) p.$1,
  }).toList()..sort();

  int? _nearestSlot(double dx, double width) {
    if (_availableSlots.isEmpty || width <= _inset * 2) return null;
    final ratio = ((dx - _inset) / (width - _inset * 2)).clamp(0.0, 1.0);
    final target = _chartStart + ratio * (_chartEnd - _chartStart);
    var best = _availableSlots.first;
    var bestDist = (best - target).abs();
    for (final slot in _availableSlots.skip(1)) {
      final dist = (slot - target).abs();
      if (dist < bestDist) {
        best = slot;
        bestDist = dist;
      }
    }
    return best;
  }

  void _setSlot(int? slot, {required bool fromHover}) {
    if (_activeSlot == slot && _fromHover == fromHover) return;
    setState(() {
      _activeSlot = slot;
      _fromHover = fromHover;
    });
  }

  void _onHover(double dx, double width) =>
      _setSlot(_nearestSlot(dx, width), fromHover: true);

  void _onExit() {
    if (_fromHover && _activeSlot != null) {
      setState(() {
        _activeSlot = null;
        _fromHover = false;
      });
    }
  }

  void _onTap(double dx, double width) {
    final slot = _nearestSlot(dx, width);
    if (slot == _activeSlot && !_fromHover) {
      _setSlot(null, fromHover: false);
    } else {
      _setSlot(slot, fromHover: false);
    }
  }

  void _onScrub(double dx, double width) =>
      _setSlot(_nearestSlot(dx, width), fromHover: false);

  Widget _tooltip(
    BuildContext context, {
    required int slot,
    required double chartWidth,
    required _ChartPainter painter,
  }) {
    final theme = Theme.of(context);
    final palette = theme.extension<HongikPalette>() ?? HongikPalette.light;
    final todayPoint = widget.today.where((p) => p.$1 == slot).firstOrNull;
    final predictedPoint = todayPoint == null
        ? painter.predicted.where((p) => p.$1 == slot).firstOrNull
        : null;
    final averagePoint = widget.average.where((p) => p.$1 == slot).firstOrNull;
    final entries = [
      if (todayPoint != null) ('오늘', todayPoint.$2, painter.color, false),
      if (predictedPoint != null)
        ('예상', predictedPoint.$2, painter.color, true),
      if (averagePoint != null)
        ('평소', averagePoint.$2, painter.usualColor, false),
    ];
    if (entries.isEmpty) return const SizedBox.shrink();

    final x =
        _inset +
        (chartWidth - _inset * 2) *
            (slot - _chartStart) /
            (_chartEnd - _chartStart);
    return Positioned.fill(
      child: IgnorePointer(
        child: CustomSingleChildLayout(
          delegate: _ChartTooltipLayoutDelegate(anchorX: x),
          child: Semantics(
            liveRegion: true,
            container: true,
            child: AppContentFade(
              changeKey: true,
              animateInitially: true,
              duration: const Duration(milliseconds: 140),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: palette.cardSurface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: palette.cardOutline),
                  boxShadow: [
                    BoxShadow(
                      color: palette.cardShadow,
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _slotClock(slot),
                        style: widget.meta.copyWith(
                          color: theme.colorScheme.onSurface,
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 2),
                      for (final (label, value, color, dashed) in entries)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 10,
                              height: 2.5,
                              child: CustomPaint(
                                painter: _LinePainter(color, dashed),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(label, style: widget.meta),
                            const SizedBox(width: 6),
                            Text(
                              '$value%',
                              style: widget.meta.copyWith(
                                color: theme.colorScheme.onSurface,
                                fontWeight: FontWeight.w600,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final painter = _chartPainter(
      context,
      widget.seat,
      today: widget.today,
      forecast: widget.forecast,
      average: widget.average,
      labelStyle: widget.meta,
      selectedSlot: _activeSlot,
    );
    Widget legend(String label, Color color, {bool dashed = false}) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 16,
          height: 3,
          child: CustomPaint(painter: _LinePainter(color, dashed)),
        ),
        const SizedBox(width: 6),
        Text(label, style: widget.meta),
      ],
    );
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final slot = _activeSlot;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          label:
              '09시부터 24시까지의 사용률 그래프'
              '${widget.today.isEmpty ? '' : ', 마지막 수집 ${widget.today.last.$2}%'}',
          child: SizedBox(
            height: 150 + 40 * (scale - 1),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                return MouseRegion(
                  onHover: (event) => _onHover(event.localPosition.dx, width),
                  onExit: (_) => _onExit(),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (details) =>
                        _onTap(details.localPosition.dx, width),
                    onHorizontalDragStart: (details) =>
                        _onScrub(details.localPosition.dx, width),
                    onHorizontalDragUpdate: (details) =>
                        _onScrub(details.localPosition.dx, width),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(child: CustomPaint(painter: painter)),
                        if (slot != null)
                          _tooltip(
                            context,
                            slot: slot,
                            chartWidth: width,
                            painter: painter,
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 16,
          children: [
            if (widget.today.isNotEmpty) legend('오늘', painter.color),
            if (painter.predicted.isNotEmpty)
              legend('예상', painter.color, dashed: true),
            if (widget.average.isNotEmpty) legend('평소', painter.usualColor),
          ],
        ),
      ],
    );
  }
}

void _drawLine(
  Canvas canvas,
  Offset from,
  Offset to,
  Paint paint, {
  required bool dashed,
}) {
  if (!dashed) return canvas.drawLine(from, to, paint);
  final length = (to - from).distance;
  for (var start = 0.0; start < length; start += 8) {
    canvas.drawLine(
      Offset.lerp(from, to, start / length)!,
      Offset.lerp(from, to, (start + 4).clamp(0, length) / length)!,
      paint,
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.color, this.dashed);
  final Color color;
  final bool dashed;

  @override
  void paint(Canvas canvas, Size size) => _drawLine(
    canvas,
    Offset(0, size.height / 2),
    Offset(size.width, size.height / 2),
    Paint()
      ..color = color
      ..strokeWidth = size.height,
    dashed: dashed,
  );

  @override
  bool shouldRepaint(covariant _LinePainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.dashed != dashed;
}

/// 09~24시 사용률.
class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.today,
    required this.predicted,
    required this.average,
    required this.color,
    required this.usualColor,
    required this.gridColor,
    required this.fullColor,
    required this.surfaceColor,
    required this.crowded,
    required this.endsCrowded,
    required this.labelStyle,
    required this.textScaler,
    this.selectedSlot,
  });
  final List<(int, int)> today;
  final List<(int, int)> predicted;
  final List<(int, int)> average;
  final Color color;
  final Color usualColor;
  final Color gridColor;
  final Color fullColor;
  final Color surfaceColor;
  final (int, int)? crowded;
  final bool endsCrowded;
  final TextStyle labelStyle;
  final TextScaler textScaler;
  final int? selectedSlot;

  @override
  void paint(Canvas canvas, Size size) {
    TextPainter text(String value, [Color? color]) => TextPainter(
      text: TextSpan(
        text: value,
        style: color == null
            ? labelStyle
            : labelStyle.copyWith(color: color, fontWeight: FontWeight.w700),
      ),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
    )..layout();

    const inset = 6.0;
    const top = 4.0;
    final bottom = size.height - text('0').height - 6;
    // 가로축은 09시(18번 슬롯)부터 24시(48번 슬롯)까지다.
    double x(int slot) =>
        inset +
        (size.width - inset * 2) *
            (slot - _chartStart) /
            (_chartEnd - _chartStart);
    Offset offset((int, int) point) =>
        Offset(x(point.$1), bottom - (bottom - top) * point.$2 / 100);
    final fullY = bottom - (bottom - top) * 0.8;

    final zone = crowded;
    if (zone != null) {
      final rect = Rect.fromLTRB(x(zone.$1), top, x(zone.$2), bottom);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(6)),
        Paint()..color = fullColor.withValues(alpha: 0.08),
      );
      final label = text('붐빔', fullColor);
      if (label.width <= rect.width) {
        label.paint(
          canvas,
          Offset(rect.center.dx - label.width / 2, bottom - label.height - 4),
        );
      }
    }
    _drawLine(
      canvas,
      Offset(0, fullY),
      Offset(size.width, fullY),
      Paint()
        ..color = fullColor.withValues(alpha: 0.5)
        ..strokeWidth = 1,
      dashed: true,
    );
    final full = text('80%');
    full.paint(canvas, Offset(0, fullY - full.height - 2));
    canvas.drawLine(
      Offset(0, bottom),
      Offset(size.width, bottom),
      Paint()..color = gridColor,
    );

    void series(
      List<(int, int)> points,
      Color color,
      double width, {
      bool dashed = false,
      bool filled = false,
    }) {
      final paint = Paint()
        ..color = color
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round;
      for (var i = 1; i < points.length; i++) {
        // 수집이 누락된 구간은 잇지 않는다.
        if (points[i].$1 - points[i - 1].$1 > 1) continue;
        if (points[i - 1].$1 < _chartStart || points[i].$1 > _chartEnd) {
          continue;
        }
        final from = offset(points[i - 1]);
        final to = offset(points[i]);
        if (filled) {
          canvas.drawPath(
            Path()
              ..moveTo(from.dx, bottom)
              ..lineTo(from.dx, from.dy)
              ..lineTo(to.dx, to.dy)
              ..lineTo(to.dx, bottom)
              ..close(),
            Paint()
              ..color = color.withValues(alpha: 0.14)
              ..isAntiAlias = false,
          );
        }
        _drawLine(canvas, from, to, paint, dashed: dashed);
      }
    }

    series(average, usualColor, 1.5);
    series(today, color, 3, filled: true);
    series(predicted, color, 2.5, dashed: true);

    final now = predicted.firstOrNull ?? today.lastOrNull;
    if (now == null || now.$1 < _chartStart || now.$1 > _chartEnd) return;
    void dot((int, int) point, Color color, double radius) {
      canvas.drawCircle(offset(point), radius, Paint()..color = surfaceColor);
      canvas.drawCircle(
        offset(point),
        radius,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5,
      );
    }

    if (zone != null) {
      for (final slot in [zone.$1, if (!endsCrowded) zone.$2]) {
        final point = predicted.where((p) => p.$1 == slot).firstOrNull;
        if (point != null && slot != now.$1) dot(point, color, 3.5);
      }
    }
    dot(now, color, 5);

    final active = selectedSlot;
    if (active != null && active >= _chartStart && active <= _chartEnd) {
      final guideX = x(active);
      _drawLine(
        canvas,
        Offset(guideX, top),
        Offset(guideX, bottom),
        Paint()
          ..color = (labelStyle.color ?? gridColor).withValues(alpha: 0.45)
          ..strokeWidth = 1,
        dashed: true,
      );
      final avgPoint = average.where((p) => p.$1 == active).firstOrNull;
      if (avgPoint != null) dot(avgPoint, usualColor, 3.5);
      final todayPoint = today.where((p) => p.$1 == active).firstOrNull;
      if (todayPoint != null) {
        dot(todayPoint, color, 4.5);
      } else {
        final predictedPoint = predicted
            .where((p) => p.$1 == active)
            .firstOrNull;
        if (predictedPoint != null) dot(predictedPoint, color, 4.5);
      }
    }

    // 겹치는 시각 라벨은 뒤의 것을 생략한다.
    String clock(int slot) => '${slot ~/ 2}시';
    final taken = <Rect>[];
    for (final (slot, label) in [
      (now.$1, '지금'),
      if (zone != null && zone.$1 != now.$1) (zone.$1, clock(zone.$1)),
      if (zone != null && !endsCrowded) (zone.$2, clock(zone.$2)),
      (_chartStart, '9시'),
      (_chartEnd, '24시'),
      (30, '15시'),
    ]) {
      final painted = text(label);
      final left = (x(slot) - painted.width / 2).clamp(
        0.0,
        size.width - painted.width,
      );
      final rect = Rect.fromLTWH(left, bottom + 6, painted.width, 1);
      if (taken.any((other) => other.inflate(4).overlaps(rect))) continue;
      taken.add(rect);
      painted.paint(canvas, rect.topLeft);
    }
  }

  @override
  bool shouldRepaint(covariant _ChartPainter oldDelegate) =>
      selectedSlot != oldDelegate.selectedSlot ||
      color != oldDelegate.color ||
      usualColor != oldDelegate.usualColor ||
      gridColor != oldDelegate.gridColor ||
      fullColor != oldDelegate.fullColor ||
      surfaceColor != oldDelegate.surfaceColor ||
      crowded != oldDelegate.crowded ||
      endsCrowded != oldDelegate.endsCrowded ||
      labelStyle != oldDelegate.labelStyle ||
      textScaler != oldDelegate.textScaler ||
      !listEquals(today, oldDelegate.today) ||
      !listEquals(predicted, oldDelegate.predicted) ||
      !listEquals(average, oldDelegate.average);
}

class _ChartTooltipLayoutDelegate extends SingleChildLayoutDelegate {
  const _ChartTooltipLayoutDelegate({required this.anchorX});

  final double anchorX;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final preferredX = anchorX < size.width / 2
        ? anchorX + 10
        : anchorX - 10 - childSize.width;
    final maxX = math.max(0.0, size.width - childSize.width);
    return Offset(preferredX.clamp(0.0, maxX), 4);
  }

  @override
  bool shouldRelayout(covariant _ChartTooltipLayoutDelegate oldDelegate) =>
      oldDelegate.anchorX != anchorX;
}
