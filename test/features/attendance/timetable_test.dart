import 'package:flutter_test/flutter_test.dart';
import 'package:hongik_ingan/features/attendance/data/timetable_service.dart';
import 'package:hongik_ingan/features/attendance/domain/class_period.dart';
import 'package:hongik_ingan/features/attendance/domain/timetable_term.dart';
import 'package:shared_preferences/shared_preferences.dart';

// 학교 시간표 페이지의 구조를 따른 예시.
const _grid = '''
<h4>2026학년도 2학기 수강신청현황</h4>
<table>
  <tr><th>교시</th><th>월요일</th><th>화요일</th></tr>
  <tr><td>2교시<br>(10:00)</td><td></td>
    <td>자료구조<span class="red bold">(*)</span><br>(T101)</td></tr>
  <tr><td>3교시<br>(11:00)</td><td>&nbsp;</td>
    <td>자료구조<span class="red bold"></span><br>(T101)</td></tr>
  <tr><td>6교시<br>(14:00)</td>
    <td><a href="#"><b>운영체제</b></a><br>(C)<br>(K201)</td><td></td></tr>
</table>''';

// 2026-12-21은 월요일이다.
DateTime _monday(int hour, int minute, [int second = 0]) =>
    DateTime.utc(2026, 12, 21, hour, minute, second);
DateTime _tuesday(int hour, int minute, [int second = 0]) =>
    DateTime.utc(2026, 12, 22, hour, minute, second);

void main() {
  final periods = TimetableService.parse(_grid);

  test('시간표 표에서 요일·교시·시작 시각·강의실을 읽는다', () {
    expect(
      periods.map((p) => (p.weekday, p.period, p.startMinute, p.name, p.room)),
      [
        (DateTime.tuesday, 2, 600, '자료구조', 'T101'),
        (DateTime.tuesday, 3, 660, '자료구조', 'T101'),
        (DateTime.monday, 6, 840, '운영체제', 'K201'),
      ],
    );
  });

  test('강의실 없이 과목 표시만 있는 칸은 강의실로 읽지 않는다', () {
    final parsed = TimetableService.parse(
      '<table><tr><th>교시</th><th>월요일</th></tr>'
      '<tr><td>7교시<br>(15:00)</td>'
      '<td>채플<span class="red bold">(*)</span></td></tr></table>',
    );
    expect(parsed.single.name, '채플');
    expect(parsed.single.room, isNull);
  });

  test('로그인 안내 페이지는 시간표로 읽지 않는다', () {
    expect(
      () => TimetableService.parse("<script>alert('통합로그인 후');</script>"),
      throwsFormatException,
    );
  });

  test('연속 수업도 교시마다 시작 전후 5분을 출결 시간대로 본다', () {
    for (final time in [
      _tuesday(9, 55),
      _tuesday(10, 5),
      _tuesday(10, 55),
      _tuesday(11, 5),
    ]) {
      expect(isAttendanceWindow(periods, time), isTrue, reason: '$time');
    }
    for (final time in [
      _tuesday(9, 54, 59),
      _tuesday(10, 5, 1),
      _monday(10, 0),
    ]) {
      expect(isAttendanceWindow(periods, time), isFalse, reason: '$time');
    }
  });

  test('진행 중인 수업이나 다음 수업을 안내한다', () {
    expect(
      classScheduleFor(periods, _tuesday(11, 49))?.label,
      '지금 · 자료구조 · 10:00~11:50 · T101',
    );
    expect(
      classScheduleFor(periods, _monday(9, 0))?.label,
      '다음 · 운영체제 · 14:00~14:50 · K201',
    );
    expect(
      classScheduleFor(periods, _monday(15, 0))?.label,
      '다음 · 자료구조 · 내일 10:00~11:50 · T101',
    );
    expect(
      classScheduleFor(periods, _tuesday(11, 50))?.label,
      '다음 · 운영체제 · 월요일 14:00~14:50 · K201',
    );
    expect(
      classScheduleFor([periods.last], _monday(15, 0))?.label,
      '다음 · 운영체제 · 월요일 14:00~14:50 · K201',
    );
    expect(classScheduleFor(const [], _monday(9, 0)), isNull);
  });

  test('학교 제목으로 어느 학기의 시간표인지 구분한다', () {
    const title = '2026학년도 2학기 수강신청현황';
    expect(TimetableTerm.values.where((term) => term.isShownIn(title)), [
      TimetableTerm.second,
    ]);
    expect(TimetableTerm.winter.isShownIn('2026학년도 동계계절학기'), isTrue);
    expect(TimetableTerm.summer.isShownIn('2026학년도 하계계절학기'), isTrue);
  });

  test('학번별로 저장하고 다시 읽는다', () async {
    SharedPreferences.setMockInitialValues({});
    await TimetableService.save('C000000', '2026-12-21', periods);

    final restored = await TimetableService.load('C000000');
    expect(restored?.date, '2026-12-21');
    expect(
      restored?.periods.map((p) => p.toJson()),
      periods.map((p) => p.toJson()),
    );
    expect(await TimetableService.load('c000000'), isNotNull);
    expect(await TimetableService.load('C111111'), isNull);
  });
}
