import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:hongik_ingan/core/theme/color.dart';

import '../../application/seat_assignment_provider.dart';

/// Collapsed-by-default developer panel for testing the seat assignment UI and
/// Android `AlarmManager` expiry reminder flow in debug builds only.
class SeatAssignmentDebugPanel extends ConsumerStatefulWidget {
  const SeatAssignmentDebugPanel({super.key});

  @override
  ConsumerState<SeatAssignmentDebugPanel> createState() =>
      _SeatAssignmentDebugPanelState();
}

class _SeatAssignmentDebugPanelState
    extends ConsumerState<SeatAssignmentDebugPanel> {
  bool _expanded = false;
  bool _running = false;
  String? _statusMessage;

  Future<void> _runTest({required bool expectOccupied}) async {
    if (_running) return;
    setState(() {
      _running = true;
      _statusMessage = '실제 열람실 좌석을 찾고 있어요...';
    });
    final message = await ref
        .read(seatAssignmentProvider.notifier)
        .debugScheduleTestReminder(expectOccupied: expectOccupied);
    if (!mounted) return;
    setState(() {
      _running = false;
      _statusMessage = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = theme.extension<HongikPalette>() ?? HongikPalette.light;

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectionContainer.disabled(
            child: TextButton.icon(
              key: const ValueKey('seat-debug-toggle'),
              onPressed: () => setState(() => _expanded = !_expanded),
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                foregroundColor: palette.textSecondary,
                textStyle: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
              ),
              icon: Icon(
                _expanded
                    ? Icons.keyboard_arrow_up_rounded
                    : Icons.keyboard_arrow_down_rounded,
                size: 16,
              ),
              label: const Text('개발용 알림 테스트'),
            ),
          ),
          if (_expanded) ...[
            const SizedBox(height: 4),
            SelectionContainer.disabled(
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  OutlinedButton(
                    key: const ValueKey('seat-debug-preview-button'),
                    onPressed: _running
                        ? null
                        : () => unawaited(
                            ref
                                .read(seatAssignmentProvider.notifier)
                                .debugLoadPreviewAssignment(),
                          ),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      textStyle: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 12,
                      ),
                    ),
                    child: const Text('배정 UI 미리보기'),
                  ),
                  OutlinedButton(
                    key: const ValueKey('seat-debug-occupied-button'),
                    onPressed: _running
                        ? null
                        : () => unawaited(_runTest(expectOccupied: true)),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      textStyle: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 12,
                      ),
                    ),
                    child: const Text('5초 뒤 알림 (사용 중)'),
                  ),
                  OutlinedButton(
                    key: const ValueKey('seat-debug-empty-button'),
                    onPressed: _running
                        ? null
                        : () => unawaited(_runTest(expectOccupied: false)),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      textStyle: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 12,
                      ),
                    ),
                    child: const Text('5초 뒤 억제 (빈 좌석)'),
                  ),
                ],
              ),
            ),
            if (_statusMessage != null && _statusMessage!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                _statusMessage!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: palette.textSecondary,
                  height: 1.4,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
