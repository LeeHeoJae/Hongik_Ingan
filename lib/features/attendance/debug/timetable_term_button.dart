import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../application/timetable_provider.dart';
import '../domain/timetable_term.dart';

/// 방학에도 시간표를 확인할 수 있도록 학기를 고르는 개발용 버튼.
class TimetableTermButton extends ConsumerWidget {
  const TimetableTermButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(debugTimetableTermProvider);
    final colorScheme = Theme.of(context).colorScheme;
    return Material(
      color: selected == null
          ? colorScheme.surfaceContainerHigh
          : colorScheme.primary,
      shape: const CircleBorder(),
      child: SizedBox.square(
        dimension: 44,
        child: PopupMenuButton<TimetableTerm?>(
          key: const ValueKey('timetable-term-button'),
          tooltip: selected == null
              ? '시간표 학기 선택'
              : '${selected.label} 시간표 표시 중',
          padding: EdgeInsets.zero,
          iconSize: 20,
          icon: Icon(
            Icons.calendar_month_rounded,
            color: selected == null
                ? colorScheme.onSurfaceVariant
                : colorScheme.onPrimary,
          ),
          // null 값은 선택으로 전달되지 않으므로 항목의 onTap으로 처리한다.
          itemBuilder: (context) => [
            for (final term in [null, ...TimetableTerm.values])
              CheckedPopupMenuItem(
                value: term,
                checked: term == selected,
                onTap: () =>
                    ref.read(debugTimetableTermProvider.notifier).select(term),
                child: Text(term?.label ?? '기본(자동)'),
              ),
          ],
        ),
      ),
    );
  }
}
