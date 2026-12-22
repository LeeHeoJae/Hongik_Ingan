import 'package:geolocator/geolocator.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_dialog.dart';
import 'package:material_ui/material_ui.dart';

/// 시스템 또는 브라우저 권한 창을 띄우기 전에 이유를 먼저 안내해야 하는 상태인지 확인한다.
bool needsLocationPermissionRationale(LocationPermission permission) =>
    permission == LocationPermission.denied ||
    permission == LocationPermission.unableToDetermine;

/// 위치 권한을 요청하기 전에 필요한 이유를 안내하고 계속 진행할지 확인한다.
Future<bool> showLocationPermissionDialog(BuildContext context) async {
  final result = await showAppDialog<bool>(
    context: context,
    builder: (dialogContext) => AppDialog(
      key: const ValueKey('location-permission-rationale'),
      leading: const AppDialogIcon(Icons.location_on_rounded),
      title: const Text('출석 확인에 위치가 필요해요'),
      content: const Text('출석 제출과 학교까지 거리 확인에만 사용해요.'),
      secondaryAction: OutlinedButton(
        onPressed: () => Navigator.of(dialogContext).pop(false),
        child: const Text('나중에'),
      ),
      action: FilledButton(
        onPressed: () => Navigator.of(dialogContext).pop(true),
        child: const Text('계속'),
      ),
    ),
  );
  return result ?? false;
}
