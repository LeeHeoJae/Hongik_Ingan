import 'package:dio/dio.dart';
import 'package:html/parser.dart' as html_parser;

import 'seat_response_decoder.dart';

enum SeatOccupancy { occupied, empty, unknown }

class SeatRoomMatch {
  const SeatRoomMatch({
    required this.serverUrl,
    required this.roomNo,
    required this.roomDisplayName,
  });

  final String serverUrl;
  final String roomNo;
  final String roomDisplayName;
}

class SeatOccupancyResult {
  const SeatOccupancyResult({required this.status, this.roomMatch});

  final SeatOccupancy status;
  final SeatRoomMatch? roomMatch;
}

class SeatSampleMatch {
  const SeatSampleMatch({
    required this.serverUrl,
    required this.roomNo,
    required this.roomDisplayName,
    required this.seatNumber,
  });

  final String serverUrl;
  final String roomNo;
  final String roomDisplayName;
  final String seatNumber;
}

const defaultSeatOccupancyServers = [
  'http://203.249.65.81/RoomStatus.aspx', // T동
  'http://223.194.83.66/RoomStatus.aspx', // R동
  'http://203.249.67.222/RoomStatus.aspx', // 학생회관
];

final _leadingFloorPattern = RegExp(r'^(?:지하\s*\d+|[A-Za-z가-힣]*\d+)\s*층\s*');
final _whitespacePattern = RegExp(r'\s+');
// 학교 페이지는 열람실 줄을 </tr>로 닫지 않으므로 다음 줄의 시작에서도 끊는다.
final _selectRowPattern = RegExp(
  r'''SelectRow\(\s*['"]?(\d+)['"]?\s*\)[^>]*>([\s\S]*?)(?=<tr\b|</tr>)''',
  caseSensitive: false,
);
final _firstTdPattern = RegExp(
  r'<td[^>]*>([\s\S]*?)</td>',
  caseSensitive: false,
);
final _selectedRoomInputPattern = RegExp(
  r'''<input[^>]*id=["']Roon_no["'][^>]*value=["'](\d+)["']''',
  caseSensitive: false,
);
final _digitsOnlyPattern = RegExp(r'^\d+$');

/// 학생회관과 다른 건물이 함께 쓰는 이름. 배정 알림에는 건물이 없어 구분할 수 없다.
const _sharedRoomNames = {'제1열람실', '제2열람실', '노트북열람실'};

const _occupiedClasses = {'Style10', 'Style_10'};
const _emptyClasses = {'Style1', 'Style_1', 'Style9', 'Style_9'};

String normalizeSeatRoomName(String raw) {
  final trimmed = raw.replaceAll('\u00A0', ' ').trim();
  final withoutFloor = trimmed.replaceFirst(_leadingFloorPattern, '');
  return withoutFloor.replaceAll(_whitespacePattern, '').toLowerCase();
}

SeatRoomMatch? findMatchingRoomNo({
  required String serverUrl,
  required String html,
  required String targetRoomName,
}) {
  final normalizedTarget = normalizeSeatRoomName(targetRoomName);
  if (normalizedTarget.isEmpty) return null;

  for (final match in _selectRowPattern.allMatches(html)) {
    final roomNo = match.group(1)?.trim();
    final rowHtml = match.group(2) ?? '';
    if (roomNo == null || roomNo.isEmpty) continue;

    final firstTd = _firstTdPattern.firstMatch(rowHtml)?.group(1);
    if (firstTd == null) continue;
    final roomText = (html_parser.parseFragment(firstTd).text ?? firstTd)
        .replaceAll('\u00A0', ' ')
        .replaceAll(_whitespacePattern, ' ')
        .trim();
    if (roomText.isEmpty) continue;

    if (normalizeSeatRoomName(roomText) == normalizedTarget) {
      return SeatRoomMatch(
        serverUrl: serverUrl,
        roomNo: roomNo,
        roomDisplayName: roomText,
      );
    }
  }
  return null;
}

SeatOccupancy parseSeatMapStatus({
  required String html,
  required String seatNumber,
}) {
  final target = seatNumber.trim();
  if (target.isEmpty) return SeatOccupancy.unknown;

  final document = html_parser.parse(html);
  for (final cell in document.querySelectorAll('td')) {
    final text = cell.text.replaceAll('\u00A0', ' ').trim();
    if (text != target || !_digitsOnlyPattern.hasMatch(text)) continue;

    final classes = cell.classes;
    if (classes.any(_occupiedClasses.contains)) {
      return SeatOccupancy.occupied;
    }
    if (classes.any(_emptyClasses.contains)) {
      return SeatOccupancy.empty;
    }
  }
  return SeatOccupancy.unknown;
}

String? findFirstSeatWithOccupancy({
  required String html,
  required SeatOccupancy target,
}) {
  if (target == SeatOccupancy.unknown) return null;
  final expectedClasses = target == SeatOccupancy.occupied
      ? _occupiedClasses
      : _emptyClasses;

  final document = html_parser.parse(html);
  for (final cell in document.querySelectorAll('td')) {
    final text = cell.text.replaceAll('\u00A0', ' ').trim();
    if (!_digitsOnlyPattern.hasMatch(text)) continue;
    if (cell.classes.any(expectedClasses.contains)) {
      return text;
    }
  }
  return null;
}

List<SeatRoomMatch> _listRooms({
  required String serverUrl,
  required String html,
}) {
  final rooms = <SeatRoomMatch>[];
  for (final match in _selectRowPattern.allMatches(html)) {
    final roomNo = match.group(1)?.trim();
    final rowHtml = match.group(2) ?? '';
    if (roomNo == null || roomNo.isEmpty) continue;

    final firstTd = _firstTdPattern.firstMatch(rowHtml)?.group(1);
    if (firstTd == null) continue;
    final roomText = (html_parser.parseFragment(firstTd).text ?? firstTd)
        .replaceAll('\u00A0', ' ')
        .replaceAll(_whitespacePattern, ' ')
        .trim();
    if (roomText.isEmpty) continue;
    rooms.add(
      SeatRoomMatch(
        serverUrl: serverUrl,
        roomNo: roomNo,
        roomDisplayName: roomText,
      ),
    );
  }
  return rooms;
}

String? _extractHiddenInputValue(String html, String id) {
  final pattern = RegExp(
    'id=["\']$id["\'][^>]*value=["\']([^"\']*)["\']',
    caseSensitive: false,
  );
  final reversePattern = RegExp(
    'value=["\']([^"\']*)["\'][^>]*id=["\']$id["\']',
    caseSensitive: false,
  );
  return pattern.firstMatch(html)?.group(1) ??
      reversePattern.firstMatch(html)?.group(1);
}

/// Checks individual reading-room seat occupancy against the public
/// `RoomStatus.aspx` pages (no login required).
class SeatOccupancyChecker {
  SeatOccupancyChecker({Dio? dio, this.servers = defaultSeatOccupancyServers})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 4),
              receiveTimeout: const Duration(seconds: 4),
            ),
          );

  final Dio _dio;
  final List<String> servers;

  Future<SeatOccupancyResult> checkSeat({
    required String roomName,
    required String seatNumber,
  }) async {
    final targetSeat = seatNumber.trim();
    if (roomName.trim().isEmpty ||
        targetSeat.isEmpty ||
        _sharedRoomNames.contains(normalizeSeatRoomName(roomName))) {
      return const SeatOccupancyResult(status: SeatOccupancy.unknown);
    }

    for (final serverUrl in servers) {
      final getHtml = await _fetchGetHtml(serverUrl);
      if (getHtml == null) continue;

      final match = findMatchingRoomNo(
        serverUrl: serverUrl,
        html: getHtml,
        targetRoomName: roomName,
      );
      if (match == null) continue;

      final currentRoomNo = _selectedRoomInputPattern
          .firstMatch(getHtml)
          ?.group(1);
      final String seatMapHtml;
      if (currentRoomNo == match.roomNo) {
        seatMapHtml = getHtml;
      } else {
        final posted = await _fetchRoomHtml(serverUrl, getHtml, match.roomNo);
        if (posted == null) continue;
        seatMapHtml = posted;
      }

      final occupancy = parseSeatMapStatus(
        html: seatMapHtml,
        seatNumber: targetSeat,
      );
      if (occupancy != SeatOccupancy.unknown) {
        return SeatOccupancyResult(status: occupancy, roomMatch: match);
      }
    }

    return const SeatOccupancyResult(status: SeatOccupancy.unknown);
  }

  /// Finds one live seat matching [occupied] on public `RoomStatus.aspx`
  /// pages for debug end-to-end reminder testing.
  Future<SeatSampleMatch?> findSampleSeat({required bool occupied}) async {
    final target = occupied ? SeatOccupancy.occupied : SeatOccupancy.empty;
    for (final serverUrl in servers) {
      final getHtml = await _fetchGetHtml(serverUrl);
      if (getHtml == null) continue;

      final rooms = _listRooms(serverUrl: serverUrl, html: getHtml);
      if (rooms.isEmpty) continue;

      final currentRoomNo = _selectedRoomInputPattern
          .firstMatch(getHtml)
          ?.group(1);
      final ordered = [
        ...rooms.where((r) => r.roomNo == currentRoomNo),
        ...rooms.where((r) => r.roomNo != currentRoomNo),
      ];

      for (final room in ordered) {
        final html = room.roomNo == currentRoomNo
            ? getHtml
            : await _fetchRoomHtml(serverUrl, getHtml, room.roomNo);
        if (html == null) continue;
        final seat = findFirstSeatWithOccupancy(html: html, target: target);
        if (seat != null) {
          return SeatSampleMatch(
            serverUrl: room.serverUrl,
            roomNo: room.roomNo,
            roomDisplayName: room.roomDisplayName,
            seatNumber: seat,
          );
        }
      }
    }
    return null;
  }

  Future<String?> _fetchGetHtml(String serverUrl) async {
    try {
      final response = await _dio.get<List<int>>(
        serverUrl,
        options: Options(
          responseType: ResponseType.bytes,
          followRedirects: true,
          validateStatus: (status) => status != null && status == 200,
          headers: const {'Accept': 'text/html,*/*'},
        ),
      );
      final bytes = response.data;
      if (bytes == null || bytes.isEmpty) return null;
      return decodeSeatResponse(bytes);
    } on DioException {
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<String?> _fetchRoomHtml(
    String serverUrl,
    String initialHtml,
    String roomNo,
  ) async {
    final viewState = _extractHiddenInputValue(initialHtml, '__VIEWSTATE');
    final viewStateGenerator = _extractHiddenInputValue(
      initialHtml,
      '__VIEWSTATEGENERATOR',
    );
    final eventValidation = _extractHiddenInputValue(
      initialHtml,
      '__EVENTVALIDATION',
    );
    if (viewState == null ||
        viewStateGenerator == null ||
        eventValidation == null) {
      return null;
    }

    try {
      final response = await _dio.post<List<int>>(
        serverUrl,
        data: {
          '__VIEWSTATE': viewState,
          '__VIEWSTATEGENERATOR': viewStateGenerator,
          '__EVENTVALIDATION': eventValidation,
          'Roon_no': roomNo,
        },
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          responseType: ResponseType.bytes,
          followRedirects: true,
          validateStatus: (status) => status != null && status == 200,
          headers: const {'Accept': 'text/html,*/*'},
        ),
      );
      final bytes = response.data;
      if (bytes == null || bytes.isEmpty) return null;
      return decodeSeatResponse(bytes);
    } on DioException {
      return null;
    } catch (_) {
      return null;
    }
  }
}
