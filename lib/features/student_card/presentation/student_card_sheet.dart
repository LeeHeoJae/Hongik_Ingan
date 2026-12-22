import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:hongik_ingan/core/presentation/widgets/app_dialog.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:hongik_ingan/features/home/application/home_controller.dart';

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

/// Shared notice rows explaining direct Heyoung requests and unofficial status
/// for both the student card QR modal and reading room seat assignment dialog.
class HeyoungNoticeRows extends StatelessWidget {
  const HeyoungNoticeRows({super.key, required this.privacyDetail});

  final String privacyDetail;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const AppDialogInfoRow(
          icon: Icons.info_outline_rounded,
          title: '비공식 연동 기능이에요',
          description:
              '학교나 신한은행이 제공하지 않는 기능이라 예고 없이 중단될 수 있어요. '
              '사용하면 공식 헤이영 앱의 로그인이 풀릴 수 있어요.',
        ),
        const SizedBox(height: 14),
        AppDialogInfoRow(
          icon: Icons.lock_outline_rounded,
          title: '기기에서 바로 요청해요',
          description:
              '학번과 비밀번호는 별도 중계 서버를 거치지 않고 기기에서 헤이영 서버로 직접 보내요. '
              '$privacyDetail',
        ),
      ],
    );
  }
}

Future<void> showStudentCardModal(BuildContext context, String userId) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final media = MediaQuery.of(context);
  final isSheet = media.size.width < 600;
  final content = UncontrolledProviderScope(
    container: container,
    child: StudentCardModalView(userId: userId, sheetPresentation: isSheet),
  );

  if (isSheet) {
    await showModalBottomSheet<void>(
      context: context,
      sheetAnimationStyle: media.disableAnimations
          ? AnimationStyle.noAnimation
          : null,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => SafeArea(top: false, child: content),
    );
  } else {
    await showAppDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        constraints: const BoxConstraints(maxWidth: 380),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        contentPadding: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        content: SizedBox(width: 380, child: content),
      ),
    );
  }

  final homeState = container.read(homeControllerProvider);
  if (homeState.isLoggedIn &&
      homeState.userId?.toUpperCase() == userId.toUpperCase()) {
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
                .read(homeControllerProvider.notifier)
                .resolveCurrentCredentials());
      if (!mounted || token != _requestToken) return;

      if (credentials == null ||
          credentials.$1.toUpperCase() != widget.userId.toUpperCase() ||
          credentials.$2.isEmpty) {
        throw const StudentCardFailure(
          kind: StudentCardFailureKind.credentialsRequired,
          message: '정보 저장을 켜고 다시 로그인해 주세요.',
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
              message: '모바일 학생증을 가져오지 못했어요.',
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
    ref.listen(homeControllerProvider, (previous, next) {
      final expectedId = widget.userId.toUpperCase();
      final nextId = next.userId?.toUpperCase();
      if (!next.isLoggedIn || nextId != expectedId) {
        _closeForAccountChange();
      }
    });

    final theme = Theme.of(context);
    final horizontalPadding = widget.sheetPresentation ? 20.0 : 24.0;
    final bottomPadding = widget.sheetPresentation ? 20.0 : 20.0;
    final topPadding = widget.sheetPresentation ? 4.0 : 20.0;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        topPadding,
        horizontalPadding,
        bottomPadding,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeader(theme),
          const SizedBox(height: 16),
          switch (_accepted) {
            null => const SizedBox(
              height: 220,
              child: Center(child: CircularProgressIndicator()),
            ),
            false => _buildNoticeContent(theme),
            true => _buildQrContent(theme),
          },
        ],
      ),
    );
  }

  Widget _buildHeader(ThemeData theme) {
    final colorScheme = theme.colorScheme;
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: colorScheme.primaryContainer,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            Icons.qr_code_2_rounded,
            size: 20,
            color: colorScheme.primary,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            '학생증 QR',
            style: theme.textTheme.titleLarge?.copyWith(
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (!widget.sheetPresentation)
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close_rounded),
            tooltip: '닫기',
          ),
      ],
    );
  }

  Widget _buildNoticeContent(ThemeData theme) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const HeyoungNoticeRows(privacyDetail: '앱을 내리거나 닫으면 표시된 QR을 바로 지워요.'),
        const SizedBox(height: 20),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          runSpacing: 8,
          children: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              style: TextButton.styleFrom(minimumSize: const Size(72, 44)),
              child: const Text('닫기'),
            ),
            FilledButton(
              onPressed: _acceptNotice,
              style: FilledButton.styleFrom(
                minimumSize: const Size(128, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const Text('동의하고 보기'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildQrContent(ThemeData theme) {
    final colorScheme = theme.colorScheme;
    final palette = theme.extension<HongikPalette>() ?? HongikPalette.light;
    final qr = _qr;
    final failure = _failure;

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxSide = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 240.0;
        final qrSize = math.min(240.0, math.max(160.0, maxSide));

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              widget.userId.toUpperCase(),
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 16),
            Container(
              width: qrSize,
              height: qrSize,
              decoration: BoxDecoration(
                color: qr != null ? Colors.white : palette.cardSurfaceMuted,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: palette.cardOutline),
              ),
              clipBehavior: Clip.antiAlias,
              child: qr != null
                  ? StudentCardQrCode(data: qr.payload)
                  : Center(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: _loading
                            ? Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const CircularProgressIndicator(),
                                  const SizedBox(height: 14),
                                  Text(
                                    '모바일 학생증을 준비하고 있어요.',
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodySmall?.copyWith(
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
                                    color: palette.brandRed,
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    failure?.message ?? '모바일 학생증을 가져오지 못했어요.',
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      height: 1.45,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),
            ),
            const SizedBox(height: 14),
            if (qr != null) ...[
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
              const SizedBox(height: 4),
              Text(
                '시간이 끝나면 새 QR로 바뀌어요.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: palette.textSecondary,
                  height: 1.4,
                ),
              ),
            ] else if (failure != null && !failure.canRetry) ...[
              Text(
                '홈 화면의 로그인 영역에서 정보 저장을 켜고 다시 로그인해 주세요.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: palette.textSecondary,
                  height: 1.4,
                ),
              ),
            ],
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: failure != null && failure.canRetry && !_loading
                  ? FilledButton.icon(
                      onPressed: _loadQr,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('다시 시도'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    )
                  : failure != null && !failure.canRetry
                  ? TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: TextButton.styleFrom(
                        minimumSize: const Size.fromHeight(44),
                      ),
                      child: const Text('닫기'),
                    )
                  : OutlinedButton.icon(
                      onPressed: _loading ? null : _loadQr,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('새로고침'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(44),
                        foregroundColor: palette.textSecondary,
                        side: BorderSide(color: palette.controlOutline),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
            ),
            if (widget.sheetPresentation &&
                (failure == null || failure.canRetry)) ...[
              const SizedBox(height: 4),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                style: TextButton.styleFrom(
                  minimumSize: const Size.fromHeight(44),
                ),
                child: const Text('닫기'),
              ),
            ],
          ],
        );
      },
    );
  }
}
