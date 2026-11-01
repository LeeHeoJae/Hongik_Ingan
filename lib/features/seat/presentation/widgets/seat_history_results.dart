import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:hongik_ingan/features/seat/domain/seat.dart';
import 'package:hongik_ingan/features/seat/presentation/widgets/seat_status_cards.dart';

class SeatHistoryResults extends StatefulWidget {
  const SeatHistoryResults({
    super.key,
    required this.location,
    required this.rooms,
    required this.updatedAt,
    required this.roomWidth,
    this.fetchHistory,
  });
  final SeatLocation location;
  final List<Seat> rooms;
  final DateTime updatedAt;
  final double roomWidth;
  final Future<Map<String, dynamic>> Function(SeatLocation)? fetchHistory;

  @override
  State<SeatHistoryResults> createState() => _SeatHistoryResultsState();
}

class _SeatHistoryResultsState extends State<SeatHistoryResults> {
  late Future<Map<String, dynamic>> _history;
  late DateTime _requestedAt;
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
    _load();
  }

  void _load() {
    _requestedAt = DateTime.now();
    _history =
        widget.fetchHistory?.call(widget.location) ??
        _dio
            .get<Map<String, dynamic>>(
              '/api/seat-history',
              queryParameters: {'location': widget.location.name},
            )
            .then(
              (response) =>
                  Map<String, dynamic>.from(response.data!['rooms'] as Map),
            );
  }

  @override
  void didUpdateWidget(covariant SeatHistoryResults oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.location != oldWidget.location ||
        (widget.updatedAt != oldWidget.updatedAt &&
            DateTime.now().difference(_requestedAt) >=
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
    return FutureBuilder<Map<String, dynamic>>(
      future: _history,
      builder: (context, snapshot) {
        final history =
            snapshot.connectionState == ConnectionState.done &&
                !snapshot.hasError
            ? snapshot.data
            : null;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (snapshot.hasError)
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text('좌석 추이를 불러오지 못했어요.'),
                  TextButton(
                    onPressed: () => setState(_load),
                    child: const Text('다시 시도'),
                  ),
                ],
              ),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final room in widget.rooms)
                  SizedBox(
                    width: widget.roomWidth,
                    child: Builder(
                      builder: (context) {
                        final raw = history?[room.name];
                        final data = raw is Map
                            ? Map<String, dynamic>.from(raw)
                            : null;
                        final delta = data?['delta'] as int?;
                        final observedAt = data?['observedAt'] as String?;
                        final stale =
                            observedAt != null &&
                            DateTime.now().toUtc().difference(
                                  DateTime.parse(observedAt).toUtc(),
                                ) >
                                const Duration(minutes: 10);
                        final change = delta == null
                            ? (stale ? '최근 수집 기록 없음' : '30분 전 기록 없음')
                            : delta == 0
                            ? '30분 전과 빈자리 수 같음'
                            : '30분 전보다 빈자리 ${delta.abs()}석 ${delta > 0 ? '증가' : '감소'}';
                        return SeatCard(
                          seat: room,
                          changeLabel: history == null
                              ? null
                              : delta != null && observedAt != null
                              ? '$change · ${_time(observedAt)} 기준'
                              : change,
                          onHistory: data == null
                              ? null
                              : () => _showHistory(
                                  context,
                                  widget.location,
                                  room.name,
                                  data,
                                ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

void _showHistory(
  BuildContext context,
  SeatLocation location,
  String roomName,
  Map<String, dynamic> data,
) {
  final content = _SeatHistoryDetail(
    location: location,
    roomName: roomName,
    data: data,
  );
  if (MediaQuery.sizeOf(context).width < 600) {
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (context) =>
            FractionallySizedBox(heightFactor: .85, child: content),
      ),
    );
  } else {
    unawaited(
      showDialog<void>(
        context: context,
        builder: (context) =>
            Dialog(child: SizedBox(width: 560, height: 620, child: content)),
      ),
    );
  }
}

class _SeatHistoryDetail extends StatelessWidget {
  const _SeatHistoryDetail({
    required this.location,
    required this.roomName,
    required this.data,
  });
  final SeatLocation location;
  final String roomName;
  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final observed = DateTime.parse(
      data['observedAt'] as String,
    ).toUtc().add(const Duration(hours: 9));
    final stamp =
        '${observed.month}/${observed.day} ${observed.hour.toString().padLeft(2, '0')}:${observed.minute.toString().padLeft(2, '0')}';
    final stale =
        DateTime.now().toUtc().difference(
          DateTime.parse(data['observedAt'] as String),
        ) >
        const Duration(minutes: 10);
    final recent = (data['recent'] as List).cast<Map<String, dynamic>>();
    final hours = (data['hours'] as List).cast<Map<String, dynamic>>();
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${location.label} · $roomName',
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  tooltip: '닫기',
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            Text(
              '$stamp 수집${stale ? ' · 이전 정보' : ''}',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('최근 30분 빈자리', style: theme.textTheme.titleMedium),
                    const SizedBox(height: 8),
                    if (recent.length < 2)
                      const Text('표시할 기록이 충분하지 않아요.')
                    else ...[
                      SizedBox(
                        height: 100,
                        child: ExcludeSemantics(
                          child: CustomPaint(
                            painter: _RecentPainter(
                              recent,
                              theme.colorScheme.primary,
                              theme.colorScheme.outlineVariant,
                            ),
                            child: const SizedBox.expand(),
                          ),
                        ),
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('30분 전', style: theme.textTheme.bodySmall),
                          Text('수집 기준', style: theme.textTheme.bodySmall),
                        ],
                      ),
                      for (final point in recent)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Text(
                            '${_time(point['at'] as String)}  ·  ${point['available']}석 남음',
                            style: theme.textTheme.bodyMedium,
                          ),
                        ),
                    ],
                    const SizedBox(height: 20),
                    Text('오늘 시간별 평균 사용률', style: theme.textTheme.titleMedium),
                    Text(
                      '한국 시간 · 한 시간에 9회 이상 수집한 구간',
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 8),
                    for (final hour in hours.reversed) _HourRow(hour: hour),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecentPainter extends CustomPainter {
  _RecentPainter(this.points, this.color, this.axisColor);
  final List<Map<String, dynamic>> points;
  final Color color;
  final Color axisColor;

  @override
  void paint(Canvas canvas, Size size) {
    final axis = Paint()..color = axisColor;
    canvas.drawLine(
      Offset(0, size.height),
      Offset(size.width, size.height),
      axis,
    );
    final line = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    final lastTime = DateTime.parse(points.last['at'] as String);
    final maxSeats = points
        .map((point) => point['total'] as int)
        .reduce((a, b) => a > b ? a : b);
    Offset? previous;
    DateTime? previousTime;
    int? previousTotal;
    for (final point in points) {
      final time = DateTime.parse(point['at'] as String);
      final x =
          size.width *
          (1 - lastTime.difference(time).inSeconds / 1800).clamp(0.0, 1.0);
      final y = size.height * (1 - (point['available'] as int) / maxSeats);
      final current = Offset(x, y);
      if (previous != null &&
          time.difference(previousTime!) <=
              const Duration(minutes: 7, seconds: 30) &&
          previousTotal == point['total']) {
        canvas.drawLine(previous, current, line);
      }
      canvas.drawCircle(current, 2, Paint()..color = color);
      previous = current;
      previousTime = time;
      previousTotal = point['total'] as int;
    }
  }

  @override
  bool shouldRepaint(covariant _RecentPainter oldDelegate) =>
      oldDelegate.points != points ||
      oldDelegate.color != color ||
      oldDelegate.axisColor != axisColor;
}

String _time(String value) {
  final time = DateTime.parse(value).toUtc().add(const Duration(hours: 9));
  return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
}

class _HourRow extends StatelessWidget {
  const _HourRow({required this.hour});
  final Map<String, dynamic> hour;
  @override
  Widget build(BuildContext context) {
    final rate = hour['rate'] as int?;
    final partial = hour['partial'] as bool;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text('${hour['hour']}시'),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  rate == null ? '자료 부족' : '$rate%${partial ? ' · 집계 중' : ''}',
                  textAlign: TextAlign.end,
                ),
              ),
            ],
          ),
          if (rate != null) ...[
            const SizedBox(height: 4),
            LinearProgressIndicator(value: rate / 100, minHeight: 8),
          ],
        ],
      ),
    );
  }
}
