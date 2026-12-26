import 'dart:async';

import 'package:hongik_ingan/core/presentation/app_motion.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_animated_switcher.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_dialog.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_snack_bar.dart';
import 'package:hongik_ingan/core/presentation/widgets/keep_words_text.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:hongik_ingan/core/theme/theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../domain/update_check_result.dart';

class UpdateDialog extends StatelessWidget {
  const UpdateDialog({
    super.key,
    required this.currentVersion,
    required this.result,
    required this.onRetry,
  });

  final String currentVersion;
  final UpdateCheckResult result;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final palette =
        Theme.of(context).extension<HongikPalette>() ?? HongikPalette.light;
    final info = result.info;
    final releaseNotes = info?.notice.trim() ?? '';
    final checking =
        result.status == UpdateCheckStatus.idle ||
        result.status == UpdateCheckStatus.checking;
    final (title, description, icon) = switch (result.status) {
      UpdateCheckStatus.available => (
        '새로운 버전이 있어요',
        null,
        Icons.system_update_rounded,
      ),
      UpdateCheckStatus.upToDate => (
        '최신 버전이에요',
        null,
        Icons.check_circle_outline_rounded,
      ),
      UpdateCheckStatus.failed => (
        '업데이트를 확인하지 못했어요',
        '네트워크 연결을 확인한 뒤 다시 시도해 주세요.',
        Icons.wifi_off_rounded,
      ),
      UpdateCheckStatus.idle || UpdateCheckStatus.checking => (
        '업데이트 확인 중',
        null,
        Icons.system_update_rounded,
      ),
    };

    return LayoutBuilder(
      builder: (context, constraints) {
        final stackedVersions =
            constraints.maxWidth - 96 < 240 ||
            MediaQuery.textScalerOf(context).scale(14) > 20;
        final current = _VersionLabel(
          label: '현재',
          version: info?.currentVersion ?? currentVersion,
        );
        final latest = info == null
            ? null
            : _VersionLabel(
                label: '최신',
                version: info.latestVersion,
                highlighted: true,
              );
        final reduceMotion = MediaQuery.disableAnimationsOf(context);
        return AppDialog(
          leading: ExcludeSemantics(
            child: AppAnimatedSwitcher(
              child: AppDialogIcon(icon, key: ValueKey(icon)),
            ),
          ),
          title: AppAnimatedSwitcher(
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.centerLeft,
              children: [for (final outgoing in previous) outgoing, ?current],
            ),
            child: KeepWordsText(title, key: ValueKey(title)),
          ),
          content: LayoutBuilder(
            builder: (context, contentConstraints) => AnimatedSize(
              duration: reduceMotion
                  ? Duration.zero
                  : AppMotion.contentDuration,
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: AppAnimatedSwitcher(
                layoutBuilder: AppAnimatedSwitcher.layoutForCurrentChild(
                  contentConstraints.maxWidth,
                ),
                child: Column(
                  key: ValueKey(result.status),
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (description != null) ...[
                      KeepWordsText(
                        description,
                        style: TextStyle(
                          color: palette.textSecondary,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (checking) ...[
                      const LinearProgressIndicator(
                        semanticsLabel: '업데이트 확인 중',
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (latest == null)
                      Text(
                        '현재 버전 v$currentVersion',
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      )
                    else
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        decoration: BoxDecoration(
                          color: palette.cardSurfaceMuted,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: stackedVersions
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  current,
                                  const SizedBox(height: 12),
                                  latest,
                                ],
                              )
                            : Row(
                                children: [
                                  Expanded(child: current),
                                  ExcludeSemantics(
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                      ),
                                      child: Icon(
                                        Icons.arrow_forward_rounded,
                                        color: palette.textSecondary,
                                        size: 18,
                                      ),
                                    ),
                                  ),
                                  Expanded(child: latest),
                                ],
                              ),
                      ),
                    if (info != null) ...[
                      const SizedBox(height: 16),
                      Text(
                        '업데이트 내역',
                        style: Theme.of(context).textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      KeepWordsText(
                        releaseNotes.isEmpty
                            ? '업데이트 내역이 제공되지 않았어요.'
                            : releaseNotes,
                        style: TextStyle(
                          color: palette.textSecondary,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          secondaryAction:
              info == null && result.status != UpdateCheckStatus.failed
              ? null
              : OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(info != null ? '나중에' : '닫기'),
                ),
          action: info != null
              ? FilledButton(
                  onPressed: () =>
                      unawaited(_openUpdate(context, info.updateUrl)),
                  child: const Text('업데이트하기'),
                )
              : result.status == UpdateCheckStatus.failed
              ? FilledButton(onPressed: onRetry, child: const Text('다시 확인'))
              : FilledButton(
                  style: tonalButtonStyle(context),
                  onPressed: () => Navigator.pop(context),
                  child: const Text('닫기'),
                ),
        );
      },
    );
  }
}

class _VersionLabel extends StatelessWidget {
  const _VersionLabel({
    required this.label,
    required this.version,
    this.highlighted = false,
  });

  final String label;
  final String version;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = theme.extension<HongikPalette>() ?? HongikPalette.light;
    final color = highlighted
        ? theme.colorScheme.primary
        : palette.textSecondary;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: color, fontSize: 12)),
        const SizedBox(height: 2),
        Text(
          'v$version',
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

Future<void> _openUpdate(BuildContext context, String url) async {
  final launched = await launchUpdateUrl(url);
  if (!launched && context.mounted) {
    showAppSnackBar(context, '업데이트 페이지를 열지 못했어요.');
  }
}

Future<bool> launchUpdateUrl(String url) async {
  final updateUri = Uri.tryParse(url);
  if (updateUri == null || !updateUri.hasScheme) return false;
  try {
    return await launchUrl(updateUri, mode: LaunchMode.externalApplication);
  } on Object {
    return false;
  }
}
