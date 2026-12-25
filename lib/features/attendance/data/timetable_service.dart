import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;
import 'package:hongik_ingan/core/network/school_request_options.dart';
import 'package:hongik_ingan/core/network/school_transport.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/class_period.dart';
import '../domain/timetable_term.dart';

/// 클래스넷의 개인 주간 시간표를 조회하고 학번별로 보관한다.
class TimetableService {
  const TimetableService(this._transport);

  final SchoolHttpTransport _transport;

  static const _base = 'https://cn.hongik.ac.kr/stud';

  static const _regularPage = 'C/02000/02040.jsp';
  static const _seasonalPage = 'C/03000/03040.jsp';

  /// 학교가 보여주는 정규학기 시간표.
  Future<List<ClassPeriod>> fetch() async => parse(await _get(_regularPage));

  /// [term]의 시간표. 학교가 지금 그 학기를 보여주지 않으면 null이다.
  Future<List<ClassPeriod>?> fetchTerm(TimetableTerm term) async {
    final body = await _get(term.seasonal ? _seasonalPage : _regularPage);
    final text = html.parse(body).body?.text ?? '';
    return term.isShownIn(text) ? parse(body) : null;
  }

  Future<String> _get(String page) async {
    final response = await _transport.get<String>(
      '$_base/$page',
      options: const SchoolRequestOptions(
        timeoutProfile: NetworkTimeoutProfile.lectureFetch,
        responseType: ResponseType.plain,
        headers: {'Referer': '$_base/include/main.jsp'},
        allowProxyRetry: false,
      ),
    );
    return response.data ?? '';
  }

  // 한 행의 첫 칸에 교시와 시작 시각이 함께 있다. 예: `1교시 09:00`
  static final _periodLabel = RegExp(r'(\d+)\s*교시\D*(\d{1,2}):(\d{2})');
  // `(*)` 같은 과목 표시는 강의실이 아니다.
  static final _roomPattern = RegExp(r'^\(([^*].*)\)$');

  /// 시간표 표가 없으면(로그인 안내 페이지 등) [FormatException]을 던진다.
  static List<ClassPeriod> parse(String body) {
    final table = html
        .parse(body)
        .querySelectorAll('table')
        .where(
          (table) => table.querySelector('th')?.text.contains('교시') == true,
        )
        .firstOrNull;
    if (table == null) throw const FormatException('시간표 표를 찾지 못했어요.');

    // 열 제목의 첫 글자가 요일이다. 교시 열처럼 요일이 아니면 0이다.
    final weekdays = [
      for (final header in table.querySelectorAll('th'))
        _weekdayOf(header.text.trim()),
    ];
    final periods = <ClassPeriod>[];
    for (final row in table.querySelectorAll('tr')) {
      final cells = row.querySelectorAll('td');
      if (cells.isEmpty) continue;
      final label = _periodLabel.firstMatch(cells.first.text);
      if (label == null) continue;
      final startMinute = int.parse(label[2]!) * 60 + int.parse(label[3]!);
      for (var i = 1; i < cells.length && i < weekdays.length; i++) {
        // 글자는 과목명, ..., (강의실) 순서다.
        final texts = _textsIn(cells[i]).toList();
        if (weekdays[i] == 0 || texts.isEmpty) continue;
        periods.add(
          ClassPeriod(
            weekday: weekdays[i],
            period: int.parse(label[1]!),
            startMinute: startMinute,
            name: texts.first,
            room: texts.length > 1
                ? _roomPattern.firstMatch(texts.last)?.group(1)?.trim()
                : null,
          ),
        );
      }
    }
    return periods;
  }

  static int _weekdayOf(String header) =>
      header.isEmpty ? 0 : '월화수목금토일'.indexOf(header[0]) + 1;

  /// 태그 중첩과 상관없이 칸 안의 글자를 나타나는 순서대로 모은다.
  static Iterable<String> _textsIn(Node node) sync* {
    for (final child in node.nodes) {
      if (child is Text) {
        final text = child.text.trim().replaceAll(RegExp(r'\s+'), ' ');
        if (text.isNotEmpty) yield text;
      } else {
        yield* _textsIn(child);
      }
    }
  }

  static String _key(String userId) => 'timetable_v1.${userId.toUpperCase()}';

  /// 저장한 시간표와 저장한 날짜. 없으면 null이다.
  static Future<({String date, List<ClassPeriod> periods})?> load(
    String userId,
  ) async {
    final saved = (await SharedPreferences.getInstance()).getString(
      _key(userId),
    );
    if (saved == null) return null;
    final json = jsonDecode(saved) as Map<String, dynamic>;
    return (
      date: json['date'] as String,
      periods: [
        for (final item in json['periods'] as List)
          ClassPeriod.fromJson(item as Map<String, dynamic>),
      ],
    );
  }

  static Future<void> save(
    String userId,
    String date,
    List<ClassPeriod> periods,
  ) async {
    await (await SharedPreferences.getInstance()).setString(
      _key(userId),
      jsonEncode({
        'date': date,
        'periods': [for (final period in periods) period.toJson()],
      }),
    );
  }

  static Future<void> clear(String userId) async {
    await (await SharedPreferences.getInstance()).remove(_key(userId));
  }
}
