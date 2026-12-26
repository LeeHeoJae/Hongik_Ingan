import 'package:material_ui/material_ui.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_dialog.dart';
import 'package:hongik_ingan/core/presentation/widgets/keep_words_text.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:hongik_ingan/features/app_install/domain/app_install_state.dart';
import 'package:hongik_ingan/features/app_install/presentation/app_install_copy.dart';

class AppInstallGuideContent extends StatelessWidget {
  const AppInstallGuideContent({
    super.key,
    required this.target,
    required this.onDismiss,
  });

  final AppInstallTarget target;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final guide = target.installGuide;
    final palette =
        Theme.of(context).extension<HongikPalette>() ?? HongikPalette.light;
    final maxContentHeight = (MediaQuery.sizeOf(context).height * 0.36).clamp(
      160.0,
      280.0,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            ExcludeSemantics(child: AppDialogIcon(guide.icon)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '앱 설치 안내',
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 2),
                  KeepWordsText(
                    guide.subtitle,
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: onDismiss,
              icon: const Icon(Icons.close_rounded, semanticLabel: '설치 안내 닫기'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Flexible(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxContentHeight),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (guide.introduction case final introduction?) ...[
                    KeepWordsText(
                      introduction,
                      boldNames: guide.menuNames,
                      style: TextStyle(
                        color: palette.textSecondary,
                        height: 1.5,
                      ),
                    ),
                    if (guide.steps.isNotEmpty) const SizedBox(height: 10),
                  ],
                  for (var index = 0; index < guide.steps.length; index++) ...[
                    _InstallStep(
                      number: index + 1,
                      text: guide.steps[index],
                      menuNames: guide.menuNames,
                    ),
                    if (index != guide.steps.length - 1)
                      const SizedBox(height: 10),
                  ],
                  if (guide.note != null) ...[
                    const SizedBox(height: 14),
                    _InstallNote(text: guide.note!, menuNames: guide.menuNames),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _InstallStep extends StatelessWidget {
  const _InstallStep({
    required this.number,
    required this.text,
    required this.menuNames,
  });

  final int number;
  final String text;
  final List<String> menuNames;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: colorScheme.primary.withValues(alpha: 0.09),
            shape: BoxShape.circle,
          ),
          child: Text(
            '$number',
            style: TextStyle(
              color: colorScheme.primary,
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 3),
            child: KeepWordsText(
              text,
              boldNames: menuNames,
              style: const TextStyle(height: 1.45),
            ),
          ),
        ),
      ],
    );
  }
}

class _InstallNote extends StatelessWidget {
  const _InstallNote({required this.text, required this.menuNames});

  final String text;
  final List<String> menuNames;

  @override
  Widget build(BuildContext context) {
    final palette =
        Theme.of(context).extension<HongikPalette>() ?? HongikPalette.light;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.cardSurfaceMuted,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Icon(
              Icons.info_outline_rounded,
              size: 20,
              color: palette.textSecondary,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: KeepWordsText(
              text,
              boldNames: menuNames,
              style: TextStyle(color: palette.textSecondary, height: 1.45),
            ),
          ),
        ],
      ),
    );
  }
}
