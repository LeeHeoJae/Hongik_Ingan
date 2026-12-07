import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hongik_ingan/core/app_config.dart';
import 'package:hongik_ingan/core/theme/theme_mode_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.flutter.io/shared_preferences');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Map<String, Object> stored;
  late bool failWrite;

  setUp(() {
    SharedPreferences.resetStatic();
    stored = {};
    failWrite = false;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'getAll' || call.method == 'getAllWithParameters') {
        return stored;
      }
      if (call.method == 'setBool' || call.method == 'setString') {
        if (failWrite) return false;
        final arguments = call.arguments as Map;
        stored[arguments['key'] as String] = arguments['value'] as Object;
        return true;
      }
      throw StateError('Unexpected storage method: ${call.method}');
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    SharedPreferences.resetStatic();
  });

  test(
    'hydrates stored theme mode and cycles system -> light -> dark -> system',
    () async {
      stored = {'flutter.theme_mode': 'dark'};
      final config = AppConfig();
      await config.init();

      final container = ProviderContainer(
        overrides: [appConfigProvider.overrideWithValue(config)],
      );
      addTearDown(container.dispose);

      expect(container.read(themeModeProvider), ThemeMode.dark);

      await container.read(themeModeProvider.notifier).cycleThemeMode();
      expect(container.read(themeModeProvider), ThemeMode.system);
      expect(stored['flutter.theme_mode'], 'system');

      await container.read(themeModeProvider.notifier).cycleThemeMode();
      expect(container.read(themeModeProvider), ThemeMode.light);
      expect(stored['flutter.theme_mode'], 'light');

      await container.read(themeModeProvider.notifier).cycleThemeMode();
      expect(container.read(themeModeProvider), ThemeMode.dark);
      expect(stored['flutter.theme_mode'], 'dark');
    },
  );

  test('hydrates asynchronously when config is not initialized yet', () async {
    stored = {'flutter.theme_mode': 'light'};
    final pending = Completer<SharedPreferences>();
    final config = AppConfig(loadPreferences: () => pending.future);

    final container = ProviderContainer(
      overrides: [appConfigProvider.overrideWithValue(config)],
    );
    addTearDown(container.dispose);

    expect(container.read(themeModeProvider), ThemeMode.system);
    pending.complete(SharedPreferences.getInstance());
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(container.read(themeModeProvider), ThemeMode.light);
  });

  test('keeps user selection when hydration finishes later', () async {
    stored = {'flutter.theme_mode': 'dark'};
    final pending = Completer<SharedPreferences>();
    final config = AppConfig(loadPreferences: () => pending.future);

    final container = ProviderContainer(
      overrides: [appConfigProvider.overrideWithValue(config)],
    );
    addTearDown(container.dispose);

    final write = container
        .read(themeModeProvider.notifier)
        .setThemeMode(ThemeMode.light);
    expect(container.read(themeModeProvider), ThemeMode.light);

    pending.complete(SharedPreferences.getInstance());
    await write;
    expect(container.read(themeModeProvider), ThemeMode.light);
    expect(stored['flutter.theme_mode'], 'light');
  });

  test('retains in-memory theme mode even if persistence fails', () async {
    final config = AppConfig();
    await config.init();
    failWrite = true;

    final container = ProviderContainer(
      overrides: [appConfigProvider.overrideWithValue(config)],
    );
    addTearDown(container.dispose);

    await container
        .read(themeModeProvider.notifier)
        .setThemeMode(ThemeMode.dark);
    expect(container.read(themeModeProvider), ThemeMode.dark);
  });
}
