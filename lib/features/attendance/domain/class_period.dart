/// 주간 시간표의 한 교시.
class ClassPeriod {
  const ClassPeriod({
    required this.weekday,
    required this.period,
    required this.startMinute,
    required this.name,
    this.room,
  });

  /// [DateTime.monday]부터 [DateTime.sunday]까지.
  final int weekday;
  final int period;

  /// 자정부터 수업 시작까지의 분.
  final int startMinute;
  final String name;
  final String? room;

  Map<String, Object?> toJson() => {
    'weekday': weekday,
    'period': period,
    'startMinute': startMinute,
    'name': name,
    'room': room,
  };

  static ClassPeriod fromJson(Map<String, dynamic> json) => ClassPeriod(
    weekday: json['weekday'] as int,
    period: json['period'] as int,
    startMinute: json['startMinute'] as int,
    name: json['name'] as String,
    room: json['room'] as String?,
  );
}

const _periodMinutes = 50;
const _attendanceWindowMinutes = 5;

/// 교시 시작 전후 5분인지 여부. 연속 수업도 교시마다 출결한다.
bool isAttendanceWindow(List<ClassPeriod> periods, DateTime campusNow) {
  final seconds = campusNow.hour * 3600 + campusNow.minute * 60;
  final now = seconds + campusNow.second;
  return periods.any(
    (period) =>
        period.weekday == campusNow.weekday &&
        (now - period.startMinute * 60).abs() <= _attendanceWindowMinutes * 60,
  );
}

/// 지금이나 다음 수업 안내. 화면에서는 배지와 [name] 아래에 시간·강의실을 표시한다.
class ClassSchedule {
  const ClassSchedule({
    required this.when,
    required this.name,
    this.time,
    this.room,
  });

  final String when;
  final String? time;
  final String name;
  final String? room;

  String get label => [when, name, ?time, ?room].join(' · ');

  @override
  bool operator ==(Object other) =>
      other is ClassSchedule && label == other.label;

  @override
  int get hashCode => label.hashCode;
}

/// 오늘 진행 중인 수업이나 남은 다음 수업을 안내한다. 오늘 수업이 끝나면 null.
ClassSchedule? classScheduleFor(List<ClassPeriod> periods, DateTime campusNow) {
  final today =
      periods.where((period) => period.weekday == campusNow.weekday).toList()
        ..sort((a, b) => a.startMinute - b.startMinute);
  if (today.isEmpty) return null;
  final now = campusNow.hour * 60 + campusNow.minute;

  for (var index = 0; index < today.length; index++) {
    final first = today[index];
    // 같은 과목의 연속 교시는 한 수업으로 본다.
    var last = first;
    while (index + 1 < today.length &&
        today[index + 1].name == first.name &&
        today[index + 1].period == last.period + 1) {
      last = today[++index];
    }
    if (now < first.startMinute) {
      return ClassSchedule(
        when: '다음',
        name: first.name,
        time: _timeRange(first, last),
        room: first.room,
      );
    }
    if (now < last.startMinute + _periodMinutes) {
      return ClassSchedule(
        when: '지금',
        name: first.name,
        time: _timeRange(first, last),
        room: first.room,
      );
    }
  }
  return null;
}

String _timeRange(ClassPeriod first, ClassPeriod last) =>
    '${_formatMinute(first.startMinute)}~'
    '${_formatMinute(last.startMinute + _periodMinutes)}';

String _formatMinute(int totalMinutes) =>
    '${totalMinutes ~/ 60}:${(totalMinutes % 60).toString().padLeft(2, '0')}';
