import '../../core/time/campus_clock.dart';
import '../student_card/data/heyoung_student_card_client.dart';
import '../student_card/domain/student_card_models.dart';

/// 체험 모드의 학생증 QR과 내 좌석. 헤이영 서버에 요청하지 않는다.
class DemoStudentCardClient extends HeyoungStudentCardClient {
  DemoStudentCardClient({required super.deviceStore});

  static const _qrLifetime = Duration(seconds: 30);

  // 새로고침해도 같은 배정으로 보이도록 입실 시각을 고정한다.
  late final DateTime _checkIn = currentCampusTime();

  @override
  Future<StudentCardQr> issueQr({
    required String studentId,
    required String password,
  }) async {
    final now = DateTime.now();
    return StudentCardQr(
      payload: 'HONGIK-INGAN-DEMO',
      issuedAt: now,
      expiresAt: now.add(_qrLifetime),
      validFor: _qrLifetime,
    );
  }

  @override
  Future<List<HeyoungPushMessage>> fetchPushMessages({
    required String studentId,
    required String password,
    required String startDate,
    required String endDate,
    String screenId = 'HMS0101P08',
    int count = 0,
    String deleteYn = 'N',
    bool Function({
      required String subject,
      required String body,
      required String senderName,
    })?
    filter,
  }) async {
    final checkOut = _checkIn.add(const Duration(hours: 4));
    return [
      HeyoungPushMessage(
        messageId: 'demo',
        subject: '열람실 좌석 배정',
        body:
            '열람실명: 체험 열람실\n좌석번호: 12\n'
            '입실시간: ${_format(_checkIn)}\n퇴실시간: ${_format(checkOut)}',
        sender: '',
        senderName: '도서관',
        sentAtRaw: '${_format(_checkIn)}:00',
      ),
    ];
  }

  static String _format(DateTime time) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${time.year}-${two(time.month)}-${two(time.day)} '
        '${two(time.hour)}:${two(time.minute)}';
  }
}
