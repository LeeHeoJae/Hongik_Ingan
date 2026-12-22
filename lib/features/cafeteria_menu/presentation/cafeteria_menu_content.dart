import 'package:material_ui/material_ui.dart';
import 'package:hongik_ingan/core/haptics/app_haptics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hongik_ingan/core/presentation/widgets/compact_warning_icon.dart';
import 'package:hongik_ingan/core/presentation/widgets/content_state_message.dart';
import 'package:hongik_ingan/features/cafeteria_menu/application/cafeteria_menu_controller.dart';
import 'package:hongik_ingan/features/cafeteria_menu/domain/cafeteria_menu.dart';
import 'package:hongik_ingan/features/cafeteria_menu/presentation/widgets/cafeteria_selector.dart';
import 'package:hongik_ingan/features/cafeteria_menu/presentation/widgets/cafeteria_menu_date_selector.dart';
import 'package:hongik_ingan/features/cafeteria_menu/presentation/widgets/cafeteria_menu_section.dart';

class CafeteriaMenuContent extends ConsumerWidget {
  const CafeteriaMenuContent({super.key, this.naturalHeight = false});

  final bool naturalHeight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(cafeteriaMenuControllerProvider);
    final controller = ref.read(cafeteriaMenuControllerProvider.notifier);
    final menu = state.selectedMenu;
    final cafeteria = state.selectedCafeteria;
    final hasMenu =
        menu?.status == MenuDayStatus.loaded && cafeteria?.hasMenu == true;
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final sideBySide = constraints.maxWidth >= 448 * scale;
        final dateWidth = sideBySide ? 232 * scale : constraints.maxWidth;
        final cafeteriaWidth = sideBySide ? 208 * scale : constraints.maxWidth;
        final content = Column(
          key: const ValueKey('menu-detail-content'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (state.baseDate.weekday >= DateTime.saturday) ...[
              Text(
                '${state.isShowingCurrentWeek ? '이번 주' : '다음 주'} · '
                '${MenuDateRange.monthDayLabel(state.dates.first)} ~ '
                '${MenuDateRange.monthDayLabel(state.dates.last)}',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              if (state.isShowingCurrentWeek)
                Text(
                  '다음 주 식단이 아직 공개되지 않아 이번 주 식단을 보여드려요.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              const SizedBox(height: 8),
            ],
            SelectionContainer.disabled(
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: dateWidth,
                    child: CafeteriaMenuDateSelector(
                      dates: state.dates,
                      selectedDate: state.selectedDate,
                      onSelected: controller.selectDate,
                    ),
                  ),
                  if (_shouldShowCafeteriaSelector(menu))
                    SizedBox(
                      width: cafeteriaWidth,
                      child: CafeteriaSelector(
                        cafeterias: menu!.cafeterias,
                        selectedName: cafeteria?.name,
                        onSelected: controller.selectCafeteria,
                      ),
                    ),
                  if (menu?.refreshError != null)
                    CompactWarningIcon(
                      message: '새 메뉴를 불러오지 못해 이전 정보를 보여드려요. 눌러서 다시 시도해요.',
                      semanticLabel: '새 메뉴를 불러오지 못해 이전 정보를 보여드려요. 다시 시도',
                      onRetry: () {
                        final selectedDate = state.selectedDate;
                        AppHaptics.instance.runAction(
                          () async {
                            await controller.refresh();
                            if (!context.mounted) return;
                            final updated = ref
                                .read(cafeteriaMenuControllerProvider)
                                .selectedMenu;
                            if (updated?.refreshError != null &&
                                MenuDateRange.isSameDate(
                                  updated!.date,
                                  selectedDate,
                                )) {
                              ScaffoldMessenger.maybeOf(context)
                                ?..hideCurrentSnackBar()
                                ..showSnackBar(
                                  const SnackBar(
                                    content: Text('새 메뉴를 불러오지 못했어요.'),
                                  ),
                                );
                            }
                          },
                          isCurrent: () =>
                              context.mounted &&
                              MenuDateRange.isSameDate(
                                ref
                                    .read(cafeteriaMenuControllerProvider)
                                    .selectedDate,
                                selectedDate,
                              ),
                          hasError: () =>
                              ref
                                  .read(cafeteriaMenuControllerProvider)
                                  .selectedMenu
                                  ?.refreshError !=
                              null,
                        );
                      },
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            if (cafeteria != null && !_shouldShowCafeteriaSelector(menu)) ...[
              Text(
                cafeteria.name,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
            ],
            KeyedSubtree(
              key: hasMenu
                  ? const ValueKey('menu-results')
                  : const ValueKey('menu-compact-state'),
              child: hasMenu
                  ? CafeteriaMenuSection(
                      cafeteria: cafeteria!,
                      voteDate: state.selectedDate,
                    )
                  : SelectionContainer.disabled(
                      child: _buildCompactStatus(
                        context,
                        ref,
                        state,
                        controller,
                      ),
                    ),
            ),
          ],
        );
        return naturalHeight
            ? content
            : SingleChildScrollView(
                key: const PageStorageKey('menu-detail-scroll'),
                child: content,
              );
      },
    );
  }

  Widget _buildCompactStatus(
    BuildContext context,
    WidgetRef ref,
    CafeteriaMenuState state,
    CafeteriaMenuController controller,
  ) {
    final menu = state.selectedMenu;
    final cafeteria = state.selectedCafeteria;
    final isLoading = state.isLoading && menu == null;
    late final IconData icon;
    late final String title;
    late final String message;
    late final String? actionLabel;
    var isError = false;

    if (isLoading) {
      icon = Icons.restaurant_menu_rounded;
      title = '메뉴 확인 중';
      message = '선택한 날짜의 메뉴를 확인하고 있어요.';
      actionLabel = null;
    } else if (menu == null && state.error != null) {
      icon = Icons.wifi_off_rounded;
      title = '식당 메뉴를 불러오지 못했어요';
      message = state.error!;
      actionLabel = '다시 시도';
      isError = true;
    } else if (menu == null) {
      icon = Icons.restaurant_rounded;
      title = '메뉴 정보를 아직 불러오지 못했어요';
      message = '새로고침해 다시 확인해 주세요.';
      actionLabel = '새로고침';
    } else if (menu.status == MenuDayStatus.networkError) {
      icon = Icons.wifi_off_rounded;
      title = '식당 메뉴를 불러오지 못했어요';
      message = menu.message ?? '식당 메뉴 페이지에 연결할 수 없어요.';
      actionLabel = '다시 시도';
      isError = true;
    } else if (menu.status == MenuDayStatus.parseFailed) {
      icon = Icons.error_outline_rounded;
      title = '메뉴를 읽지 못했어요';
      message = menu.message ?? '식당 메뉴 페이지 형식이 변경됐을 수 있어요.';
      actionLabel = '다시 시도';
      isError = true;
    } else if (!menu.hasMenu) {
      icon = Icons.no_food_rounded;
      title = menu.message != null ? '운영하지 않는 날이에요' : '등록된 메뉴가 없어요';
      message = menu.message ?? '선택한 날짜에 등록된 식단 정보가 없어요.';
      actionLabel = '새로고침';
    } else if (cafeteria == null) {
      icon = Icons.storefront_rounded;
      title = '식당 정보가 없어요';
      message = '선택한 날짜에 표시할 식당 정보가 없어요.';
      actionLabel = '새로고침';
    } else {
      icon = Icons.no_food_rounded;
      title = '선택한 식당의 메뉴가 없어요';
      message = '다른 식당을 선택하거나 새로고침해 주세요.';
      actionLabel = '새로고침';
    }

    return CompactContentStateMessage(
      icon: icon,
      title: title,
      message: message,
      isLoading: isLoading,
      tone: isError ? ContentStateTone.error : ContentStateTone.neutral,
      actionLabel: actionLabel,
      onAction: () => AppHaptics.instance.runAction(
        controller.refresh,
        isCurrent: () => context.mounted,
        hasError: () =>
            ref.read(cafeteriaMenuControllerProvider).hasSelectedError,
      ),
    );
  }

  bool _shouldShowCafeteriaSelector(DailyMenu? menu) {
    return menu != null &&
        menu.status == MenuDayStatus.loaded &&
        menu.cafeterias.length > 1;
  }
}
