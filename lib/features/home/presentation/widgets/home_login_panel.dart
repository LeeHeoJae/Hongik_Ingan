import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hongik_ingan/features/auth/application/session_controller.dart';
import 'package:hongik_ingan/features/attendance/presentation/attendance_status_message.dart';

import 'home_login_transition.dart';
import 'login_form.dart';

class HomeLoginPanel extends ConsumerWidget {
  const HomeLoginPanel({
    super.key,
    required this.idController,
    required this.pwController,
    required this.onLogin,
    this.error,
  });
  final TextEditingController idController;
  final TextEditingController pwController;
  final Future<void> Function() onLogin;
  final String? error;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isLoading = ref.watch(
      sessionControllerProvider.select((state) => state.isLoading),
    );
    final rememberMe = ref.watch(
      sessionControllerProvider.select((state) => state.rememberMe),
    );
    final autoLogin = ref.watch(
      sessionControllerProvider.select((state) => state.autoLogin),
    );
    return LoginForm(
      presentationBuilder: (fields, action) => HomeLoginBody(
        status: HomeLoginStatus(error: error, inForm: true),
        fields: fields,
        action: action,
      ),
      idController: idController,
      pwController: pwController,
      onCredentialsChanged: () {
        ref
            .read(sessionControllerProvider.notifier)
            .invalidateSecurityCodeChallenge();
      },
      isLoading: isLoading,
      rememberMe: rememberMe,
      autoLogin: autoLogin,
      onRememberMeChanged: (val) {
        ref.read(sessionControllerProvider.notifier).onRememberMeChanged(val);
      },
      onAutoLoginChanged: (val) {
        ref.read(sessionControllerProvider.notifier).onAutoLoginChanged(val);
      },
      onLogin: onLogin,
    );
  }
}

class HomeLoginStatus extends ConsumerWidget {
  const HomeLoginStatus({
    super.key,
    this.error,
    this.initializing = false,
    this.inForm = false,
  });
  final String? error;
  final bool initializing;

  /// 입력 폼에서는 버튼이 이미 말하는 상태를 다시 적지 않는다.
  final bool inForm;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionControllerProvider);
    final loginError = !session.isLoading && !session.isLoggedIn ? error : null;
    final status = session.isLoading
        ? session.loginStatus == LoginStatus.required
              ? LoginStatus.loggingIn
              : session.loginStatus
        : loginError != null
        ? LoginStatus.failed
        : session.loginStatus;
    if (inForm &&
        !initializing &&
        (status == LoginStatus.required || status == LoginStatus.loggingIn)) {
      return const SizedBox.shrink(key: ValueKey('login-status-message'));
    }
    final title = initializing && status == LoginStatus.required
        ? '저장된 로그인 정보를 확인하고 있어요'
        : switch (status) {
            LoginStatus.required => '로그인이 필요해요',
            LoginStatus.checkingSession => '저장된 로그인 정보를 확인하고 있어요',
            LoginStatus.loggingIn => '로그인하고 있어요',
            LoginStatus.automaticLogin => '자동으로 로그인하고 있어요',
            LoginStatus.recoveringSession =>
              session.recoveryPhase.message ?? '학교 연결을 복구하고 있어요',
            LoginStatus.securityCodeRequired => '보안코드를 입력해 주세요',
            LoginStatus.verifyingSecurityCode => '보안코드를 확인하고 있어요',
            LoginStatus.failed => '로그인하지 못했어요',
            LoginStatus.expired => '다시 로그인이 필요해요',
            LoginStatus.verificationFailed => '로그인 상태를 확인하지 못했어요',
          };
    final description = switch (status) {
      LoginStatus.failed => loginError ?? session.statusMessage,
      LoginStatus.expired => '세션이 만료됐어요.',
      LoginStatus.verificationFailed => session.statusMessage,
      _ => null,
    };
    final isError =
        status == LoginStatus.failed ||
        status == LoginStatus.verificationFailed;
    return AttendanceStatusMessage(
      key: const ValueKey('login-status-message'),
      title: title,
      description: description,
      isError: isError,
      icon: isError
          ? Icons.error_outline_rounded
          : session.isLoading
          ? Icons.refresh_rounded
          : Icons.lock_outline_rounded,
    );
  }
}
