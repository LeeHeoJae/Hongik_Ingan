import 'package:material_ui/material_ui.dart';
import 'package:hongik_ingan/core/theme/color.dart';

Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    animationStyle: MediaQuery.disableAnimationsOf(context)
        ? AnimationStyle.noAnimation
        : null,
    builder: (_) => _AppDialogPlacement(child: Builder(builder: builder)),
  );
}

/// Phones keep dialogs low, so their buttons stay within a thumb's reach.
class _AppDialogPlacement extends StatelessWidget {
  const _AppDialogPlacement({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.sizeOf(context).width >= 600) return child;
    final theme = Theme.of(context);
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Theme(
      data: theme.copyWith(
        dialogTheme: theme.dialogTheme.copyWith(
          alignment: Alignment.bottomCenter,
          insetPadding: EdgeInsets.fromLTRB(16, 24, 16, keyboardOpen ? 12 : 56),
        ),
      ),
      child: child,
    );
  }
}

/// Shared frame for notices and confirmations.
class AppDialog extends StatelessWidget {
  const AppDialog({
    super.key,
    this.leading,
    required this.title,
    required this.content,
    required this.action,
    this.secondaryAction,
    this.equalActions = false,
  });

  final Widget? leading;
  final Widget title;
  final Widget content;
  final Widget action;
  final Widget? secondaryAction;

  /// For a secondary label too long for the narrower button.
  final bool equalActions;

  @override
  Widget build(BuildContext context) {
    final dialogTheme = Theme.of(context).dialogTheme;
    final heading = DefaultTextStyle(
      style: dialogTheme.titleTextStyle!,
      child: Semantics(namesRoute: true, container: true, child: title),
    );
    // AlertDialog measures intrinsic widths, which the selector cannot give.
    return Dialog(
      constraints: const BoxConstraints(minWidth: 280, maxWidth: 400),
      child: Semantics(
        scopesRoute: true,
        explicitChildNodes: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (leading == null)
                      heading
                    else
                      Row(
                        children: [
                          leading!,
                          const SizedBox(width: 12),
                          Expanded(child: heading),
                        ],
                      ),
                    const SizedBox(height: 12),
                    DefaultTextStyle(
                      style: dialogTheme.contentTextStyle!,
                      child: content,
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: AppDialogActions(
                action: action,
                secondary: secondaryAction,
                equalWidths: equalActions,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Full-width dialog buttons, with the main action wider and on the right.
class AppDialogActions extends StatelessWidget {
  const AppDialogActions({
    super.key,
    required this.action,
    this.secondary,
    this.equalWidths = false,
  });

  final Widget action;
  final Widget? secondary;
  final bool equalWidths;

  @override
  Widget build(BuildContext context) {
    if (secondary == null) {
      return SizedBox(width: double.infinity, child: action);
    }
    final stacked =
        MediaQuery.sizeOf(context).width < 360 ||
        MediaQuery.textScalerOf(context).scale(17) > 22;
    if (stacked) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [action, const SizedBox(height: 10), secondary!],
      );
    }
    return Row(
      children: [
        Expanded(flex: 10, child: secondary!),
        const SizedBox(width: 10),
        Expanded(flex: equalWidths ? 10 : 16, child: action),
      ],
    );
  }
}

class AppDialogIcon extends StatelessWidget {
  const AppDialogIcon(this.icon, {super.key});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: colorScheme.primary.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, size: 20, color: colorScheme.primary),
    );
  }
}

class AppDialogInfoRow extends StatelessWidget {
  const AppDialogInfoRow({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final palette =
        Theme.of(context).extension<HongikPalette>() ?? HongikPalette.light;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppDialogIcon(icon),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text(
                description,
                style: TextStyle(color: palette.textSecondary, height: 1.45),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
