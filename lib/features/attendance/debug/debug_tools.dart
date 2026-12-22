import 'package:material_ui/material_ui.dart';
import 'package:hongik_ingan/core/presentation/widgets/debug_build_badge.dart';

import 'attendance_test_controls.dart';
import 'timetable_term_button.dart';

/// DEBUG 버전 표시를 누르면 그 위에 개발용 버튼을 펼친다.
class DebugTools extends StatefulWidget {
  const DebugTools({super.key});

  @override
  State<DebugTools> createState() => _DebugToolsState();
}

class _DebugToolsState extends State<DebugTools> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (_open) ...const [
          TimetableTermButton(),
          SizedBox(height: 8),
          AttendanceTestControls(),
          SizedBox(height: 8),
        ],
        InkWell(
          key: const ValueKey('debug-tools-toggle'),
          borderRadius: BorderRadius.circular(8),
          onTap: () => setState(() => _open = !_open),
          child: const DebugBuildBadge(),
        ),
      ],
    );
  }
}
