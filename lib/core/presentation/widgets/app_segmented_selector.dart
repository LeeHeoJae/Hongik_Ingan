import 'package:material_ui/material_ui.dart';
import 'package:hongik_ingan/core/presentation/app_motion.dart';
import 'package:hongik_ingan/core/theme/color.dart';

class AppSegmentedSelector<T> extends StatelessWidget {
  const AppSegmentedSelector({
    super.key,
    required this.items,
    required this.selectedItem,
    required this.labelOf,
    required this.onSelected,
    this.height = 43,
    this.fontSize = 14,
  }) : assert(items.length > 0);

  final List<T> items;
  final T selectedItem;
  final String Function(T item) labelOf;
  final ValueChanged<T> onSelected;
  final double height;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = colorScheme.brightness == Brightness.dark;
    final palette =
        Theme.of(context).extension<HongikPalette>() ?? HongikPalette.light;
    // White on a gray track: filled blue is kept for the screen's main action.
    final selectionColor = isDark
        ? const Color(0xFF3D424C)
        : palette.cardSurface;
    final foreground = isDark ? const Color(0xFFD9E9FB) : colorScheme.primary;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: palette.cardSurfaceMuted,
        borderRadius: BorderRadius.circular(12),
      ),
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(
          end: items
              .indexOf(selectedItem)
              .clamp(0, items.length - 1)
              .toDouble(),
        ),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : AppMotion.contentDuration,
        curve: Curves.easeOutCubic,
        builder: (context, position, child) {
          Widget label(T item, Color color, String layer) {
            final style = TextStyle(
              color: color,
              fontSize: fontSize,
              fontWeight: layer == 'selected'
                  ? FontWeight.w700
                  : FontWeight.w600,
            );
            return Container(
              constraints: BoxConstraints(minHeight: height < 44 ? 44 : height),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              child: layer == 'selected'
                  ? RichText(
                      key: ValueKey(
                        'segmented-selected-${items.indexOf(item)}',
                      ),
                      textScaler: MediaQuery.textScalerOf(context),
                      textAlign: TextAlign.center,
                      text: TextSpan(
                        text: labelOf(item),
                        style: DefaultTextStyle.of(context).style.merge(style),
                      ),
                    )
                  : ExcludeSemantics(
                      child: Text(
                        labelOf(item),
                        key: ValueKey(
                          'segmented-$layer-${items.indexOf(item)}',
                        ),
                        textAlign: TextAlign.center,
                        style: style,
                      ),
                    ),
            );
          }

          return LayoutBuilder(
            builder: (context, constraints) {
              final slotWidth = constraints.maxWidth / items.length;
              final visualPosition =
                  Directionality.of(context) == TextDirection.rtl
                  ? items.length - 1 - position
                  : position;
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: slotWidth * visualPosition,
                    top: 4,
                    bottom: 4,
                    width: slotWidth,
                    child: DecoratedBox(
                      key: const ValueKey('app-segmented-selection'),
                      decoration: BoxDecoration(
                        color: selectionColor,
                        borderRadius: BorderRadius.circular(9),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.16),
                            blurRadius: 3,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      for (final item in items)
                        Expanded(
                          child: Semantics(
                            button: true,
                            selected: item == selectedItem,
                            label: labelOf(item),
                            child: InkWell(
                              enableFeedback: false,
                              onTap: () {
                                onSelected(item);
                              },
                              borderRadius: BorderRadius.circular(8),
                              child: label(
                                item,
                                _legibleForeground(
                                  palette.cardSurfaceMuted,
                                  palette.textSecondary,
                                ),
                                'base',
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  // Two clipped text layers keep glyphs readable on both sides
                  // of the moving, opaque selection surface.
                  Positioned.fill(
                    child: IgnorePointer(
                      child: ExcludeSemantics(
                        child: ClipRect(
                          clipper: _SelectionClipper(
                            slotWidth * visualPosition,
                            slotWidth,
                          ),
                          child: Row(
                            children: [
                              for (final item in items)
                                Expanded(
                                  child: label(item, foreground, 'selected'),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _SelectionClipper extends CustomClipper<Rect> {
  const _SelectionClipper(this.left, this.width);
  final double left;
  final double width;

  @override
  Rect getClip(Size size) => Rect.fromLTWH(left, 4, width, size.height - 8);

  @override
  bool shouldReclip(_SelectionClipper oldClipper) =>
      left != oldClipper.left || width != oldClipper.width;
}

Color _legibleForeground(Color background, Color preferred) {
  double contrast(Color foreground) {
    final first = foreground.computeLuminance();
    final second = background.computeLuminance();
    return first > second
        ? (first + 0.05) / (second + 0.05)
        : (second + 0.05) / (first + 0.05);
  }

  if (contrast(preferred) >= 4.5) return preferred;
  // The neutral palette keeps intermediate fills readable in either theme.
  return contrast(AppColor.hkBlack) > contrast(AppColor.hkWhite)
      ? AppColor.hkBlack
      : AppColor.hkWhite;
}
