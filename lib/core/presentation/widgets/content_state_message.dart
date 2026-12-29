import 'package:material_ui/material_ui.dart';
import 'package:hongik_ingan/core/presentation/widgets/keep_words_text.dart';
import 'package:hongik_ingan/core/presentation/widgets/press_scale.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:hongik_ingan/core/theme/theme.dart';

enum ContentStateTone { neutral, error }

class ContentStateMessage extends StatelessWidget {
  const ContentStateMessage({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.actionIcon = Icons.refresh_rounded,
    this.onAction,
    this.tone = ContentStateTone.neutral,
  });

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final IconData actionIcon;
  final VoidCallback? onAction;
  final ContentStateTone tone;

  @override
  Widget build(BuildContext context) {
    final palette =
        Theme.of(context).extension<HongikPalette>() ?? HongikPalette.light;
    final accentColor = switch (tone) {
      ContentStateTone.neutral => palette.brandBlue,
      ContentStateTone.error => Theme.of(context).colorScheme.error,
    };

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 32),
        child: Semantics(
          label: message == null ? title : '$title. $message',
          liveRegion: true,
          container: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // The label above already reads the title and message.
              ExcludeSemantics(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 42, color: accentColor),
                    const SizedBox(height: 14),
                    KeepWordsText(
                      title,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    if (message case final message?) ...[
                      const SizedBox(height: 8),
                      KeepWordsText(
                        message,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: palette.textSecondary,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 18),
                PressScale(
                  child: FilledButton.icon(
                    onPressed: onAction,
                    icon: Icon(actionIcon),
                    label: Text(actionLabel!),
                    style: tone == ContentStateTone.error
                        ? null
                        : tonalButtonStyle(context),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Horizontal state message for compact service details.
class CompactContentStateMessage extends StatelessWidget {
  const CompactContentStateMessage({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.tone = ContentStateTone.neutral,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String? message;
  final ContentStateTone tone;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final palette =
        Theme.of(context).extension<HongikPalette>() ?? HongikPalette.light;
    final button = actionLabel == null
        ? null
        : PressScale(
            child: FilledButton(
              onPressed: onAction,
              style:
                  (tone == ContentStateTone.error
                          ? const ButtonStyle()
                          : tonalButtonStyle(context))
                      .copyWith(
                        minimumSize: const WidgetStatePropertyAll(Size(96, 44)),
                      ),
              child: Text(actionLabel!),
            ),
          );
    // Beside large text the button would leave no room for the message.
    final stacked =
        button != null && MediaQuery.textScalerOf(context).scale(14) > 19;
    final content = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        ExcludeSemantics(
          child: Icon(
            icon,
            size: 22,
            color: tone == ContentStateTone.error
                ? Theme.of(context).colorScheme.error
                : palette.brandBlue,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Semantics(
            label: message == null ? title : '$title. $message',
            liveRegion: true,
            container: true,
            excludeSemantics: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                KeepWordsText(
                  title,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                if (message case final message?) ...[
                  const SizedBox(height: 3),
                  KeepWordsText(
                    message,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: palette.textSecondary),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (button != null && !stacked) ...[const SizedBox(width: 12), button],
      ],
    );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.cardSurfaceMuted,
        borderRadius: BorderRadius.circular(14),
      ),
      child: stacked
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [content, const SizedBox(height: 12), button],
            )
          : content,
    );
  }
}
