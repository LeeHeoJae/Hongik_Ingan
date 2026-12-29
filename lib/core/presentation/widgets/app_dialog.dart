import 'package:material_ui/material_ui.dart';
import 'package:hongik_ingan/core/presentation/widgets/keep_words_text.dart';
import 'package:hongik_ingan/core/presentation/widgets/press_scale.dart';
import 'package:hongik_ingan/core/presentation/app_motion.dart';
import 'package:hongik_ingan/core/theme/color.dart';

DialogRoute<T> createAppDialogRoute<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  final navigator = Navigator.of(context, rootNavigator: true);
  return _AppDialogRoute<T>(
    context: context,
    builder: (_) => _AppDialogPlacement(child: Builder(builder: builder)),
    barrierDismissible: barrierDismissible,
    themes: InheritedTheme.capture(from: context, to: navigator.context),
  );
}

Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  FocusManager.instance.primaryFocus?.unfocus();
  return Navigator.of(context, rootNavigator: true).push(
    createAppDialogRoute<T>(
      context: context,
      builder: builder,
      barrierDismissible: barrierDismissible,
    ),
  );
}

Future<T?> showAppBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool? showDragHandle,
}) {
  FocusManager.instance.primaryFocus?.unfocus();
  final media = MediaQuery.of(context);
  return showModalBottomSheet<T>(
    context: context,
    sheetAnimationStyle: media.disableAnimations
        ? AnimationStyle.noAnimation
        : const AnimationStyle(
            duration: Duration(milliseconds: 300),
            reverseDuration: Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          ),
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: showDragHandle ?? true,
    builder: (sheetContext) =>
        SafeArea(top: false, child: Builder(builder: builder)),
  );
}

class _AppDialogRoute<T> extends DialogRoute<T> {
  _AppDialogRoute({
    required super.context,
    required super.builder,
    super.barrierDismissible = true,
    super.themes,
  }) : _reduceMotion = MediaQuery.disableAnimationsOf(context);

  final bool _reduceMotion;

  @override
  Duration get transitionDuration =>
      _reduceMotion ? Duration.zero : AppMotion.contentDuration;

  @override
  Duration get reverseTransitionDuration =>
      _reduceMotion ? Duration.zero : const Duration(milliseconds: 180);

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (_reduceMotion) return child;
    final curved = animation.drive(CurveTween(curve: Curves.easeOutCubic));
    final motion = MediaQuery.sizeOf(context).width < 600
        ? SlideTransition(
            position: curved.drive(
              Tween<Offset>(begin: const Offset(0, 0.05), end: Offset.zero),
            ),
            child: child,
          )
        : ScaleTransition(
            scale: curved.drive(Tween<double>(begin: 0.96, end: 1)),
            child: child,
          );
    return FadeTransition(opacity: curved, child: motion);
  }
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
  });

  final Widget? leading;
  final Widget title;
  final Widget content;
  final ButtonStyleButton action;
  final ButtonStyleButton? secondaryAction;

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
  const AppDialogActions({super.key, required this.action, this.secondary});

  final ButtonStyleButton action;
  final ButtonStyleButton? secondary;

  @override
  Widget build(BuildContext context) {
    final action = PressScale(child: this.action);
    if (this.secondary == null) {
      return SizedBox(width: double.infinity, child: action);
    }
    final secondary = PressScale(child: this.secondary!);
    final stacked =
        MediaQuery.sizeOf(context).width < 360 ||
        MediaQuery.textScalerOf(context).scale(17) > 22;
    if (stacked) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [action, const SizedBox(height: 10), secondary],
      );
    }
    return Row(
      children: [
        Expanded(flex: 10, child: secondary),
        const SizedBox(width: 10),
        Expanded(flex: 16, child: action),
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
    required this.title,
    required this.description,
  });

  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final palette =
        Theme.of(context).extension<HongikPalette>() ?? HongikPalette.light;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        KeepWordsText(
          title,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        KeepWordsText(
          description,
          style: TextStyle(color: palette.textSecondary, height: 1.45),
        ),
      ],
    );
  }
}
