part of 'home_service_workspace.dart';

class HomeServiceSummaryData {
  const HomeServiceSummaryData({
    required this.status,
    this.eyebrow,
    this.brief,
    this.secondary,
    this.schedule,
    this.warning,
    this.compactWarning,
    this.attentionKey,
    this.availableSeats,
    this.hasMenuChoices = false,
    this.leadingMenuIndex,
    this.facts = const [],
  });

  final String status;
  final String? eyebrow;

  /// Text for the one-line card, when [status] alone would say too little.
  final String? brief;
  final String? secondary;

  /// Laid out line by line in place of [secondary], which still reads it out.
  final ClassSchedule? schedule;
  final String? warning;
  final String? compactWarning;
  final String? attentionKey;
  final int? availableSeats;
  final bool hasMenuChoices;
  final int? leadingMenuIndex;
  final List<({String label, String value})> facts;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HomeServiceSummaryData &&
          status == other.status &&
          eyebrow == other.eyebrow &&
          brief == other.brief &&
          secondary == other.secondary &&
          schedule == other.schedule &&
          warning == other.warning &&
          compactWarning == other.compactWarning &&
          attentionKey == other.attentionKey &&
          availableSeats == other.availableSeats &&
          hasMenuChoices == other.hasMenuChoices &&
          leadingMenuIndex == other.leadingMenuIndex &&
          listEquals(facts, other.facts);

  @override
  int get hashCode => Object.hash(
    status,
    eyebrow,
    brief,
    secondary,
    schedule,
    warning,
    compactWarning,
    attentionKey,
    availableSeats,
    hasMenuChoices,
    leadingMenuIndex,
    Object.hashAll(facts),
  );
}

/// Keeps each dish on one line when it can, and turns the dishes that do not
/// fit into the "외 N개" count instead of cutting one in the middle.
@visibleForTesting
String fitMenuLine(
  String line, {
  required int maxLines,
  required bool labelled,
  required int Function(String text) lineCount,
}) {
  final dishes = line.split(' · ');
  final counted = RegExp(r'^외 (\d+)개$').firstMatch(dishes.last);
  final alreadyHidden = counted == null ? 0 : int.parse(counted.group(1)!);
  if (counted != null) dishes.removeLast();

  String pack(List<String> parts) {
    var text = parts.first;
    for (final (index, part) in parts.indexed.skip(1)) {
      final sameLine = '$text · $part';
      // A label always stays next to its first dish.
      final keep =
          (labelled && index == 1) || lineCount(sameLine) == lineCount(text);
      text = keep ? sameLine : '$text\n$part';
    }
    return text;
  }

  final fewest = labelled ? 2 : 1;
  for (var shown = dishes.length; ; shown--) {
    final hidden = dishes.length - shown + alreadyHidden;
    final text = pack([...dishes.take(shown), if (hidden > 0) '외 $hidden개']);
    if (shown <= fewest || lineCount(text) <= maxLines) return text;
  }
}

/// Auxiliary card: a full preview, or one line when the main card needs room.
class _SummaryContent extends StatelessWidget {
  const _SummaryContent({
    required this.service,
    required this.data,
    required this.compact,
    this.mini = false,
  });

  final HomeService service;
  final HomeServiceSummaryData data;
  final bool compact;
  final bool mini;

  // Below this only the count, or the first menu, fits.
  static const _roomRowsWidth = 150.0;

  static const _compactText = TextStyle(fontSize: 13, height: 1.4);

  /// Fixed for a text size and width, so new data never moves the main card.
  static double heightFor(
    TextScaler scaler,
    double width, {
    required bool mini,
    required bool hasWarning,
  }) {
    final title = scaler.scale(15) * 1.35;
    if (mini) {
      return (16 +
              title +
              scaler.scale(13) * 1.4 +
              (hasWarning ? scaler.scale(12) * 1.35 : 0))
          .ceilToDouble();
    }
    // Two menus of two lines, or a seat count above its two rooms.
    final menus = scaler.scale(13) * 1.4 * (width >= _roomRowsWidth ? 4 : 2.2);
    return (22 + title + 2 + scaler.scale(12) * 1.35 + 2 + menus)
        .ceilToDouble();
  }

  @override
  Widget build(BuildContext context) =>
      compact ? _buildCompact(context) : _buildLarge(context);

  Widget _buildCompact(BuildContext context) {
    final theme = Theme.of(context);
    final palette = theme.extension<HongikPalette>() ?? HongikPalette.light;
    return Padding(
      padding: EdgeInsets.fromLTRB(12, mini ? 8 : 10, 10, mini ? 8 : 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                data.attentionKey != null
                    ? Icons.check_circle_rounded
                    : service.icon,
                color: service.iconColor(theme),
                size: 20,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      service.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontSize: 15,
                        height: 1.35,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: palette.textSecondary,
                size: 20,
              ),
            ],
          ),
          if (mini) ...[
            _buildLine(context),
            if (data.warning != null) _buildWarning(context, compact: true),
          ] else ...[
            const SizedBox(height: 2),
            if (data.warning != null)
              _buildWarning(context, compact: true)
            else if (data.eyebrow != null)
              Text(
                data.eyebrow!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _eyebrowStyle(context, 12),
              ),
            const SizedBox(height: 2),
            Expanded(child: _buildCompactBody(context)),
          ],
        ],
      ),
    );
  }

  /// The whole card in one line, for when the main card needs the room.
  Widget _buildLine(BuildContext context) {
    final style = _bodyStyle(context);
    final seats = data.availableSeats;
    if (service == HomeService.menu) {
      return LayoutBuilder(
        builder: (context, constraints) => _buildMenuLine(
          context,
          data.status.split('\n').first,
          index: 0,
          width: constraints.maxWidth,
          maxLines: 1,
          style: style,
        ),
      );
    }
    return Text.rich(
      seats != null
          ? TextSpan(
              children: [
                if (MediaQuery.textScalerOf(context).scale(14) <= 19)
                  const TextSpan(text: 'T동 노트북 '),
                TextSpan(
                  text: '$seats',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const TextSpan(text: '석 남음'),
              ],
            )
          : TextSpan(text: data.brief ?? data.schedule?.when ?? data.status),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
  }

  Widget _buildCompactBody(BuildContext context) {
    final style = _bodyStyle(context);
    if (data.availableSeats != null) {
      return LayoutBuilder(
        builder: (context, constraints) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildSeatCount(context, 24),
            if (constraints.maxWidth >= _roomRowsWidth - 22)
              // Rooms are extra detail; larger text shows only what fits.
              Expanded(
                child: ClipRect(
                  child: OverflowBox(
                    alignment: Alignment.topLeft,
                    maxHeight: double.infinity,
                    child: Column(
                      children: [
                        for (final fact in data.facts)
                          _buildFact(context, fact, fontSize: 12.5),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    }
    if (service == HomeService.menu) {
      final lines = data.status.split('\n');
      return LayoutBuilder(
        builder: (context, constraints) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, line)
                in lines
                    .take(constraints.maxWidth >= _roomRowsWidth - 22 ? 2 : 1)
                    .indexed)
              Flexible(
                child: _buildMenuLine(
                  context,
                  line,
                  index: index,
                  width: constraints.maxWidth,
                  maxLines: lines.length > 1 ? 2 : 4,
                  style: style,
                ),
              ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          data.status,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: style?.copyWith(fontWeight: FontWeight.w600),
        ),
        if (data.secondary != null)
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                // Use every line the card has before cutting the text.
                final lineHeight =
                    MediaQuery.textScalerOf(context).scale(13) * 1.4;
                final maxLines = math.max(
                  1,
                  (constraints.maxHeight / lineHeight + 0.05).floor(),
                );
                return _buildSecondary(context, style, maxLines);
              },
            ),
          ),
      ],
    );
  }

  Widget _buildLarge(BuildContext context) {
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final palette = theme.extension<HongikPalette>() ?? HongikPalette.light;
    final menuStyle = textTheme.bodyMedium?.copyWith(height: 1.45);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              HomeServiceIcon(service: service),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  service.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: palette.textSecondary,
                size: 20,
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (data.eyebrow != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(data.eyebrow!, style: _eyebrowStyle(context, 14)),
            ),
          if (data.availableSeats != null)
            _buildSeatCount(context, 36)
          else if (service == HomeService.menu)
            for (final (index, line) in data.status.split('\n').indexed)
              Padding(
                padding: EdgeInsets.only(top: index == 0 ? 0 : 5),
                child: LayoutBuilder(
                  builder: (context, constraints) => _buildMenuLine(
                    context,
                    line,
                    index: index,
                    width: constraints.maxWidth,
                    maxLines: data.hasMenuChoices ? 2 : 4,
                    style: menuStyle,
                  ),
                ),
              )
          else
            Text(
              data.status,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          if (data.secondary != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: _buildSecondary(context, menuStyle, 3),
            ),
          if (data.warning != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: _buildWarning(context, compact: false),
            ),
          if (data.facts.isNotEmpty) ...[
            const SizedBox(height: 6),
            Divider(height: 1, color: palette.cardOutline),
            const SizedBox(height: 4),
            for (final fact in data.facts)
              _buildFact(context, fact, fontSize: 13),
          ],
        ],
      ),
    );
  }

  Widget _buildSecondary(BuildContext context, TextStyle? style, int maxLines) {
    final schedule = data.schedule;
    if (schedule != null) {
      return ClassScheduleText(schedule, style: style, maxLines: maxLines);
    }
    return Text(
      data.secondary!,
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      style: style?.copyWith(color: _secondaryColor(context)),
    );
  }

  /// Breaks lines between dishes, and counts the ones that do not fit.
  Widget _buildMenuLine(
    BuildContext context,
    String line, {
    required int index,
    required double width,
    required int maxLines,
    required TextStyle? style,
  }) {
    final fitted = fitMenuLine(
      line,
      maxLines: maxLines,
      labelled: data.hasMenuChoices || line.startsWith(RegExp('[A-Z]안 · ')),
      lineCount: (text) {
        final painter = TextPainter(
          text: TextSpan(
            text: text,
            style: DefaultTextStyle.of(context).style.merge(style),
          ),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          // The bold label is slightly wider than it is measured here.
        )..layout(maxWidth: math.max(0, width - 3));
        final lines = painter.computeLineMetrics().length;
        painter.dispose();
        return lines;
      },
    );
    return Text.rich(
      _menuSpan(fitted, index, Theme.of(context).colorScheme.primary),
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
  }

  Color _secondaryColor(BuildContext context) =>
      (Theme.of(context).extension<HongikPalette>() ?? HongikPalette.light)
          .textSecondary;

  TextStyle? _bodyStyle(BuildContext context) =>
      Theme.of(context).textTheme.bodySmall?.merge(_compactText);

  TextStyle? _eyebrowStyle(BuildContext context, double fontSize) {
    final theme = Theme.of(context);
    final ready = data.attentionKey != null;
    return theme.textTheme.bodySmall?.copyWith(
      fontSize: fontSize,
      height: 1.35,
      color: ready ? theme.colorScheme.primary : _secondaryColor(context),
      fontWeight: ready ? FontWeight.w700 : FontWeight.w500,
    );
  }

  TextSpan _menuSpan(String line, int index, Color highlight) {
    if (!data.hasMenuChoices || line.length < 2) return TextSpan(text: line);
    final leading = data.leadingMenuIndex == index;
    return TextSpan(
      children: [
        TextSpan(
          text: line.substring(0, 2),
          semanticsLabel: leading ? '${line.substring(0, 2)}, 투표 수 우세' : null,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: leading ? highlight : null,
          ),
        ),
        TextSpan(text: line.substring(2)),
      ],
    );
  }

  Widget _buildSeatCount(BuildContext context, double fontSize) {
    final theme = Theme.of(context);
    return Text.rich(
      TextSpan(
        style: theme.textTheme.bodyMedium?.copyWith(height: 1.15),
        children: [
          TextSpan(
            text: '${data.availableSeats}',
            style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w700),
          ),
          const TextSpan(text: '석 남음'),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  Widget _buildFact(
    BuildContext context,
    ({String label, String value}) fact, {
    required double fontSize,
  }) {
    final style = Theme.of(context).textTheme.bodySmall
        ?.copyWith(fontSize: fontSize, height: 1.75);
    return Row(
      children: [
        Expanded(
          child: Text(
            fact.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style?.copyWith(color: _secondaryColor(context)),
          ),
        ),
        const SizedBox(width: 4),
        Text(fact.value, style: style?.copyWith(fontWeight: FontWeight.w700)),
      ],
    );
  }

  Widget _buildWarning(BuildContext context, {required bool compact}) {
    final palette =
        Theme.of(context).extension<HongikPalette>() ?? HongikPalette.light;
    final text = compact ? data.compactWarning ?? data.warning! : data.warning!;
    final label = Text(
      text,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
        fontSize: 12,
        height: 1.35,
        color: palette.warning,
        fontWeight: FontWeight.w600,
      ),
    );
    return Tooltip(
      message: text == data.warning ? '' : data.warning!,
      child: Row(
        children: [
          Icon(Icons.warning_amber_rounded, size: 14, color: palette.warning),
          const SizedBox(width: 4),
          Expanded(
            child: compact
                ? FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: label,
                  )
                : label,
          ),
        ],
      ),
    );
  }
}
