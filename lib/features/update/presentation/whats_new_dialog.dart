import 'package:hongik_ingan/core/presentation/widgets/app_dialog.dart';
import 'package:hongik_ingan/core/presentation/widgets/keep_words_text.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:hongik_ingan/core/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/release_changelog.dart';

class WhatsNewDialog extends StatelessWidget {
  const WhatsNewDialog({super.key, required this.entry});

  final ReleaseChangelogEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = theme.extension<HongikPalette>() ?? HongikPalette.light;
    final bodyStyle = theme.textTheme.bodyMedium?.copyWith(
      color: palette.textSecondary,
      height: 1.45,
    );

    return AppDialog(
      leading: const ExcludeSemantics(
        child: AppDialogIcon(Icons.new_releases_outlined),
      ),
      title: Text(
        'v${entry.version} 달라진 점',
        style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < entry.items.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(child: Text('· ', style: bodyStyle)),
                Expanded(
                  child: KeepWordsText(entry.items[i], style: bodyStyle),
                ),
              ],
            ),
          ],
        ],
      ),
      action: FilledButton(
        style: tonalButtonStyle(context),
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('닫기'),
      ),
    );
  }
}
