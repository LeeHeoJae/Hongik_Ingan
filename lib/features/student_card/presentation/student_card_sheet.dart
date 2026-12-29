import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hongik_ingan/core/logging/logger.dart';
import 'package:hongik_ingan/core/presentation/widgets/keep_words_text.dart';

import 'package:hongik_ingan/core/presentation/app_motion.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_animated_switcher.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_content_fade.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_dialog.dart';
import 'package:hongik_ingan/core/presentation/widgets/press_scale.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:hongik_ingan/core/theme/theme.dart';
import 'package:hongik_ingan/features/auth/application/session_controller.dart';

import '../../seat/application/seat_assignment_provider.dart';
import '../application/student_card_provider.dart';
import '../data/heyoung_student_card_client.dart';
import '../data/student_card_device_store.dart';
import '../domain/student_card_models.dart';
import 'student_card_qr_painter.dart';

const _screenChannel = MethodChannel('hongik_ingan/screen');

Future<void> _defaultSetBrightnessBoost(bool enabled) async {
  try {
    await _screenChannel.invokeMethod<void>('setHighBrightness', enabled);
  } on PlatformException {
    // QR rendering remains usable when brightness cannot be adjusted.
  } on MissingPluginException {
    // Supported on Android only.
  }
}

Future<bool?> showHeyoungLoginConsentDialog(
  BuildContext context, {
  String confirmLabel = '동의하고 보기',
}) {
  return showAppDialog<bool>(
    context: context,
    builder: (dialogContext) => AppDialog(
      title: const Text('헤이영 비공식 로그인'),
      content: const _HeyoungLoginNotice(),
      secondaryAction: OutlinedButton(
        onPressed: () => Navigator.of(dialogContext).pop(false),
        child: const Text('닫기'),
      ),
      action: FilledButton(
        onPressed: () => Navigator.of(dialogContext).pop(true),
        child: Text(confirmLabel),
      ),
    ),
  );
}

class _HeyoungLoginNotice extends StatelessWidget {
  const _HeyoungLoginNotice();

  @override
  Widget build(BuildContext context) {
    final palette =
        Theme.of(context).extension<HongikPalette>() ?? HongikPalette.light;
    final style = TextStyle(color: palette.textSecondary, height: 1.45);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const KeepWordsText(
          '학생증 QR과 내 좌석은 헤이영 로그인이 필요해요.',
          style: TextStyle(height: 1.45),
        ),
        const SizedBox(height: 10),
        for (final (index, text) in const [
          '학번과 비밀번호는 헤이영 서버로만 직접 보내요.',
          '공식 헤이영 앱에서 로그아웃될 수 있어요.',
          '예고 없이 중단될 수 있어요.',
        ].indexed) ...[
          if (index > 0) const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(child: Text('•', style: style)),
              const SizedBox(width: 8),
              Expanded(child: KeepWordsText(text, style: style)),
            ],
          ),
        ],
      ],
    );
  }
}

Future<void> showStudentCardModal(BuildContext context, String userId) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final rememberMe = container.read(sessionControllerProvider).rememberMe;
  if (rememberMe) {
    final deviceStore = container.read(studentCardDeviceStoreProvider);
    final accepted = await deviceStore.hasAcceptedNotice(userId);
    if (!context.mounted) return;
    if (!accepted) {
      final agreed = await showHeyoungLoginConsentDialog(context);
      if (agreed != true || !context.mounted) return;
      await deviceStore.acceptNotice(userId);
      if (!context.mounted) return;
    }
  }
  final media = MediaQuery.of(context);
  final isSheet = media.size.width < 600;
  final content = UncontrolledProviderScope(
    container: container,
    child: StudentCardModalView(userId: userId, sheetPresentation: isSheet),
  );

  if (isSheet) {
    await showAppBottomSheet<void>(
      context: context,
      showDragHandle: media.size.height >= 600,
      builder: (_) => content,
    );
  } else {
    await showAppDialog<void>(
      context: context,
      builder: (_) => Dialog(
        constraints: const BoxConstraints(maxWidth: 380),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(width: 380, child: content),
      ),
    );
  }

  final sessionState = container.read(sessionControllerProvider);
  if (sessionState.isLoggedIn &&
      sessionState.userId?.toUpperCase() == userId.toUpperCase()) {
    unawaited(
      container.read(seatAssignmentProvider.notifier).checkAfterQrClosed(),
    );
  }
}

class StudentCardModalView extends ConsumerStatefulWidget {
  const StudentCardModalView({
    super.key,
    required this.userId,
    required this.sheetPresentation,
    this.client,
    this.deviceStore,
    this.resolveCredentials,
    this.setBrightnessBoost,
    this.now,
  });

  final String userId;
  final bool sheetPresentation;
  final HeyoungStudentCardClient? client;
  final StudentCardDeviceStore? deviceStore;
  final Future<(String, String)?> Function()? resolveCredentials;
  final Future<void> Function(bool enabled)? setBrightnessBoost;
  final DateTime Function()? now;

  @override
  ConsumerState<StudentCardModalView> createState() =>
      _StudentCardModalViewState();
}

class _StudentCardModalViewState extends ConsumerState<StudentCardModalView>
    with WidgetsBindingObserver {
  bool? _accepted;
  StudentCardQr? _qr;
  StudentCardFailure? _failure;
  bool _loading = false;
  int _remainingSeconds = 0;
  int _requestToken = 0;
  Timer? _countdownTimer;

  HeyoungStudentCardClient get _client =>
      widget.client ?? ref.read(studentCardClientProvider);

  StudentCardDeviceStore get _deviceStore =>
      widget.deviceStore ?? ref.read(studentCardDeviceStoreProvider);

  DateTime Function() get _now => widget.now ?? DateTime.now;

  Future<void> _setBrightness(bool enabled) {
    final handler = widget.setBrightnessBoost ?? _defaultSetBrightnessBoost;
    return handler(enabled);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_loadNoticeState());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _requestToken++;
    _countdownTimer?.cancel();
    unawaited(_setBrightness(false));
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_accepted != true) return;
    if (state == AppLifecycleState.resumed) {
      if (_qr == null && !_loading && _failure == null) {
        unawaited(_loadQr());
      }
      return;
    }
    _clearQrForPrivacy();
  }

  void _clearQrForPrivacy() {
    _requestToken++;
    _countdownTimer?.cancel();
    _countdownTimer = null;
    if (mounted) {
      setState(() {
        _qr = null;
        _loading = false;
        _remainingSeconds = 0;
      });
    }
    unawaited(_setBrightness(false));
  }

  void _closeForAccountChange() {
    _clearQrForPrivacy();
    if (!mounted) return;
    if (ModalRoute.of(context)?.isCurrent == true) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _loadNoticeState() async {
    final accepted = await _deviceStore.hasAcceptedNotice(widget.userId);
    if (!mounted) return;
    setState(() => _accepted = accepted);
    if (accepted) {
      await _loadQr();
    }
  }

  Future<void> _acceptNotice() async {
    setState(() => _accepted = true);
    await _deviceStore.acceptNotice(widget.userId);
    if (!mounted) return;
    await _loadQr();
  }

  Future<void> _loadQr() async {
    final token = ++_requestToken;
    _countdownTimer?.cancel();
    _countdownTimer = null;
    setState(() {
      _loading = true;
      _failure = null;
    });

    try {
      final credentials = await (widget.resolveCredentials != null
          ? widget.resolveCredentials!()
          : ref
                .read(sessionControllerProvider.notifier)
                .resolveCurrentCredentials());
      if (!mounted || token != _requestToken) return;

      if (credentials == null ||
          credentials.$1.toUpperCase() != widget.userId.toUpperCase() ||
          credentials.$2.isEmpty) {
        throw const StudentCardFailure(
          kind: StudentCardFailureKind.credentialsRequired,
          message: '로그아웃한 뒤 정보 저장을 켜고 다시 로그인해 주세요.',
        );
      }

      final qr = await _client.issueQr(
        studentId: credentials.$1,
        password: credentials.$2,
      );
      if (!mounted || token != _requestToken) return;

      final remaining = qr.remainingSecondsAt(_now());
      if (remaining <= 0) {
        throw const StudentCardFailure(
          kind: StudentCardFailureKind.protocolError,
          message: 'QR 유효시간이 지났어요. 다시 시도해 주세요.',
        );
      }

      setState(() {
        _qr = qr;
        _loading = false;
        _remainingSeconds = remaining;
      });
      unawaited(_setBrightness(true));
      _countdownTimer = Timer.periodic(
        const Duration(seconds: 1),
        (_) => _handleTick(),
      );
    } catch (error) {
      if (!mounted || token != _requestToken) return;
      final failure = error is StudentCardFailure
          ? error
          : const StudentCardFailure(
              kind: StudentCardFailureKind.networkError,
              message: '학생증 QR을 불러오지 못했어요.',
            );
      logMsg(
        'student card result=failure kind=${failure.kind.name}',
        level: LogLevel.warning,
        error: failure.debugDetail ?? error.runtimeType,
      );
      setState(() {
        _qr = null;
        _loading = false;
        _remainingSeconds = 0;
        _failure = failure;
      });
      unawaited(_setBrightness(false));
    }
  }

  void _handleTick() {
    final qr = _qr;
    if (qr == null || !mounted) return;
    final remaining = qr.remainingSecondsAt(_now());
    if (remaining > 0) {
      if (remaining != _remainingSeconds) {
        setState(() => _remainingSeconds = remaining);
      }
      return;
    }
    _countdownTimer?.cancel();
    _countdownTimer = null;
    setState(() {
      _qr = null;
      _remainingSeconds = 0;
    });
    unawaited(_loadQr());
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(sessionControllerProvider, (previous, next) {
      final expectedId = widget.userId.toUpperCase();
      final nextId = next.userId?.toUpperCase();
      if (!next.isLoggedIn || nextId != expectedId) {
        _closeForAccountChange();
      }
    });

    final theme = Theme.of(context);
    final shortSheet =
        widget.sheetPresentation && MediaQuery.sizeOf(context).height < 600;
    return SingleChildScrollView(
      // The sheet's buttons stay clear of the edge, within a thumb's reach.
      padding: EdgeInsets.fromLTRB(
        16,
        widget.sheetPresentation ? (shortSheet ? 8 : 0) : 16,
        16,
        widget.sheetPresentation ? 40 : 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeader(theme),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) => AnimatedSize(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : AppMotion.contentDuration,
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: AppAnimatedSwitcher(
                layoutBuilder: AppAnimatedSwitcher.layoutForCurrentChild(
                  constraints.maxWidth,
                ),
                child: switch (_accepted) {
                  null => const SizedBox(
                    key: ValueKey('student-card-loading'),
                    height: 220,
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  false => KeyedSubtree(
                    key: const ValueKey('student-card-notice'),
                    child: _buildNoticeContent(),
                  ),
                  true => KeyedSubtree(
                    key: const ValueKey('student-card-qr'),
                    child: _buildQrContent(theme),
                  ),
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(ThemeData theme) {
    return Row(
      children: [
        const ExcludeSemantics(child: AppDialogIcon(Icons.qr_code_2_rounded)),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            _accepted == false ? '헤이영 비공식 로그인' : '학생증 QR',
            style: theme.textTheme.titleLarge?.copyWith(
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (!widget.sheetPresentation)
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close_rounded, semanticLabel: '닫기'),
          ),
      ],
    );
  }

  Widget _buildNoticeContent() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _HeyoungLoginNotice(),
        const SizedBox(height: 20),
        AppDialogActions(
          secondary: OutlinedButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('닫기'),
          ),
          action: FilledButton(
            onPressed: _acceptNotice,
            child: const Text('동의하고 보기'),
          ),
        ),
      ],
    );
  }

  Widget _buildQrContent(ThemeData theme) {
    final colorScheme = theme.colorScheme;
    final palette = theme.extension<HongikPalette>() ?? HongikPalette.light;
    final qr = _qr;
    final failure = _failure;
    final canRetry = failure != null && failure.canRetry && !_loading;

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxSide = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 320.0;
        final viewportHeight = MediaQuery.sizeOf(context).height;
        final heightLimit = viewportHeight < 600
            ? math.max(160.0, viewportHeight * 0.45)
            : 320.0;
        final qrSize = math.min(
          320.0,
          math.min(heightLimit, math.max(160.0, maxSide)),
        );

        final content = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              widget.userId.toUpperCase(),
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 8),
            Container(
              width: qrSize,
              height: qrSize,
              decoration: BoxDecoration(
                color: qr != null ? Colors.white : palette.cardSurfaceMuted,
                borderRadius: BorderRadius.circular(12),
              ),
              // Drawn over the code, whose white square covers the corners.
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: palette.cardOutline),
              ),
              clipBehavior: Clip.antiAlias,
              child: AppContentFade(
                changeKey: qr != null
                    ? 'qr'
                    : failure == null
                    ? 'loading'
                    : 'error',
                duration: AppMotion.contentDuration,
                child: qr != null
                    ? StudentCardQrCode(data: qr.payload)
                    : Center(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          // 앱이 가려져 QR을 지운 동안에는 실패로 보이지 않게 한다.
                          child: failure == null
                              ? Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const CircularProgressIndicator(),
                                    const SizedBox(height: 14),
                                    KeepWordsText(
                                      '학생증 QR을 준비하고 있어요.',
                                      textAlign: TextAlign.center,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: palette.textSecondary,
                                            height: 1.4,
                                          ),
                                    ),
                                  ],
                                )
                              : Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.error_outline_rounded,
                                      size: 32,
                                      color: colorScheme.error,
                                    ),
                                    const SizedBox(height: 10),
                                    KeepWordsText(
                                      failure.message,
                                      textAlign: TextAlign.center,
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(height: 1.45),
                                    ),
                                  ],
                                ),
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 8),
            if (qr != null) ...[
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        const TextSpan(text: '유효시간 '),
                        TextSpan(
                          text: '$_remainingSeconds초',
                          style: TextStyle(
                            color: colorScheme.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                    textAlign: TextAlign.center,
                  ),
                  TextButton.icon(
                    onPressed: _loading ? null : _loadQr,
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text('새로고침'),
                    style: TextButton.styleFrom(
                      foregroundColor: palette.textSecondary,
                      minimumSize: const Size(32, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.standard,
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      textStyle: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
              KeepWordsText(
                '시간이 끝나면 새 QR로 바뀌어요.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: palette.textSecondary,
                  height: 1.4,
                ),
              ),
            ],
            if (canRetry) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: PressScale(
                  child: FilledButton.icon(
                    onPressed: _loadQr,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('다시 시도'),
                  ),
                ),
              ),
            ],
            if (widget.sheetPresentation ||
                (failure != null && !failure.canRetry)) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: PressScale(
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: tonalButtonStyle(context),
                    child: const Text('닫기'),
                  ),
                ),
              ),
            ],
          ],
        );
        // 전체 폭 버튼이 없는 넓은 화면에서도 가운데에 놓는다.
        return SizedBox(width: double.infinity, child: content);
      },
    );
  }
}
