import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_dialog.dart';
import 'package:hongik_ingan/core/presentation/widgets/press_scale.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:hongik_ingan/core/theme/theme.dart';

import 'home_attendance_density.dart';

part 'login_form_fields.dart';

Widget _loginFocusOrder(double order, Widget child) =>
    FocusTraversalOrder(order: NumericFocusOrder(order), child: child);

class LoginForm extends StatefulWidget {
  final TextEditingController idController;
  final TextEditingController pwController;
  final VoidCallback? onCredentialsChanged;
  final bool isLoading;
  final bool rememberMe;
  final bool autoLogin;
  final ValueChanged<bool> onRememberMeChanged;
  final ValueChanged<bool> onAutoLoginChanged;
  final VoidCallback onLogin;
  final Widget Function(Widget content, Widget action)? layoutBuilder;
  final Widget Function(List<Widget> fields, Widget action)?
  presentationBuilder;

  const LoginForm({
    super.key,
    required this.idController,
    required this.pwController,
    this.onCredentialsChanged,
    required this.isLoading,
    required this.rememberMe,
    required this.autoLogin,
    required this.onRememberMeChanged,
    required this.onAutoLoginChanged,
    required this.onLogin,
    this.layoutBuilder,
    this.presentationBuilder,
  });

  static bool handleScrollMetrics(ScrollMetricsNotification notification) {
    if (notification.metrics.axis == Axis.vertical) {
      FocusManager.instance.primaryFocus?.context
          ?.findAncestorStateOfType<_LoginFormState>()
          ?._scheduleReveal();
    }
    return false;
  }

  @override
  State<LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends State<LoginForm> {
  final FocusNode _idFocusNode = FocusNode();
  final FocusNode _passwordFocusNode = FocusNode();
  final _idFieldKey = GlobalKey();
  final _passwordFieldKey = GlobalKey();
  bool _submitScheduled = false;
  bool _revealScheduled = false;
  ScrollPosition? _revealPosition;
  double? _revealTarget;

  @override
  void initState() {
    super.initState();
    _idFocusNode.addListener(_scheduleReveal);
    _passwordFocusNode.addListener(_scheduleReveal);
  }

  void _scheduleReveal() {
    if (_revealScheduled ||
        (!_idFocusNode.hasFocus && !_passwordFocusNode.hasFocus)) {
      return;
    }
    _revealScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _revealScheduled = false;
      if (!mounted) return;
      final focusedKey = _idFocusNode.hasFocus
          ? _idFieldKey
          : _passwordFocusNode.hasFocus
          ? _passwordFieldKey
          : null;
      final fieldContext = focusedKey?.currentContext;
      if (fieldContext == null) return;
      final scrollable = Scrollable.maybeOf(fieldContext, axis: Axis.vertical);
      final viewport = scrollable?.context.findRenderObject();
      final id = _idFieldKey.currentContext?.findRenderObject();
      final password = _passwordFieldKey.currentContext?.findRenderObject();
      if (scrollable == null ||
          viewport is! RenderBox ||
          id is! RenderBox ||
          password is! RenderBox ||
          !viewport.hasSize ||
          !id.hasSize ||
          !password.hasSize) {
        return;
      }
      Rect bounds(RenderBox box) => Rect.fromPoints(
        box.localToGlobal(Offset.zero),
        box.localToGlobal(box.size.bottomRight(Offset.zero)),
      );
      final visible = bounds(viewport);
      // Leave room for the touch selection handle as well as the field border.
      Rect padded(Rect rect) =>
          Rect.fromLTRB(rect.left, rect.top - 8, rect.right, rect.bottom + 24);
      final pair = padded(bounds(id).expandToInclude(bounds(password)));
      final focusedBox = fieldContext.findRenderObject();
      if (focusedBox is! RenderBox || !focusedBox.hasSize) return;
      final focusedRect = bounds(focusedBox);
      final focused = padded(focusedRect);
      final target = pair.height <= visible.height
          ? pair
          : focused.height <= visible.height
          ? focused
          : focusedRect;
      final delta = target.bottom > visible.bottom
          ? target.bottom - visible.bottom
          : target.top < visible.top
          ? target.top - visible.top
          : 0.0;
      final position = scrollable.position;
      final offset = (position.pixels + delta).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      );
      if ((offset - position.pixels).abs() <= 0.5) return;
      if (MediaQuery.disableAnimationsOf(context)) {
        position.jumpTo(offset);
        return;
      }
      if (identical(position, _revealPosition) &&
          _revealTarget != null &&
          (offset - _revealTarget!).abs() <= 0.5 &&
          position.isScrollingNotifier.value) {
        return;
      }
      _revealPosition = position;
      _revealTarget = offset;
      position.animateTo(
        offset,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    _idFocusNode.dispose();
    _passwordFocusNode.dispose();
    super.dispose();
  }

  void _submitLogin() {
    if (widget.isLoading || _submitScheduled) return;
    // Loading reaches this widget on the next build; guard intervening actions.
    _submitScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _submitScheduled = false;
    });
    FocusManager.instance.primaryFocus?.unfocus();
    widget.onLogin();
  }

  Future<void> _showCredentialInfo() {
    final platformMessage = kIsWeb
        ? '로그인할 때 개발자의 중계 서버를 거치지만, 서버에 저장하지 않아요. 정보 저장을 켜면 이 브라우저에만 보관해요.'
        : '정보 저장을 켜면 기기의 보안 저장소에 보관해요.';

    return showAppDialog<void>(
      context: context,
      builder: (context) => AppDialog(
        title: const Text('로그인 정보 처리 안내'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppDialogInfoRow(title: '로그인 정보', description: platformMessage),
            const SizedBox(height: 14),
            const AppDialogInfoRow(
              title: '위치 정보',
              description: kIsWeb
                  ? '위치 권한을 허용하면 위치를 자동으로 확인해 학교까지의 거리를 보여줘요. 출결 번호를 제출할 때만 중계 서버를 거쳐 학교 서버로 보내고, 저장하지 않아요.'
                  : '위치 권한을 허용하면 위치를 자동으로 확인해 학교까지의 거리를 보여줘요. 출결 번호를 제출할 때만 학교 서버로 보내고, 저장하지 않아요.',
            ),
            const SizedBox(height: 14),
            const AppDialogInfoRow(
              title: '자동 로그인',
              description: '공용 기기에서는 사용하지 마세요.',
            ),
          ],
        ),
        action: FilledButton(
          style: tonalButtonStyle(context),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('닫기'),
        ),
      ),
    );
  }

  Widget _buildCheckboxTile({
    required String label,
    required bool value,
    required ValueChanged<bool?> onChanged,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final palette =
        Theme.of(context).extension<HongikPalette>() ?? HongikPalette.light;

    return MergeSemantics(
      child: InkWell(
        onTap: () => onChanged(!value),
        enableFeedback: false,
        borderRadius: BorderRadius.circular(8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 32),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 20,
                  height: 20,
                  child: ExcludeFocus(
                    child: Checkbox(
                      value: value,
                      onChanged: onChanged,
                      activeColor: colorScheme.primary,
                      checkColor: colorScheme.onPrimary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(4),
                      ),
                      side: BorderSide(
                        color: palette.controlOutline,
                        width: 1.5,
                      ),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.3,
                    color: value ? colorScheme.primary : palette.textSecondary,
                    fontWeight: value ? FontWeight.w600 : FontWeight.normal,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final palette =
        Theme.of(context).extension<HongikPalette>() ?? HongikPalette.light;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return FocusTraversalGroup(
      policy: OrderedTraversalPolicy(),
      child: AutofillGroup(
        child: Builder(
          builder: (context) {
            final idField = TextField(
              key: _idFieldKey,
              controller: widget.idController,
              focusNode: _idFocusNode,
              readOnly: widget.isLoading,
              keyboardType: TextInputType.text,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              enableSuggestions: false,
              autofillHints: const [AutofillHints.username],
              textInputAction: TextInputAction.next,
              onChanged: (_) => widget.onCredentialsChanged?.call(),
              onSubmitted: (_) => _passwordFocusNode.requestFocus(),
              style: TextStyle(color: colorScheme.onSurface),
              decoration: InputDecoration(
                labelText: '학번',
                labelStyle: TextStyle(color: palette.textSecondary),
                prefixIcon: Icon(
                  Icons.badge_outlined,
                  color: palette.textSecondary,
                ),
                suffixIcon: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: widget.idController,
                  builder: (context, value, child) {
                    if (value.text.isEmpty) {
                      return const SizedBox.shrink();
                    }
                    return _loginFocusOrder(
                      4,
                      IconButton(
                        icon: Icon(
                          Icons.cancel,
                          semanticLabel: '학번 지우기',
                          size: 20,
                          color: palette.textSecondary.withValues(alpha: 0.72),
                        ),
                        onPressed: widget.isLoading
                            ? null
                            : () {
                                widget.idController.clear();
                                widget.onCredentialsChanged?.call();
                              },
                      ),
                    );
                  },
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: palette.controlOutline),
                ),
              ),
            );
            final passwordField = _PasswordTextField(
              key: _passwordFieldKey,
              controller: widget.pwController,
              focusNode: _passwordFocusNode,
              isLoading: widget.isLoading,
              onChanged: widget.onCredentialsChanged,
              onSubmitted: _submitLogin,
            );

            final fields = <Widget>[
              _loginFocusOrder(1, idField),
              _loginFocusOrder(2, passwordField),
              _loginFocusOrder(
                7,
                Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _buildCheckboxTile(
                        label: '정보 저장',
                        value: widget.rememberMe,
                        onChanged: (val) {
                          if (val != null && val != widget.rememberMe) {
                            widget.onRememberMeChanged(val);
                          }
                        },
                      ),
                      _buildCheckboxTile(
                        label: '자동 로그인',
                        value: widget.autoLogin,
                        onChanged: (val) {
                          if (val != null && val != widget.autoLogin) {
                            widget.onAutoLoginChanged(val);
                          }
                        },
                      ),
                      TextButton.icon(
                        onPressed: _showCredentialInfo,
                        icon: const Icon(Icons.lock_outline_rounded, size: 14),
                        label: const Text('로그인 정보 처리 안내'),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          minimumSize: const Size(32, 32),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.standard,
                          textStyle: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                fontSize: 13,
                                height: 1.3,
                                fontWeight: FontWeight.w500,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ];
            final action = _loginFocusOrder(
              3,
              SizedBox(
                width: double.infinity,
                child: PressScale(
                  child: ElevatedButton(
                    onPressed: widget.isLoading ? null : _submitLogin,
                    style: ElevatedButton.styleFrom(enableFeedback: false),
                    child: AnimatedSwitcher(
                      duration: reduceMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 200),
                      child: widget.isLoading
                          ? Row(
                              key: const ValueKey('loading'),
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                ExcludeSemantics(
                                  child: SizedBox(
                                    width: 24,
                                    height: 24,
                                    child: CircularProgressIndicator(
                                      color:
                                          Theme.of(context)
                                              .elevatedButtonTheme
                                              .style
                                              ?.foregroundColor
                                              ?.resolve({
                                                WidgetState.disabled,
                                              }) ??
                                          colorScheme.onSurface.withValues(
                                            alpha: 0.38,
                                          ),
                                      strokeWidth: 2,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const Flexible(
                                  child: Text(
                                    '로그인 중',
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              ],
                            )
                          : const Text('통합 로그인'),
                    ),
                  ),
                ),
              ),
            );
            if (widget.presentationBuilder != null) {
              return widget.presentationBuilder!(fields, action);
            }
            final density = HomeAttendanceDensityScope.of(context);
            final content = Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                fields[0],
                SizedBox(height: density.sectionGap),
                fields[1],
                SizedBox(height: density.contentGap),
                fields[2],
              ],
            );
            if (widget.layoutBuilder != null) {
              return widget.layoutBuilder!(content, action);
            }
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [content, const SizedBox(height: 8), action],
            );
          },
        ),
      ),
    );
  }
}
