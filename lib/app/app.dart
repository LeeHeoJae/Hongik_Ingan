import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hongik_ingan/core/logging/keyboard_diagnostics.dart';
import 'package:hongik_ingan/core/navigation/modal_navigation.dart';
import 'package:hongik_ingan/core/theme/theme.dart';
import 'package:hongik_ingan/core/theme/theme_mode_provider.dart';

import 'package:hongik_ingan/features/home/presentation/home_screen.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

class HIApp extends ConsumerStatefulWidget {
  const HIApp({super.key});

  @override
  ConsumerState<HIApp> createState() => _HIAppState();
}

class _HIAppState extends ConsumerState<HIApp> {
  late final _navigation = ModalNavigation(
    navigatorKey: navigatorKey,
    home: const HomeScreen(),
  );
  late final _routeInformation = ModalRouteInformationProvider(
    initialRouteInformation: RouteInformation(
      uri: Uri.parse(
        WidgetsBinding.instance.platformDispatcher.defaultRouteName,
      ),
    ),
  );

  @override
  void dispose() {
    _navigation.dispose();
    _routeInformation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    return MaterialApp.router(
      builder: buildKeyboardViewport,
      title: '홍익인간',
      debugShowCheckedModeBanner: false,
      themeMode: themeMode,
      theme: themeData,
      darkTheme: darkThemeData,
      routerDelegate: _navigation,
      routeInformationProvider: _routeInformation,
      routeInformationParser: const ModalRouteInformationParser(),
    );
  }
}
