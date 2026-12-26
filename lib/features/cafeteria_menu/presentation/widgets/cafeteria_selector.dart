import 'package:material_ui/material_ui.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_segmented_selector.dart';
import 'package:hongik_ingan/features/cafeteria_menu/domain/cafeteria_menu.dart';
import 'package:hongik_ingan/features/cafeteria_menu/presentation/cafeteria_menu_display_formatter.dart';

class CafeteriaSelector extends StatelessWidget {
  const CafeteriaSelector({
    super.key,
    required this.cafeterias,
    required this.selectedName,
    required this.onSelected,
  });

  final List<CafeteriaMenu> cafeterias;
  final String? selectedName;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final ordered = CafeteriaMenuDisplayFormatter.orderedCafeterias(cafeterias);
    final selected = ordered.firstWhere(
      (cafeteria) => cafeteria.name == selectedName,
      orElse: () => ordered.first,
    );

    return Semantics(
      container: true,
      label: '식당 선택',
      child: AppSegmentedSelector<CafeteriaMenu>(
        items: ordered,
        selectedItem: selected,
        labelOf: (cafeteria) =>
            CafeteriaMenuDisplayFormatter.shortCafeteriaName(cafeteria.name),
        onSelected: (cafeteria) => onSelected(cafeteria.name),
        height: 38,
        fontSize: 13,
      ),
    );
  }
}
