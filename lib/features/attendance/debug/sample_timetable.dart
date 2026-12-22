import '../domain/class_period.dart';
import '../domain/timetable_term.dart';

/// 학교가 [term]의 시간표를 주지 않을 때 화면을 확인하는 예시. 월~금이 같다.
List<ClassPeriod> sampleTimetable(TimetableTerm term) => [
  for (var weekday = DateTime.monday; weekday <= DateTime.friday; weekday++)
    for (final (period, course)
        in term.seasonal
            ? const [(1, '계절 수업'), (2, '계절 수업'), (3, '계절 수업')]
            : const [(2, '자료구조'), (3, '자료구조'), (6, '운영체제')])
      ClassPeriod(
        weekday: weekday,
        period: period,
        // 학교 시간표는 1교시가 9:00이고 한 시간 간격이다.
        startMinute: (8 + period) * 60,
        name: '${term.label} 예시 $course',
        room: 'T101',
      ),
];
