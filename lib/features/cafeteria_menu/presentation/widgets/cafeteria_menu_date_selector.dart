import 'package:material_ui/material_ui.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_segmented_selector.dart';
import 'package:hongik_ingan/features/cafeteria_menu/domain/cafeteria_menu.dart';

class CafeteriaMenuDateSelector extends StatelessWidget {
  const CafeteriaMenuDateSelector({
    super.key,
    required this.dates,
    required this.selectedDate,
    required this.onSelected,
  });

  final List<DateTime> dates;
  final DateTime selectedDate;
  final ValueChanged<DateTime> onSelected;

  @override
  Widget build(BuildContext context) {
    final selected = dates.firstWhere(
      (date) => MenuDateRange.isSameDate(date, selectedDate),
      orElse: () => dates.first,
    );

    return Semantics(
      container: true,
      label: '요일 선택',
      child: AppSegmentedSelector<DateTime>(
        items: dates,
        selectedItem: selected,
        labelOf: MenuDateRange.weekdayLabel,
        onSelected: onSelected,
        height: 36,
        fontSize: 14,
      ),
    );
  }
}
