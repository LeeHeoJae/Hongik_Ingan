import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Play 심사자처럼 학교 계정이 없는 사람이 로그인 뒤의 화면을 볼 수 있는 체험 계정.
///
/// 이 계정으로 로그인하면 학교·헤이영 서버에 로그인하지 않고 예시 데이터를 보여준다.
const demoId = 'demo';
const demoPassword = 'demo';

bool isDemoLogin(String id, String password) =>
    id.trim().toLowerCase() == demoId && password == demoPassword;

final demoModeProvider = NotifierProvider<DemoMode, bool>(DemoMode.new);

class DemoMode extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool enabled) => state = enabled;
}
