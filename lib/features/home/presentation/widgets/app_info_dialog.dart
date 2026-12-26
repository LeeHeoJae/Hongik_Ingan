import 'package:material_ui/material_ui.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_dialog.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_segmented_selector.dart';
import 'package:hongik_ingan/core/presentation/widgets/keep_words_text.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:hongik_ingan/core/theme/theme.dart';

class AppInfoDialog extends StatelessWidget {
  const AppInfoDialog({
    super.key,
    required this.version,
    this.buildNumber = '',
    required this.onOpenSource,
    this.themeMode,
    this.onThemeModeChanged,
    this.installDescription,
    this.installLabel = '앱 설치',
    this.onInstall,
    this.onShareLogs,
    this.onCheckUpdate,
    this.hasUpdate = false,
    this.onOpenPrivacy,
  });

  final String version;
  final String buildNumber;
  final VoidCallback onOpenSource;
  final ThemeMode? themeMode;
  final ValueChanged<ThemeMode>? onThemeModeChanged;
  final String? installDescription;
  final String installLabel;
  final VoidCallback? onInstall;
  final VoidCallback? onShareLogs;

  /// 업데이트를 확인할 수 없는 환경에서는 null.
  final VoidCallback? onCheckUpdate;
  final bool hasUpdate;
  final VoidCallback? onOpenPrivacy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = theme.extension<HongikPalette>() ?? HongikPalette.light;

    return AppDialog(
      leading: Container(
        width: 40,
        height: 40,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: palette.brandNavy,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Image.asset(
          'assets/images/icon_foreground.png',
          excludeFromSemantics: true,
        ),
      ),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('홍익인간'),
          if (version.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              switch (buildNumber.trim()) {
                '' => 'v$version',
                final build => 'v$version ($build)',
              },
              style: theme.textTheme.bodySmall?.copyWith(
                color: palette.textSecondary,
              ),
            ),
          ],
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KeepWordsText(
            '개인이 개발한 홍익대학교 비공식 오픈소스 앱이에요.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: palette.textSecondary,
              height: 1.5,
            ),
          ),
          if (themeMode != null && onThemeModeChanged != null) ...[
            const SizedBox(height: 16),
            Text(
              '화면 테마',
              style: theme.textTheme.bodySmall?.copyWith(
                color: palette.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            AppSegmentedSelector<ThemeMode>(
              key: const ValueKey('app-info-theme-selector'),
              items: ThemeMode.values,
              selectedItem: themeMode!,
              labelOf: (mode) => switch (mode) {
                ThemeMode.system => '시스템',
                ThemeMode.light => '라이트',
                ThemeMode.dark => '다크',
              },
              onSelected: onThemeModeChanged!,
            ),
          ],
          const SizedBox(height: 16),
          Divider(height: 1, color: palette.cardOutline),
          const SizedBox(height: 8),
          if (onCheckUpdate != null)
            _AppInfoAction(
              key: const ValueKey('app-info-update'),
              icon: Icons.system_update_rounded,
              label: '업데이트 확인',
              description: hasUpdate ? '새 버전이 있어요.' : null,
              onTap: onCheckUpdate!,
            ),
          if (onInstall != null)
            _AppInfoAction(
              icon: Icons.install_mobile_rounded,
              label: installLabel,
              description: installDescription,
              onTap: onInstall!,
            ),
          _AppInfoAction(
            icon: Icons.code_rounded,
            label: '소스 코드',
            trailingIcon: Icons.open_in_new_rounded,
            onTap: onOpenSource,
          ),
          if (onOpenPrivacy != null)
            _AppInfoAction(
              icon: Icons.privacy_tip_outlined,
              label: '개인정보처리방침',
              trailingIcon: Icons.open_in_new_rounded,
              onTap: onOpenPrivacy!,
            ),
          if (onShareLogs != null)
            _AppInfoAction(
              icon: Icons.upload_file_outlined,
              label: '진단 로그 공유',
              description: '개인정보를 가린 로그를 공유해요.',
              trailingIcon: Icons.ios_share_rounded,
              onTap: onShareLogs!,
            ),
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

class _AppInfoAction extends StatelessWidget {
  const _AppInfoAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.description,
    this.trailingIcon = Icons.chevron_right_rounded,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? description;
  final IconData trailingIcon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = theme.extension<HongikPalette>() ?? HongikPalette.light;

    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
            child: Row(
              children: [
                Icon(icon, color: palette.textSecondary, size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (description != null) ...[
                        const SizedBox(height: 4),
                        KeepWordsText(
                          description!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: palette.textSecondary,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Icon(trailingIcon, color: palette.textSecondary, size: 18),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
