import 'package:html/parser.dart' as html_parser;

import '../../student_card/domain/student_card_models.dart';
import '../domain/seat_assignment.dart';

final _brTagPattern = RegExp(
  r'(?:<br\s*/?>|&lt;br\s*/?&gt;)',
  caseSensitive: false,
);
final _lineBreakPattern = RegExp(r'\r\n?|\n');
final _fieldLinePattern = RegExp(r'^([^:：]+?)\s*[:：]\s*(.+)$');
final _koreanMeridiemDatePattern = RegExp(
  r'(\d{4})[-./](\d{1,2})[-./](\d{1,2})\s+(오전|오후)\s+(\d{1,2}):(\d{2})(?::(\d{2}))?',
);
final _englishMeridiemDatePattern = RegExp(
  r'(\d{4})[-./](\d{1,2})[-./](\d{1,2})\s+(AM|PM)\s+(\d{1,2}):(\d{2})(?::(\d{2}))?',
  caseSensitive: false,
);
final _twentyFourHourDatePattern = RegExp(
  r'(\d{4})[-./](\d{1,2})[-./](\d{1,2})\s+(\d{1,2}):(\d{2})(?::(\d{2}))?',
);
final _nonDigitPattern = RegExp(r'[^0-9]');
final _whitespacePattern = RegExp(r'\s+');

const _libraryKeywords = ['도서관', '열람실', '좌석'];
const _returnKeywords = [
  '반납',
  '퇴실 완료',
  '퇴실되었',
  '퇴실 처리',
  '강제 퇴실',
  '배정 취소',
  '좌석 취소',
];

bool isLibrarySeatPushMessage({
  required String subject,
  required String body,
  required String senderName,
}) {
  return _libraryKeywords.any(
    (keyword) =>
        subject.contains(keyword) ||
        body.contains(keyword) ||
        senderName.contains(keyword),
  );
}

class _AssignmentCandidate {
  const _AssignmentCandidate({required this.record, required this.eventAt});

  final SeatAssignmentRecord record;
  final DateTime eventAt;
}

class _ReturnCandidate {
  const _ReturnCandidate({required this.returnedAt, this.seatNumber});

  final DateTime returnedAt;
  final String? seatNumber;
}

SeatAssignment parseSeatAssignmentFromMessages({
  required List<HeyoungPushMessage> messages,
  required DateTime now,
}) {
  _AssignmentCandidate? latest;
  final returns = <_ReturnCandidate>[];

  for (final message in messages) {
    final subject = _normalizeText(message.subject);
    final body = _normalizeText(message.body);
    final combinedLines = [...subject.split('\n'), ...body.split('\n')];
    final combinedText = '$subject\n$body';

    final fields = <String, String>{};
    for (final rawLine in combinedLines) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      final match = _fieldLinePattern.firstMatch(line);
      if (match == null) continue;
      final label = match.group(1)!.replaceAll(_whitespacePattern, '');
      // Do not retain student names from notifications.
      if (label == '이름' || label == '이용자명') continue;
      final value = match.group(2)!.trim();
      if (value.isNotEmpty) {
        fields[label] = value;
      }
    }

    final roomName = fields['열람실명'];
    final seatNumber = fields['좌석번호'];
    final checkInRaw = fields['입실시간'];
    final checkOutRaw = fields['퇴실시간'];
    final checkInAt = checkInRaw != null
        ? parseLibraryDateTime(checkInRaw)
        : null;
    final checkOutAt = checkOutRaw != null
        ? parseLibraryDateTime(checkOutRaw)
        : null;

    if (roomName != null &&
        roomName.isNotEmpty &&
        seatNumber != null &&
        seatNumber.isNotEmpty &&
        checkInAt != null &&
        checkOutAt != null &&
        checkOutAt.isAfter(checkInAt)) {
      final eventAt = _parseSentAt(message.sentAtRaw) ?? checkInAt;
      final candidate = _AssignmentCandidate(
        record: SeatAssignmentRecord(
          roomName: roomName,
          seatNumber: seatNumber,
          checkInAt: checkInAt,
          checkOutAt: checkOutAt,
        ),
        eventAt: eventAt,
      );
      if (latest == null || _isNewerAssignment(candidate, latest)) {
        latest = candidate;
      }
      continue;
    }

    final isLibraryMessage = isLibrarySeatPushMessage(
      subject: subject,
      body: body,
      senderName: message.senderName,
    );
    if (!isLibraryMessage) continue;

    final isReturnMessage = _returnKeywords.any(combinedText.contains);
    if (!isReturnMessage) continue;

    final sentAt = _parseSentAt(message.sentAtRaw);
    if (sentAt != null) {
      returns.add(_ReturnCandidate(returnedAt: sentAt, seatNumber: seatNumber));
    }
  }

  if (latest == null) {
    return SeatAssignment.unassigned(fetchedAt: now);
  }

  DateTime? latestRelevantReturnAt;
  for (final candidate in returns) {
    if (candidate.seatNumber != null &&
        candidate.seatNumber != latest.record.seatNumber) {
      continue;
    }
    if (latestRelevantReturnAt == null ||
        candidate.returnedAt.isAfter(latestRelevantReturnAt)) {
      latestRelevantReturnAt = candidate.returnedAt;
    }
  }

  final nowKst = DateTime.utc(
    now.year,
    now.month,
    now.day,
    now.hour,
    now.minute,
    now.second,
  );
  final returnedAfterAssignment =
      latestRelevantReturnAt != null &&
      latestRelevantReturnAt.isAfter(latest.eventAt);
  final expired = !latest.record.checkOutAt.isAfter(nowKst);

  if (returnedAfterAssignment || expired) {
    return SeatAssignment.unassigned(
      fetchedAt: now,
      lastRecord: latest.record,
      unassignedReason: returnedAfterAssignment
          ? SeatUnassignedReason.returnedDetected
          : SeatUnassignedReason.expired,
    );
  }

  return SeatAssignment(
    status: SeatAssignmentStatus.assigned,
    current: latest.record,
    fetchedAt: now,
  );
}

DateTime? parseLibraryDateTime(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;

  final korean = _koreanMeridiemDatePattern.firstMatch(text);
  if (korean != null) {
    final year = int.tryParse(korean.group(1)!);
    final month = int.tryParse(korean.group(2)!);
    final day = int.tryParse(korean.group(3)!);
    final meridiem = korean.group(4)!;
    final hour12 = int.tryParse(korean.group(5)!);
    final minute = int.tryParse(korean.group(6)!);
    final second = korean.group(7) != null ? int.tryParse(korean.group(7)!) : 0;
    if (year == null ||
        month == null ||
        day == null ||
        hour12 == null ||
        minute == null ||
        second == null) {
      return null;
    }
    final hour24 = _to24Hour(hour12, isPm: meridiem == '오후');
    if (hour24 == null) return null;
    return _buildValidatedUtcDateTime(year, month, day, hour24, minute, second);
  }

  final english = _englishMeridiemDatePattern.firstMatch(text);
  if (english != null) {
    final year = int.tryParse(english.group(1)!);
    final month = int.tryParse(english.group(2)!);
    final day = int.tryParse(english.group(3)!);
    final meridiem = english.group(4)!.toUpperCase();
    final hour12 = int.tryParse(english.group(5)!);
    final minute = int.tryParse(english.group(6)!);
    final second = english.group(7) != null
        ? int.tryParse(english.group(7)!)
        : 0;
    if (year == null ||
        month == null ||
        day == null ||
        hour12 == null ||
        minute == null ||
        second == null) {
      return null;
    }
    final hour24 = _to24Hour(hour12, isPm: meridiem == 'PM');
    if (hour24 == null) return null;
    return _buildValidatedUtcDateTime(year, month, day, hour24, minute, second);
  }

  final plain = _twentyFourHourDatePattern.firstMatch(text);
  if (plain != null) {
    final year = int.tryParse(plain.group(1)!);
    final month = int.tryParse(plain.group(2)!);
    final day = int.tryParse(plain.group(3)!);
    final hour = int.tryParse(plain.group(4)!);
    final minute = int.tryParse(plain.group(5)!);
    final second = plain.group(6) != null ? int.tryParse(plain.group(6)!) : 0;
    if (year == null ||
        month == null ||
        day == null ||
        hour == null ||
        minute == null ||
        second == null) {
      return null;
    }
    return _buildValidatedUtcDateTime(year, month, day, hour, minute, second);
  }

  return null;
}

bool _isNewerAssignment(
  _AssignmentCandidate candidate,
  _AssignmentCandidate current,
) {
  final eventCmp = candidate.eventAt.compareTo(current.eventAt);
  if (eventCmp != 0) return eventCmp > 0;
  final checkInCmp = candidate.record.checkInAt.compareTo(
    current.record.checkInAt,
  );
  if (checkInCmp != 0) return checkInCmp > 0;
  return candidate.record.checkOutAt.isAfter(current.record.checkOutAt);
}

DateTime? _parseSentAt(String raw) {
  final digits = raw.replaceAll(_nonDigitPattern, '');
  if (digits.length < 14) return null;
  final year = int.tryParse(digits.substring(0, 4));
  final month = int.tryParse(digits.substring(4, 6));
  final day = int.tryParse(digits.substring(6, 8));
  final hour = int.tryParse(digits.substring(8, 10));
  final minute = int.tryParse(digits.substring(10, 12));
  final second = int.tryParse(digits.substring(12, 14));
  if (year == null ||
      month == null ||
      day == null ||
      hour == null ||
      minute == null ||
      second == null) {
    return null;
  }
  return _buildValidatedUtcDateTime(year, month, day, hour, minute, second);
}

int? _to24Hour(int hour12, {required bool isPm}) {
  if (hour12 < 1 || hour12 > 12) return null;
  if (isPm) {
    return hour12 == 12 ? 12 : hour12 + 12;
  }
  return hour12 == 12 ? 0 : hour12;
}

DateTime? _buildValidatedUtcDateTime(
  int year,
  int month,
  int day,
  int hour,
  int minute,
  int second,
) {
  if (month < 1 ||
      month > 12 ||
      day < 1 ||
      day > 31 ||
      hour < 0 ||
      hour > 23 ||
      minute < 0 ||
      minute > 59 ||
      second < 0 ||
      second > 59) {
    return null;
  }
  final parsed = DateTime.utc(year, month, day, hour, minute, second);
  if (parsed.year != year || parsed.month != month || parsed.day != day) {
    return null;
  }
  return parsed;
}

String _normalizeText(String raw) {
  if (raw.isEmpty) return '';
  final withNewlines = raw.replaceAll(_brTagPattern, '\n');
  final decoded = html_parser.parseFragment(withNewlines).text ?? withNewlines;
  return decoded.replaceAll(_lineBreakPattern, '\n');
}
