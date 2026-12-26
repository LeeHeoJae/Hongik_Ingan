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
    // Two menus of two lines, or a seat count above its two rooms. Narrow cards
    // fit one line and a one-line footer below the eyebrow.
    final menus = scaler.scale(13) * 1.4 * (width >= _roomRowsWidth ? 4 : 2.35);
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
          ] else
            Expanded(child: _buildCompactBody(context)),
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
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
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
    final statusStyle = style?.copyWith(
      fontSize: 14,
      height: 1.35,
      fontWeight: FontWeight.w700,
    );
    final showEyebrow = data.warning == null && data.eyebrow != null;
    final eyebrow = showEyebrow
        ? Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Text(
              data.eyebrow!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _eyebrowStyle(context, 12),
            ),
          )
        : null;
    final scaler = MediaQuery.textScalerOf(context);
    // Use only the whole lines that fit under the eyebrow.
    int linesIn(double height, double lineHeight, int most) {
      final room = height - (showEyebrow ? scaler.scale(12) * 1.35 + 2 : 0);
      return (room / lineHeight + 0.05).floor().clamp(1, most);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final spacious = constraints.maxWidth >= _roomRowsWidth - 22;
        final Widget Function(double height) hero;
        Widget? footer;

        if (data.availableSeats != null) {
          hero = (_) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [?eyebrow, _buildSeatCount(context, 24)],
          );
          if (data.warning != null) {
            footer = _buildWarning(context, compact: true);
          } else if (spacious && data.facts.isNotEmpty) {
            footer = Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final fact in data.facts.take(2))
                  _buildFact(context, fact, fontSize: 12, lineHeight: 1.45),
              ],
            );
          }
        } else if (service == HomeService.menu) {
          final lines = data.status.split('\n');
          final visibleLines = lines.take(spacious ? 2 : 1).toList();
          final maxLinesPerItem = visibleLines.length > 1
              ? 2
              : (data.warning != null || data.secondary != null ? 2 : 4);
          final count = visibleLines.length;
          // A menu always names its meal; without one, the text is a notice.
          final isNotice = data.eyebrow == null;
          hero = (height) {
            final total = linesIn(
              height - (count - 1) * 2,
              isNotice ? scaler.scale(14) * 1.35 : scaler.scale(13) * 1.4,
              maxLinesPerItem * count,
            );
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ?eyebrow,
                for (final (index, line) in visibleLines.indexed)
                  Padding(
                    padding: EdgeInsets.only(top: index == 0 ? 0 : 2),
                    child: _buildMenuLine(
                      context,
                      line,
                      index: index,
                      width: constraints.maxWidth,
                      // An odd line goes to the first menu.
                      maxLines: math.max(
                        1,
                        (total + count - 1 - index) ~/ count,
                      ),
                      style: isNotice ? statusStyle : style,
                    ),
                  ),
              ],
            );
          };
          if (data.warning != null) {
            footer = _buildWarning(context, compact: true);
          } else if (data.secondary != null) {
            footer = _buildSecondary(context, style, spacious ? 2 : 1);
          }
        } else {
          final hasFooter = data.warning != null || data.secondary != null;
          hero = (height) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ?eyebrow,
              KeepWordsText(
                data.status,
                maxLines: linesIn(
                  height,
                  scaler.scale(14) * 1.35,
                  !spacious && hasFooter ? 1 : 2,
                ),
                overflow: TextOverflow.ellipsis,
                style: statusStyle,
              ),
            ],
          );
          if (data.warning != null) {
            footer = _buildWarning(context, compact: true);
          } else if (data.secondary != null) {
            footer = _buildSecondary(context, style, spacious ? 2 : 1);
          }
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) => Align(
                  alignment: Alignment.centerLeft,
                  child: hero(constraints.maxHeight),
                ),
              ),
            ),
            if (footer != null)
              _buildFooterDivider(context, footer, compact: true),
          ],
        );
      },
    );
  }

  Widget _buildLarge(BuildContext context) {
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final palette = theme.extension<HongikPalette>() ?? HongikPalette.light;
    final menuStyle = textTheme.bodyMedium?.copyWith(height: 1.45);
    final footerItems = <Widget>[
      if (data.secondary != null) _buildSecondary(context, menuStyle, 3),
      if (data.warning != null) _buildWarning(context, compact: false),
      for (final fact in data.facts) _buildFact(context, fact, fontSize: 13),
    ];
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
          const SizedBox(height: 12),
          if (data.eyebrow != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(data.eyebrow!, style: _eyebrowStyle(context, 14)),
            ),
          if (data.availableSeats != null)
            _buildSeatCount(context, 36)
          else if (service == HomeService.menu && data.eyebrow != null)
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
            KeepWordsText(
              data.status,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          if (footerItems.isNotEmpty)
            _buildFooterDivider(
              context,
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (index, item) in footerItems.indexed)
                    Padding(
                      padding: EdgeInsets.only(top: index == 0 ? 0 : 4),
                      child: item,
                    ),
                ],
              ),
              compact: false,
            ),
        ],
      ),
    );
  }

  Widget _buildFooterDivider(
    BuildContext context,
    Widget child, {
    required bool compact,
  }) {
    final palette =
        Theme.of(context).extension<HongikPalette>() ?? HongikPalette.light;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: compact ? 4 : 10),
        Divider(height: 1, color: palette.cardOutline),
        SizedBox(height: compact ? 4 : 8),
        child,
      ],
    );
  }

  Widget _buildSecondary(BuildContext context, TextStyle? style, int maxLines) {
    final schedule = data.schedule;
    if (schedule != null && maxLines > 1) {
      return ClassScheduleText(
        schedule,
        style: style,
        nameStyle: const TextStyle(fontWeight: FontWeight.w600),
        maxLines: maxLines,
      );
    }
    return KeepWordsText(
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
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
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
    double lineHeight = 1.75,
  }) {
    final style = Theme.of(context).textTheme.bodySmall
        ?.copyWith(fontSize: fontSize, height: lineHeight);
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
        Text(
          fact.value,
          style: style?.copyWith(
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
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
