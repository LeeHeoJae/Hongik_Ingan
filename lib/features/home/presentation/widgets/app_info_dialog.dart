import 'package:material_ui/material_ui.dart';
import 'package:hongik_ingan/core/theme/color.dart';

class AppInfoDialog extends StatelessWidget {
  const AppInfoDialog({
    super.key,
    required this.version,
    required this.onOpenSource,
    this.themeMode,
    this.onThemeModeChanged,
    this.installDescription,
    this.installLabel = '앱 설치',
    this.onInstall,
    this.onShareLogs,
    this.onCheckUpdate,
    this.hasUpdate = false,
  });

  final String version;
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = theme.extension<HongikPalette>() ?? HongikPalette.light;

    return AlertDialog(
      constraints: const BoxConstraints(maxWidth: 440),
      insetPadding: EdgeInsets.symmetric(
        horizontal: MediaQuery.sizeOf(context).width < 360 ? 16 : 40,
        vertical: 24,
      ),
      scrollable: true,
      titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
      title: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: AppColor.hkMidnightBlue,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Image.asset(
              'assets/images/icon_foreground.png',
              excludeFromSemantics: true,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('홍익인간'),
                if (version.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    'v$version',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: palette.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
      contentPadding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
      content: SizedBox(
        width: 392,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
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
              _ThemeModeSelector(
                key: const ValueKey('app-info-theme-selector'),
                selectedMode: themeMode!,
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
      ),
      actionsPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      actions: [
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(64, 44)),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('닫기'),
        ),
      ],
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
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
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
                        Text(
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

class _ThemeModeSelector extends StatelessWidget {
  const _ThemeModeSelector({
    super.key,
    required this.selectedMode,
    required this.onSelected,
  });

  final ThemeMode selectedMode;
  final ValueChanged<ThemeMode> onSelected;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = colorScheme.brightness == Brightness.dark;
    final palette =
        Theme.of(context).extension<HongikPalette>() ?? HongikPalette.light;
    final selectedBg = isDark
        ? colorScheme.primaryContainer
        : colorScheme.primary;
    final selectedFg = isDark
        ? colorScheme.onPrimaryContainer
        : colorScheme.onPrimary;

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: palette.cardSurfaceMuted,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.cardOutline),
      ),
      child: Row(
        children: [
          for (final mode in const [
            ThemeMode.system,
            ThemeMode.light,
            ThemeMode.dark,
          ])
            Expanded(
              child: _option(
                mode: mode,
                selected: mode == selectedMode,
                selectedBg: selectedBg,
                selectedFg: selectedFg,
                unselectedFg: palette.textSecondary,
              ),
            ),
        ],
      ),
    );
  }

  Widget _option({
    required ThemeMode mode,
    required bool selected,
    required Color selectedBg,
    required Color selectedFg,
    required Color unselectedFg,
  }) {
    final label = switch (mode) {
      ThemeMode.system => '시스템',
      ThemeMode.light => '라이트',
      ThemeMode.dark => '다크',
    };
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: selected ? selectedBg : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: () => onSelected(mode),
          borderRadius: BorderRadius.circular(8),
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: selected ? selectedFg : unselectedFg,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
