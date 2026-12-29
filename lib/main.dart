import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hongik_ingan/core/network/school_transport_factory.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'app/app.dart';
import 'app/app_session_effects.dart';
import 'core/app_config.dart';
import 'core/app_info.dart';
import 'core/logging/logger.dart';
import 'core/logging/keyboard_diagnostics.dart';
import 'core/logging/startup_timeline.dart';
import 'core/presentation/widgets/app_error_view.dart';
import 'core/network/school_transport_provider.dart';
import 'features/auth/application/session_controller.dart';
import 'features/auth/application/session_effects.dart';

Future<void> main() async {
  StartupTimeline.start();
  WidgetsFlutterBinding.ensureInitialized();
  if (!kDebugMode) {
    ErrorWidget.builder = (_) => const AppErrorView();
  }
  initializeKeyboardViewport();

  await initLogger();
  StartupTimeline.mark('loggerReady');

  // 저장된 로그인 설정은 첫 화면 준비와 겹쳐서 미리 읽어 둔다.
  // 실패하면 SessionController가 시작할 때 다시 읽는다.
  unawaited(AppConfig().init().then((_) {}, onError: (Object _) {}));

  // 앱 정보와 학교 연결 준비는 서로 의존하지 않으므로 동시에 진행한다.
  final appInfo = PackageInfo.fromPlatform().then(AppInfo.initialize);
  AppInfo.initialization = appInfo;
  // 웹은 앱 정보를 네트워크(version.json)로 받으므로 첫 화면이 기다리지 않는다.
  // 디버그 빌드는 첫 화면의 배지에 버전을 표시하므로 기다린다.
  const waitForAppInfo = !kIsWeb || kDebugMode;
  if (!waitForAppInfo) appInfo.ignore();
  final (transport, _) = await (
    createSchoolTransport(),
    waitForAppInfo ? appInfo : Future<void>.value(),
  ).wait;
  StartupTimeline.mark('runApp');

  final container = ProviderContainer(
    overrides: [
      schoolTransportProvider.overrideWithValue(transport),
      sessionEffectsProvider.overrideWith(AppSessionEffects.new),
    ],
  );
  // 세션 확인(학교 서버 요청)은 첫 화면이 그려지기를 기다리지 않고 바로 시작한다.
  container.read(sessionControllerProvider.notifier).beginInitialRestore();

  runApp(UncontrolledProviderScope(container: container, child: const HIApp()));
  unawaited(
    WidgetsBinding.instance.waitUntilFirstFrameRasterized.then(
      (_) => StartupTimeline.mark('firstFrame'),
    ),
  );
}
