import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hongik_ingan/core/app_config.dart';
import 'package:material_ui/material_ui.dart';

ThemeMode parseThemeMode(String? name) {
  return switch (name) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };
}

ThemeMode nextThemeMode(ThemeMode current) {
  return switch (current) {
    ThemeMode.system => ThemeMode.light,
    ThemeMode.light => ThemeMode.dark,
    ThemeMode.dark => ThemeMode.system,
  };
}

extension ThemeModePresentation on ThemeMode {
  String get label {
    return switch (this) {
      ThemeMode.system => '시스템 설정',
      ThemeMode.light => '라이트 모드',
      ThemeMode.dark => '다크 모드',
    };
  }

  IconData get icon {
    return switch (this) {
      ThemeMode.system => Icons.brightness_auto_rounded,
      ThemeMode.light => Icons.light_mode_rounded,
      ThemeMode.dark => Icons.dark_mode_rounded,
    };
  }
}

final appConfigProvider = Provider<AppConfig>((ref) => AppConfig());

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

class ThemeModeNotifier extends Notifier<ThemeMode> {
  bool _hasUserSelection = false;

  @override
  ThemeMode build() {
    final config = ref.watch(appConfigProvider);
    if (!config.isInitialized) {
      unawaited(_hydrate(config));
    }
    return parseThemeMode(config.themeModeName);
  }

  Future<void> _hydrate(AppConfig config) async {
    try {
      await config.init();
    } catch (_) {
      return;
    }
    if (!ref.mounted || _hasUserSelection) return;
    final stored = parseThemeMode(config.themeModeName);
    if (state != stored) {
      state = stored;
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _hasUserSelection = true;
    state = mode;
    try {
      await ref.read(appConfigProvider).setThemeModeName(mode.name);
    } catch (_) {
      // Keep the selected in-memory theme even if persistence is unavailable.
    }
  }

  Future<void> cycleThemeMode() => setThemeMode(nextThemeMode(state));
}
