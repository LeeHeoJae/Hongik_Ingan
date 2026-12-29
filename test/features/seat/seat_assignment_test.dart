import 'dart:convert';

// ignore: implementation_imports
import 'package:charset/src/euc_kr_table.dart' as euc_kr_table;
import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hongik_ingan/core/theme/theme.dart';
import 'package:hongik_ingan/core/time/campus_clock.dart';
import 'package:hongik_ingan/features/auth/application/session_controller.dart';
import 'package:hongik_ingan/features/seat/application/seat_assignment_provider.dart';
import 'package:hongik_ingan/features/seat/data/seat_assignment_parser.dart';
import 'package:hongik_ingan/features/seat/data/seat_assignment_service.dart';
import 'package:hongik_ingan/features/seat/data/seat_assignment_store.dart';
import 'package:hongik_ingan/features/seat/data/seat_occupancy_checker.dart';
import 'package:hongik_ingan/features/seat/data/seat_reminder_scheduler.dart';
import 'package:hongik_ingan/features/seat/domain/seat_assignment.dart';
import 'package:hongik_ingan/features/seat/presentation/widgets/my_seat_assignment_card.dart';
import 'package:hongik_ingan/features/seat/presentation/widgets/seat_assignment_modal_body.dart';
import 'package:hongik_ingan/features/student_card/application/student_card_provider.dart';
import 'package:hongik_ingan/features/student_card/data/heyoung_student_card_client.dart';
import 'package:hongik_ingan/features/student_card/data/student_card_device_store.dart';
import 'package:hongik_ingan/features/student_card/domain/student_card_models.dart';
import 'package:material_ui/material_ui.dart';

const _testChallenge =
    'AbCdEf0123456789!@#\$%^&*()-_=+[]'
    '00112233445566778899aabbccddeeff'
    'fedcba98765432100123456789abcdef';

const _sampleMoco = '11111111-2222-4333-8444-555555555555';

const _initialAssignmentMessage = HeyoungPushMessage(
  messageId: 'msg-1',
  subject: '도서관 메시지',
  body:
      '[중앙도서관] 공부 시작!<br>'
      '이름 : 홍길동<br>'
      '열람실명 : 노트북열람실2<br>'
      '좌석번호 : 147<br>'
      '입실시간 : 2026-12-08 오전 10:10:53<br>'
      '퇴실시간 : 2026-12-08 오후 2:10:53',
  sender: 'lib',
  senderName: '중앙도서관',
  sentAtRaw: '20261208101055',
);

const _extendedAssignmentMessage = HeyoungPushMessage(
  messageId: 'msg-2',
  subject: '도서관 메시지',
  body:
      '[중앙도서관] 공부 시작!&lt;br&gt;'
      '이름 : 홍길동&lt;br&gt;'
      '열람실명 : 노트북열람실2&lt;br&gt;'
      '좌석번호 : 147&lt;br&gt;'
      '입실시간 : 2026-12-08 오전 11:48:54&lt;br&gt;'
      '퇴실시간 : 2026-12-08 오후 3:48:54',
  sender: 'lib',
  senderName: '중앙도서관',
  sentAtRaw: '20261208114900',
);

const _laterExtendedAssignmentMessage = HeyoungPushMessage(
  messageId: 'msg-3',
  subject: '도서관 메시지',
  body:
      '[중앙도서관] 공부 시작!<br>'
      '이름 : 홍길동<br>'
      '열람실명 : 노트북열람실2<br>'
      '좌석번호 : 147<br>'
      '입실시간 : 2026-12-08 오후 1:05:00<br>'
      '퇴실시간 : 2026-12-08 오후 5:05:00',
  sender: 'lib',
  senderName: '중앙도서관',
  sentAtRaw: '20261208130505',
);

// 실제 페이지처럼 열람실 줄을 </tr>로 닫지 않는다.
const _tBuildingListHtml = '''
<html><body>
<form method="post" action="RoomStatus.aspx" id="form1">
  <input type="hidden" id="__VIEWSTATE" value="vs1" />
  <input type="hidden" id="__VIEWSTATEGENERATOR" value="vsg1" />
  <input type="hidden" id="__EVENTVALIDATION" value="ev1" />
  <input type="hidden" id="Roon_no" value="1" />
  <table>
    <tr onclick="SelectRow('1')"><td>3층 제1열람실</td><td>168</td>
    <tr onclick="SelectRow('3')"><td>3층 노트북열람실1</td><td>180</td>
    <tr onclick="SelectRow('4')"><td>4층 노트북열람실2</td><td>180</td>
    <tr><td>계</td><td>528</td></tr>
  </table>
  <table><tr><td class="Style10">10</td><td class="Style1">147</td></tr></table>
</form>
</body></html>
''';

const _rBuildingListHtml = '''
<html><body>
<form method="post" action="RoomStatus.aspx" id="form1">
  <input type="hidden" id="__VIEWSTATE" value="vsR" />
  <input type="hidden" id="__VIEWSTATEGENERATOR" value="vsgR" />
  <input type="hidden" id="__EVENTVALIDATION" value="evR" />
  <input type="hidden" id="Roon_no" value="1" />
  <table>
    <tr onclick="SelectRow('1')"><td>8층 노트북열람실</td><td>80</td></tr>
  </table>
  <table><tr><td class="Style10">42</td><td class="Style9">43</td></tr></table>
</form>
</body></html>
''';

const _tBuildingRoom4OccupiedHtml = '''
<html><body>
  <table>
    <tr>
      <td class="Style1">14</td>
      <td class="Style10">147</td>
      <td class="Style9">148</td>
    </tr>
  </table>
</body></html>
''';

const _tBuildingRoom4EmptyHtml = '''
<html><body>
  <table>
    <tr>
      <td class="Style1">147</td>
      <td class="Style10">14</td>
    </tr>
  </table>
</body></html>
''';

class _InMemoryDeviceStore extends StudentCardDeviceStore {
  final Set<String> acceptedUsers = {};

  @override
  Future<String> readOrCreateDeviceUuid() async => _sampleMoco;

  @override
  Future<bool> hasAcceptedNotice(String userId) async =>
      acceptedUsers.contains(userId.toUpperCase());

  @override
  Future<void> acceptNotice(String userId) async {
    acceptedUsers.add(userId.toUpperCase());
  }
}

class _InMemorySeatAssignmentStore extends SeatAssignmentStore {
  final Set<String> acceptedUsers = {};
  final Map<String, bool> reminders = {};
  final Map<String, String> dismissed = {};

  @override
  Future<bool> hasAcceptedNotice(String userId) async =>
      acceptedUsers.contains(userId.toUpperCase());

  @override
  Future<void> acceptNotice(String userId) async {
    acceptedUsers.add(userId.toUpperCase());
  }

  @override
  Future<bool> isReminderEnabled(String userId) async =>
      reminders[userId.toUpperCase()] ?? false;

  @override
  Future<void> setReminderEnabled(String userId, bool enabled) async {
    reminders[userId.toUpperCase()] = enabled;
  }

  @override
  Future<String?> readDismissedAssignmentKey(String userId) async =>
      dismissed[userId.toUpperCase()];

  @override
  Future<void> saveDismissedAssignmentKey(String userId, String key) async {
    dismissed[userId.toUpperCase()] = key;
  }

  @override
  Future<void> clearDismissedAssignmentKey(String userId) async {
    dismissed.remove(userId.toUpperCase());
  }
}

class _FakeReminderScheduler extends SeatReminderScheduler {
  _FakeReminderScheduler();

  bool grantPermission = true;
  int permissionRequests = 0;
  int cancelCalls = 0;
  final List<SeatAssignmentRecord> scheduled = [];

  @override
  bool get isSupported => true;

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return grantPermission;
  }

  @override
  Future<bool> scheduleBeforeExpiry(
    SeatAssignmentRecord record, {
    Duration leadTime = const Duration(minutes: 30),
    int? triggerAtMillisOverride,
  }) async {
    scheduled.add(record);
    return true;
  }

  @override
  Future<void> cancel() async {
    cancelCalls++;
  }
}

final _unicodeToEucKr = <int, int>{
  for (final entry in euc_kr_table.utf8ToEucKr.entries) entry.value: entry.key,
};

List<int> _encodeEucKr(String text) {
  final bytes = <int>[];
  for (final code in text.codeUnits) {
    if (code < 0x80) {
      bytes.add(code);
      continue;
    }
    final pair = _unicodeToEucKr[code];
    if (pair == null) {
      bytes.add(0x3F);
      continue;
    }
    bytes.add((pair >> 8) & 0xFF);
    bytes.add(pair & 0xFF);
  }
  return bytes;
}

class _FakeOccupancyAdapter implements HttpClientAdapter {
  _FakeOccupancyAdapter({this.room4Html = _tBuildingRoom4OccupiedHtml});

  String room4Html;
  bool throwOnGet = false;
  Map<String, dynamic>? lastPostData;
  int postCount = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (throwOnGet) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionTimeout,
      );
    }

    if (options.method == 'POST') {
      postCount++;
      lastPostData = Map<String, dynamic>.from(options.data as Map);
      return ResponseBody.fromBytes(_encodeEucKr(room4Html), 200);
    }

    if (options.uri.host == '223.194.83.66') {
      return ResponseBody.fromBytes(_encodeEucKr(_rBuildingListHtml), 200);
    }
    return ResponseBody.fromBytes(_encodeEucKr(_tBuildingListHtml), 200);
  }

  @override
  void close({bool force = false}) {}
}

class _FakeHeyoungAdapter implements HttpClientAdapter {
  final List<String> calls = [];
  final Map<String, Map<String, dynamic>> lastReqCom = {};
  final Map<String, Map<String, dynamic>> lastReqData = {};
  List<Map<String, Object?>>? pushMessages = [
    {
      'messageid': 'msg-2',
      'subject': _extendedAssignmentMessage.subject,
      'body': _extendedAssignmentMessage.body,
      'sender': _extendedAssignmentMessage.sender,
      'psnm': _extendedAssignmentMessage.senderName,
      'senddate': _extendedAssignmentMessage.sentAtRaw,
    },
    {
      'messageid': 'msg-1',
      'subject': _initialAssignmentMessage.subject,
      'body': _initialAssignmentMessage.body,
      'sender': _initialAssignmentMessage.sender,
      'psnm': _initialAssignmentMessage.senderName,
      'senddate': _initialAssignmentMessage.sentAtRaw,
    },
  ];
  bool omitPushList = false;
  int nextPushStatus = 200;
  bool throwNetworkErrorOnPush = false;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final serviceId = options.uri.pathSegments.last;
    calls.add(serviceId);
    final payload = jsonDecode(options.data as String) as Map<String, dynamic>;
    lastReqCom[serviceId] = payload['REQ_COM'] as Map<String, dynamic>;
    lastReqData[serviceId] = payload['REQ_DAT'] as Map<String, dynamic>;

    if (serviceId == 'HMS0102S01' && throwNetworkErrorOnPush) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      );
    }

    if (serviceId == 'HMS0102S01' && nextPushStatus != 200) {
      final status = nextPushStatus;
      nextPushStatus = 200;
      return ResponseBody.fromString(
        jsonEncode({
          'RES_COM': {'tranState': 'N'},
          'RES_ERR': {'errorCode': 'ECM4007'},
        }),
        status,
      );
    }

    final data = switch (serviceId) {
      'HCO0201S01' => {'enckey': _testChallenge},
      'HCO0204S01' => {
        'code': '002',
        'data': {'idno': 'B123456'},
      },
      'CMM0101S05' => {
        'data': [
          {'code2': '30'},
        ],
      },
      'HMS0102S01' => {'pushMsgList': omitPushList ? null : pushMessages},
      _ => <String, Object>{},
    };

    return ResponseBody.fromString(
      jsonEncode({
        'RES_COM': {'tranState': 'Y'},
        'RES_DAT': data,
      }),
      200,
      headers: {
        if (serviceId == 'HCO0204S01')
          'set-cookie': ['JSESSIONID=heyoung-only'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _FakeSessionController extends SessionController {
  _FakeSessionController(this.initialState);

  final SessionState initialState;

  @override
  SessionState build() => initialState;

  @override
  Future<(String, String)?> resolveCurrentCredentials() async {
    if (!state.isLoggedIn || state.userId == null) return null;
    return (state.userId!, 'pw');
  }

  void expireSession() {
    state = state.copyWith(isLoggedIn: false);
  }

  void setUser(String? userId, {required bool isLoggedIn}) {
    state = SessionState(isLoggedIn: isLoggedIn, userId: userId);
  }
}

void main() {
  final activeNow = DateTime.utc(2026, 12, 8, 13, 0);
  final expiredNow = DateTime.utc(2026, 12, 8, 16, 0);

  group('parseLibraryDateTime', () {
    test('parses Korean AM/PM edge cases and 24-hour timestamps', () {
      expect(
        parseLibraryDateTime('2026-12-08 오전 11:48:54'),
        DateTime.utc(2026, 12, 8, 11, 48, 54),
      );
      expect(
        parseLibraryDateTime('2026-12-08 오후 3:48:54'),
        DateTime.utc(2026, 12, 8, 15, 48, 54),
      );
      expect(
        parseLibraryDateTime('2026-12-08 오전 12:30:00'),
        DateTime.utc(2026, 12, 8, 0, 30, 0),
      );
      expect(
        parseLibraryDateTime('2026-12-08 오후 12:30:00'),
        DateTime.utc(2026, 12, 8, 12, 30, 0),
      );
      expect(
        parseLibraryDateTime('2026-12-08 14:15:30'),
        DateTime.utc(2026, 12, 8, 14, 15, 30),
      );
    });
  });

  group('parseSeatAssignmentFromMessages', () {
    test('picks newest extension notification and ignores student name', () {
      final result = parseSeatAssignmentFromMessages(
        messages: const [_initialAssignmentMessage, _extendedAssignmentMessage],
        now: activeNow,
      );

      expect(result.isAssigned, isTrue);
      expect(result.current?.roomName, '노트북열람실2');
      expect(result.current?.seatNumber, '147');
      expect(result.current?.checkInAt, DateTime.utc(2026, 12, 8, 11, 48, 54));
      expect(result.current?.checkOutAt, DateTime.utc(2026, 12, 8, 15, 48, 54));
      expect(result.fetchedAt, activeNow);
    });

    test('returns unassigned with expired reason and lastRecord', () {
      final result = parseSeatAssignmentFromMessages(
        messages: const [_extendedAssignmentMessage],
        now: expiredNow,
      );

      expect(result.isAssigned, isFalse);
      expect(result.current, isNull);
      expect(result.unassignedReason, SeatUnassignedReason.expired);
      expect(result.lastRecord?.roomName, '노트북열람실2');
      expect(result.lastRecord?.seatNumber, '147');
    });

    test('marks seat unassigned when a newer return notification arrives', () {
      const returnMsg = HeyoungPushMessage(
        messageId: 'msg-3',
        subject: '도서관 메시지',
        body: '[중앙도서관] 147번 좌석이 반납 처리되었습니다.',
        sender: 'lib',
        senderName: '중앙도서관',
        sentAtRaw: '20261208123000',
      );
      final result = parseSeatAssignmentFromMessages(
        messages: const [_extendedAssignmentMessage, returnMsg],
        now: activeNow,
      );

      expect(result.isAssigned, isFalse);
      expect(result.unassignedReason, SeatUnassignedReason.returnedDetected);
      expect(result.lastRecord?.seatNumber, '147');
    });

    test('ignores return message for a different seat number', () {
      const otherSeatReturn = HeyoungPushMessage(
        messageId: 'msg-3',
        subject: '도서관 메시지',
        body: '[중앙도서관] 퇴실 완료\n좌석번호 : 99',
        sender: 'lib',
        senderName: '중앙도서관',
        sentAtRaw: '20261208123000',
      );
      final result = parseSeatAssignmentFromMessages(
        messages: const [_extendedAssignmentMessage, otherSeatReturn],
        now: activeNow,
      );

      expect(result.isAssigned, isTrue);
      expect(result.current?.seatNumber, '147');
    });

    test('ignores non-library messages cleanly', () {
      const notice = HeyoungPushMessage(
        messageId: 'msg-notice',
        subject: '학사 공지',
        body: '수강신청 일정 안내입니다.',
        sender: 'acad',
        senderName: '교무팀',
        sentAtRaw: '20261208120000',
      );
      final result = parseSeatAssignmentFromMessages(
        messages: const [notice],
        now: activeNow,
      );

      expect(result.isAssigned, isFalse);
      expect(result.lastRecord, isNull);
    });
  });

  group('SeatOccupancyChecker & reminder math', () {
    test('normalizes room names without conflating numbered rooms', () {
      expect(normalizeSeatRoomName('4층 노트북열람실2'), '노트북열람실2');
      expect(normalizeSeatRoomName('노트북열람실 2'), '노트북열람실2');
      expect(
        normalizeSeatRoomName('8층 노트북열람실'),
        isNot(normalizeSeatRoomName('4층 노트북열람실2')),
      );
    });

    test(
      'matches exact room on GET and POST and distinguishes Style1 vs Style10',
      () async {
        final adapter = _FakeOccupancyAdapter(
          room4Html: _tBuildingRoom4OccupiedHtml,
        );
        final checker = SeatOccupancyChecker(
          dio: Dio()..httpClientAdapter = adapter,
          servers: const [
            'http://203.249.65.81/RoomStatus.aspx',
            'http://223.194.83.66/RoomStatus.aspx',
          ],
        );

        final occupied = await checker.checkSeat(
          roomName: '노트북열람실2',
          seatNumber: '147',
        );
        expect(occupied.status, SeatOccupancy.occupied);
        expect(
          occupied.roomMatch?.serverUrl,
          'http://203.249.65.81/RoomStatus.aspx',
        );
        expect(occupied.roomMatch?.roomNo, '4');
        expect(adapter.postCount, 1);
        expect(adapter.lastPostData?['Roon_no'], '4');

        final style9Empty = await checker.checkSeat(
          roomName: '노트북열람실2',
          seatNumber: '148',
        );
        expect(style9Empty.status, SeatOccupancy.empty);

        adapter.room4Html = _tBuildingRoom4EmptyHtml;
        final empty = await checker.checkSeat(
          roomName: '노트북열람실2',
          seatNumber: '147',
        );
        expect(empty.status, SeatOccupancy.empty);

        adapter.throwOnGet = true;
        final unknown = await checker.checkSeat(
          roomName: '노트북열람실2',
          seatNumber: '147',
        );
        expect(unknown.status, SeatOccupancy.unknown);
      },
    );

    test(
      'does not guess the building of a room name used in several',
      () async {
        final checker = SeatOccupancyChecker(
          dio: Dio()..httpClientAdapter = _FakeOccupancyAdapter(),
        );
        for (final (roomName, seatNumber) in [
          ('제1열람실', '147'),
          ('5층 제2열람실', '147'),
          ('노트북열람실', '43'),
        ]) {
          final result = await checker.checkSeat(
            roomName: roomName,
            seatNumber: seatNumber,
          );
          expect(result.status, SeatOccupancy.unknown, reason: roomName);
          expect(result.roomMatch, isNull, reason: roomName);
        }
      },
    );

    test('computes UTC epoch millis 30 minutes before KST checkout', () {
      final checkOutKst = DateTime.utc(2026, 12, 8, 15, 48, 54);
      final expected = DateTime.utc(
        2026,
        12,
        8,
        6,
        18,
        54,
      ).millisecondsSinceEpoch;
      expect(computeReminderTriggerEpochMillis(checkOutKst), expected);
    });
  });

  group('SeatAssignmentService', () {
    test('fetches HMS0102S01, handles null pushMsgList, reuses session, and re-auths once on 403', () async {
      final store = _InMemoryDeviceStore();
      final heyoungAdapter = _FakeHeyoungAdapter();
      final heyoungClient = HeyoungStudentCardClient(
        deviceStore: store,
        origin: 'https://heyoung.example:18091',
        dio: Dio()..httpClientAdapter = heyoungAdapter,
        cookieJar: CookieJar(),
      );
      final service = SeatAssignmentService(
        heyoungClient: heyoungClient,
        now: () => activeNow,
      );

      final first = await service.fetchAssignment(
        studentId: 'b123456',
        password: 'pw',
      );
      expect(first.isAssigned, isTrue);
      expect(first.current?.seatNumber, '147');
      expect(
        heyoungAdapter.lastReqCom['HMS0102S01']!['screenId'],
        'HMS0101P08',
      );
      expect(heyoungAdapter.lastReqData['HMS0102S01'], {
        'strMessageId': '',
        'strSystemCd': 'ALL',
        'strSearchKey': '',
        'strSearchStartDate': '2026-12-05',
        'strSearchEndDate': '2026-12-08',
        'nPushStartPos': 0,
        'nPushSearchCnt': 0,
        'strDeleteYn': 'N',
      });

      heyoungAdapter
        ..calls.clear()
        ..nextPushStatus = 403;
      final second = await service.fetchAssignment(
        studentId: 'B123456',
        password: 'pw',
      );
      expect(second.isAssigned, isTrue);
      expect(heyoungAdapter.calls, [
        'HMS0102S01',
        'HCO0201S01',
        'HCO0112S02',
        'HCO0204S01',
        'CMM0101S05',
        'HMS0102S01',
      ]);

      heyoungAdapter
        ..calls.clear()
        ..omitPushList = true;
      final empty = await service.fetchAssignment(
        studentId: 'B123456',
        password: 'pw',
      );
      expect(empty.isAssigned, isFalse);
      expect(empty.lastRecord, isNull);
      expect(heyoungAdapter.calls, ['HMS0102S01']);

      heyoungAdapter.throwNetworkErrorOnPush = true;
      await expectLater(
        service.fetchAssignment(studentId: 'B123456', password: 'pw'),
        throwsA(
          isA<SeatAssignmentException>()
              .having(
                (e) => e.kind,
                'kind',
                SeatAssignmentFailureKind.networkError,
              )
              .having((e) => e.message, 'message', '헤이영 서버와 통신하지 못했어요.')
              .having(
                (e) => e.debugDetail,
                'debugDetail',
                'HMS0102S01 / connectionError',
              ),
        ),
      );
    });
    test(
      'filters out non-library push messages immediately in fetchPushMessages',
      () async {
        final store = _InMemoryDeviceStore();
        final heyoungAdapter = _FakeHeyoungAdapter()
          ..pushMessages = [
            {
              'messageid': 'msg-notice',
              'subject': '학사 공지',
              'body': '수강신청 일정 안내입니다.',
              'sender': 'acad',
              'psnm': '교무팀',
              'senddate': '20261208120000',
            },
            {
              'messageid': 'msg-lib',
              'subject': _extendedAssignmentMessage.subject,
              'body': _extendedAssignmentMessage.body,
              'sender': _extendedAssignmentMessage.sender,
              'psnm': _extendedAssignmentMessage.senderName,
              'senddate': _extendedAssignmentMessage.sentAtRaw,
            },
          ];
        final heyoungClient = HeyoungStudentCardClient(
          deviceStore: store,
          origin: 'https://heyoung.example:18091',
          dio: Dio()..httpClientAdapter = heyoungAdapter,
          cookieJar: CookieJar(),
        );

        final filtered = await heyoungClient.fetchPushMessages(
          studentId: 'B123456',
          password: 'pw',
          startDate: '2026-12-05',
          endDate: '2026-12-08',
          filter: isLibrarySeatPushMessage,
        );

        expect(filtered.map((m) => m.messageId), ['msg-lib']);
      },
    );
  });

  group('MySeatAssignmentCard', () {
    Widget wrap({
      required _FakeSessionController controller,
      required _InMemoryDeviceStore deviceStore,
      required _InMemorySeatAssignmentStore seatStore,
      required _FakeReminderScheduler scheduler,
      required SeatOccupancyChecker occupancyChecker,
      required SeatAssignmentService service,
      DateTime? clockNow,
      DateTime Function()? clock,
      double textScale = 1.0,
      bool autoCheckEnabled = false,
    }) {
      return ProviderScope(
        overrides: [
          sessionControllerProvider.overrideWith(() => controller),
          campusClockProvider.overrideWithValue(
            clock ?? () => clockNow ?? activeNow,
          ),
          studentCardDeviceStoreProvider.overrideWithValue(deviceStore),
          seatAssignmentStoreProvider.overrideWithValue(seatStore),
          seatReminderSchedulerProvider.overrideWithValue(scheduler),
          seatOccupancyCheckerProvider.overrideWithValue(occupancyChecker),
          seatAssignmentServiceProvider.overrideWithValue(service),
        ],
        child: MaterialApp(
          theme: themeData,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: Scaffold(
            body: MySeatAssignmentCard(autoCheckEnabled: autoCheckEnabled),
          ),
        ),
      );
    }

    SeatAssignmentService makeService(
      _InMemoryDeviceStore store,
      _FakeHeyoungAdapter adapter, {
      DateTime? now,
    }) {
      final heyoungClient = HeyoungStudentCardClient(
        deviceStore: store,
        origin: 'https://heyoung.example:18091',
        dio: Dio()..httpClientAdapter = adapter,
        cookieJar: CookieJar(),
      );
      return SeatAssignmentService(
        heyoungClient: heyoungClient,
        now: () => now ?? activeNow,
      );
    }

    SeatOccupancyChecker makeChecker(_FakeOccupancyAdapter adapter) {
      return SeatOccupancyChecker(
        dio: Dio()..httpClientAdapter = adapter,
        servers: const [
          'http://203.249.65.81/RoomStatus.aspx',
          'http://223.194.83.66/RoomStatus.aspx',
        ],
      );
    }

    test('앱을 켜며 저장된 학번을 불러와도 예약한 알림은 유지한다', () async {
      final scheduler = _FakeReminderScheduler();
      final controller = _FakeSessionController(const SessionState());
      final container = ProviderContainer(
        overrides: [
          sessionControllerProvider.overrideWith(() => controller),
          seatReminderSchedulerProvider.overrideWithValue(scheduler),
        ],
      );
      addTearDown(container.dispose);
      container.listen(seatAssignmentProvider, (_, _) {});

      controller.setUser('B123456', isLoggedIn: false);
      await container.pump();
      controller.setUser('B123456', isLoggedIn: true);
      await container.pump();
      expect(scheduler.cancelCalls, 0);

      controller.setUser('C654321', isLoggedIn: true);
      await container.pump();
      expect(scheduler.cancelCalls, 1);
    });

    testWidgets('is hidden when logged out', (tester) async {
      final deviceStore = _InMemoryDeviceStore();
      final adapter = _FakeHeyoungAdapter();
      final scheduler = _FakeReminderScheduler();
      final controller = _FakeSessionController(
        const SessionState(isLoggedIn: false),
      );

      await tester.pumpWidget(
        wrap(
          controller: controller,
          deviceStore: deviceStore,
          seatStore: _InMemorySeatAssignmentStore(),
          scheduler: scheduler,
          occupancyChecker: makeChecker(_FakeOccupancyAdapter()),
          service: makeService(deviceStore, adapter),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('my-seat-assignment-card')),
        findsNothing,
      );
      expect(adapter.calls, isEmpty);
    });

    testWidgets(
      'waits for consent, shows remaining time, schedules/cancels reminder, and keeps it on session expiry',
      (tester) async {
        final deviceStore = _InMemoryDeviceStore();
        final seatStore = _InMemorySeatAssignmentStore();
        final scheduler = _FakeReminderScheduler();
        final adapter = _FakeHeyoungAdapter();
        final controller = _FakeSessionController(
          const SessionState(isLoggedIn: true, userId: 'B123456'),
        );

        await tester.pumpWidget(
          wrap(
            controller: controller,
            deviceStore: deviceStore,
            seatStore: seatStore,
            scheduler: scheduler,
            occupancyChecker: makeChecker(_FakeOccupancyAdapter()),
            service: makeService(deviceStore, adapter),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('내 좌석'), findsOneWidget);
        expect(adapter.calls, isEmpty);

        await tester.tap(find.byKey(const ValueKey('my-seat-assignment-card')));
        await tester.pumpAndSettle();
        expect(find.text('헤이영 비공식 로그인'), findsOneWidget);
        expect(find.text('공식 헤이영 앱에서 로그아웃될 수 있어요.'), findsOneWidget);
        expect(find.text('동의하고 계속'), findsOneWidget);
        expect(adapter.calls, isEmpty);

        await tester.tap(find.text('동의하고 계속'));
        await tester.pumpAndSettle();
        expect(deviceStore.acceptedUsers, contains('B123456'));
        expect(find.text('동의하고 확인'), findsOneWidget);
        expect(find.text('최근 3일 알림 중 좌석 정보만 읽어요'), findsOneWidget);
        expect(find.textContaining('동의하면 만료 30분 전 알림이 켜지고'), findsOneWidget);
        expect(adapter.calls, isEmpty);

        await tester.tap(find.text('동의하고 확인'));
        await tester.pumpAndSettle();

        expect(seatStore.acceptedUsers, contains('B123456'));
        expect(deviceStore.acceptedUsers, contains('B123456'));

        expect(scheduler.permissionRequests, 1);
        expect(scheduler.scheduled.length, 1);
        expect(
          scheduler.scheduled.single.serverUrl,
          'http://203.249.65.81/RoomStatus.aspx',
        );
        expect(scheduler.scheduled.single.roomNo, '4');
        expect(find.text('노트북열람실2'), findsOneWidget);
        expect(find.text('147번'), findsOneWidget);
        expect(find.text('15:48까지 (2시간 48분 남음)'), findsOneWidget);
        expect(find.text('입실 11:48'), findsOneWidget);
        expect(find.text('15:18에 좌석 확인 후 알림'), findsOneWidget);
        expect(find.text('내 좌석 · 147번'), findsOneWidget);

        expect(
          tester
              .getSemantics(find.byKey(const ValueKey('seat-reminder-switch')))
              .label,
          startsWith('만료 30분 전 알림'),
        );

        final cancelsBeforeOff = scheduler.cancelCalls;
        await tester.tap(find.byKey(const ValueKey('seat-reminder-switch')));
        await tester.pumpAndSettle();
        expect(scheduler.cancelCalls, greaterThan(cancelsBeforeOff));
        expect(find.text('15:18에 좌석 확인 후 알림'), findsNothing);

        await tester.tap(find.byKey(const ValueKey('seat-reminder-switch')));
        await tester.pumpAndSettle();
        expect(find.text('15:18에 좌석 확인 후 알림'), findsOneWidget);

        final cancelsBeforeExpiry = scheduler.cancelCalls;
        controller.expireSession();
        await tester.pumpAndSettle();
        expect(scheduler.cancelCalls, cancelsBeforeExpiry);
        expect(
          find.byKey(const ValueKey('my-seat-assignment-card')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'detects early return from RoomStatus.aspx and cancels reminder',
      (tester) async {
        final deviceStore = _InMemoryDeviceStore()
          ..acceptedUsers.add('B123456');
        final seatStore = _InMemorySeatAssignmentStore()
          ..acceptedUsers.add('B123456')
          ..reminders['B123456'] = true;
        final scheduler = _FakeReminderScheduler();
        final adapter = _FakeHeyoungAdapter();
        final controller = _FakeSessionController(
          const SessionState(isLoggedIn: true, userId: 'B123456'),
        );

        await tester.pumpWidget(
          wrap(
            controller: controller,
            deviceStore: deviceStore,
            seatStore: seatStore,
            scheduler: scheduler,
            occupancyChecker: makeChecker(
              _FakeOccupancyAdapter(room4Html: _tBuildingRoom4EmptyHtml),
            ),
            service: makeService(deviceStore, adapter),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('my-seat-assignment-card')));
        await tester.pumpAndSettle();

        expect(find.text('이미 반납된 좌석으로 보여요'), findsOneWidget);
        expect(
          find.text('최근 기록 · 노트북열람실2 147번 (12월 8일 11:48~15:48)'),
          findsOneWidget,
        );
        expect(scheduler.scheduled, isEmpty);
        expect(scheduler.cancelCalls, greaterThan(0));
      },
    );

    testWidgets(
      'marks returned manually, keeps dismissed on same seat, and shows new extended seat',
      (tester) async {
        final deviceStore = _InMemoryDeviceStore()
          ..acceptedUsers.add('B123456');
        final seatStore = _InMemorySeatAssignmentStore()
          ..acceptedUsers.add('B123456');
        final scheduler = _FakeReminderScheduler();
        final adapter = _FakeHeyoungAdapter();
        final controller = _FakeSessionController(
          const SessionState(isLoggedIn: true, userId: 'B123456'),
        );

        await tester.pumpWidget(
          wrap(
            controller: controller,
            deviceStore: deviceStore,
            seatStore: seatStore,
            scheduler: scheduler,
            occupancyChecker: makeChecker(_FakeOccupancyAdapter()),
            service: makeService(deviceStore, adapter),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('my-seat-assignment-card')));
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('mark-seat-returned-button')),
        );
        await tester.pumpAndSettle();
        expect(find.text('반납 처리했어요'), findsOneWidget);
        expect(find.text('반납 처리 취소'), findsOneWidget);
        expect(scheduler.cancelCalls, greaterThan(0));

        await tester.tap(find.byKey(const ValueKey('refresh-my-seat-button')));
        await tester.pumpAndSettle();
        expect(find.text('반납 처리했어요'), findsOneWidget);

        adapter.pushMessages = [
          {
            'messageid': 'msg-3',
            'subject': _laterExtendedAssignmentMessage.subject,
            'body': _laterExtendedAssignmentMessage.body,
            'sender': _laterExtendedAssignmentMessage.sender,
            'psnm': _laterExtendedAssignmentMessage.senderName,
            'senddate': _laterExtendedAssignmentMessage.sentAtRaw,
          },
        ];
        await tester.tap(find.byKey(const ValueKey('refresh-my-seat-button')));
        await tester.pumpAndSettle();
        expect(find.text('17:05까지 (4시간 5분 남음)'), findsOneWidget);
      },
    );

    testWidgets(
      'undoes manual return, restores seat and reschedules reminder, and closes modal on logout',
      (tester) async {
        final deviceStore = _InMemoryDeviceStore()
          ..acceptedUsers.add('B123456');
        final seatStore = _InMemorySeatAssignmentStore()
          ..acceptedUsers.add('B123456')
          ..reminders['B123456'] = true;
        final scheduler = _FakeReminderScheduler();
        final adapter = _FakeHeyoungAdapter();
        final controller = _FakeSessionController(
          const SessionState(isLoggedIn: true, userId: 'B123456'),
        );

        await tester.pumpWidget(
          wrap(
            controller: controller,
            deviceStore: deviceStore,
            seatStore: seatStore,
            scheduler: scheduler,
            occupancyChecker: makeChecker(_FakeOccupancyAdapter()),
            service: makeService(deviceStore, adapter),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('my-seat-assignment-card')));
        await tester.pumpAndSettle();
        expect(scheduler.scheduled.length, 1);

        await tester.tap(
          find.byKey(const ValueKey('mark-seat-returned-button')),
        );
        await tester.pumpAndSettle();
        expect(find.text('반납 처리했어요'), findsOneWidget);

        await tester.tap(
          find.byKey(const ValueKey('undo-mark-seat-returned-button')),
        );
        await tester.pumpAndSettle();
        expect(find.text('147번'), findsOneWidget);
        expect(scheduler.scheduled.length, 2);

        controller.expireSession();
        await tester.pumpAndSettle();
        expect(find.byType(SeatAssignmentModalBody), findsNothing);
      },
    );

    testWidgets(
      'shows unassigned with recent record and preserves stale state on error',
      (tester) async {
        final deviceStore = _InMemoryDeviceStore()
          ..acceptedUsers.add('B123456');
        final seatStore = _InMemorySeatAssignmentStore()
          ..acceptedUsers.add('B123456');
        final adapter = _FakeHeyoungAdapter();
        final controller = _FakeSessionController(
          const SessionState(isLoggedIn: true, userId: 'B123456'),
        );

        await tester.pumpWidget(
          wrap(
            controller: controller,
            deviceStore: deviceStore,
            seatStore: seatStore,
            scheduler: _FakeReminderScheduler(),
            occupancyChecker: makeChecker(_FakeOccupancyAdapter()),
            service: makeService(deviceStore, adapter, now: expiredNow),
            clockNow: expiredNow,
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('my-seat-assignment-card')));
        await tester.pumpAndSettle();

        expect(find.text('현재 배정된 열람실 좌석이 없어요'), findsOneWidget);
        expect(
          find.text('최근 기록 · 노트북열람실2 147번 (12월 8일 11:48~15:48)'),
          findsOneWidget,
        );

        adapter.throwNetworkErrorOnPush = true;
        await tester.tap(find.byKey(const ValueKey('refresh-my-seat-button')));
        await tester.pumpAndSettle();

        expect(
          find.byTooltip('새 정보를 불러오지 못해 이전 배정을 보여드려요. 눌러서 다시 시도해요.'),
          findsOneWidget,
        );
      },
    );

    testWidgets('창이 열려 있을 때 알림을 눌러도 창을 하나만 둔다', (tester) async {
      final deviceStore = _InMemoryDeviceStore()..acceptedUsers.add('B123456');
      await tester.pumpWidget(
        wrap(
          controller: _FakeSessionController(
            const SessionState(isLoggedIn: true, userId: 'B123456'),
          ),
          deviceStore: deviceStore,
          seatStore: _InMemorySeatAssignmentStore()
            ..acceptedUsers.add('B123456'),
          scheduler: _FakeReminderScheduler(),
          occupancyChecker: makeChecker(_FakeOccupancyAdapter()),
          service: makeService(deviceStore, _FakeHeyoungAdapter()),
          autoCheckEnabled: true,
        ),
      );
      await tester.tap(find.byKey(const ValueKey('my-seat-assignment-card')));
      await tester.pumpAndSettle();
      expect(find.byType(SeatAssignmentModalBody), findsOneWidget);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(MySeatAssignmentCard)),
      );
      container.read(openMySeatRequestProvider.notifier).request();
      await tester.pumpAndSettle();
      expect(find.byType(SeatAssignmentModalBody), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('닫기'));
      await tester.pumpAndSettle();
      container.read(openMySeatRequestProvider.notifier).request();
      await tester.pumpAndSettle();
      expect(find.byType(SeatAssignmentModalBody), findsOneWidget);
    });

    testWidgets('퇴실 시각이 지난 좌석은 다시 열 때 새로 확인한다', (tester) async {
      final deviceStore = _InMemoryDeviceStore()..acceptedUsers.add('B123456');
      final adapter = _FakeHeyoungAdapter();
      var clock = activeNow;
      await tester.pumpWidget(
        wrap(
          controller: _FakeSessionController(
            const SessionState(isLoggedIn: true, userId: 'B123456'),
          ),
          deviceStore: deviceStore,
          seatStore: _InMemorySeatAssignmentStore()
            ..acceptedUsers.add('B123456'),
          scheduler: _FakeReminderScheduler(),
          occupancyChecker: makeChecker(_FakeOccupancyAdapter()),
          service: SeatAssignmentService(
            heyoungClient: HeyoungStudentCardClient(
              deviceStore: deviceStore,
              origin: 'https://heyoung.example:18091',
              dio: Dio()..httpClientAdapter = adapter,
              cookieJar: CookieJar(),
            ),
            now: () => clock,
          ),
          clock: () => clock,
        ),
      );
      final button = find.byKey(const ValueKey('my-seat-assignment-card'));
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('147번'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('닫기'));
      await tester.pumpAndSettle();
      final calls = adapter.calls.length;

      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(adapter.calls.length, calls);
      await tester.tap(find.bySemanticsLabel('닫기'));
      await tester.pumpAndSettle();

      clock = expiredNow;
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('147번'), findsNothing);
      expect(find.text('현재 배정된 열람실 좌석이 없어요'), findsOneWidget);
      expect(find.text('내 좌석 · 147번'), findsNothing);
    });

    testWidgets('배정 정보가 없어도 제목과 닫기 버튼을 보여준다', (tester) async {
      for (final state in const [
        SeatAssignmentState(isLoading: true),
        SeatAssignmentState(errorMessage: '연결하지 못했어요.'),
        SeatAssignmentState(),
      ]) {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: themeData,
              home: Scaffold(
                body: SeatAssignmentModalBody(
                  authBusy: false,
                  state: state,
                  onCheck: () {},
                ),
              ),
            ),
          ),
        );
        expect(find.text('내 좌석'), findsOneWidget);
        expect(find.bySemanticsLabel('닫기'), findsOneWidget);
        expect(find.byTooltip('닫기'), findsNothing);
        expect(
          find.byKey(const ValueKey('refresh-my-seat-button')),
          findsNothing,
        );
      }
    });

    testWidgets('renders without overflow at 320px width and 200% text scale', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final deviceStore = _InMemoryDeviceStore()..acceptedUsers.add('B123456');
      final seatStore = _InMemorySeatAssignmentStore()
        ..acceptedUsers.add('B123456');
      final adapter = _FakeHeyoungAdapter();
      final controller = _FakeSessionController(
        const SessionState(isLoggedIn: true, userId: 'B123456'),
      );

      await tester.pumpWidget(
        wrap(
          controller: controller,
          deviceStore: deviceStore,
          seatStore: seatStore,
          scheduler: _FakeReminderScheduler(),
          occupancyChecker: makeChecker(_FakeOccupancyAdapter()),
          service: makeService(deviceStore, adapter),
          textScale: 2.0,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('my-seat-assignment-card')));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('노트북열람실2'), findsOneWidget);
      expect(find.text('147번'), findsOneWidget);
    });

    test('findSampleSeat returns live occupied and empty seats', () async {
      final checker = SeatOccupancyChecker(
        dio: Dio()..httpClientAdapter = _FakeOccupancyAdapter(),
        servers: const ['http://203.249.65.81/RoomStatus.aspx'],
      );
      final occupied = await checker.findSampleSeat(occupied: true);
      expect(occupied?.roomNo, '1');
      expect(occupied?.seatNumber, '10');

      final empty = await checker.findSampleSeat(occupied: false);
      expect(empty?.roomNo, '1');
      expect(empty?.seatNumber, '147');
    });

    testWidgets(
      'allows enabling reminder switch while unassigned and schedules when a seat is later fetched',
      (tester) async {
        final deviceStore = _InMemoryDeviceStore()
          ..acceptedUsers.add('B123456');
        final seatStore = _InMemorySeatAssignmentStore()
          ..acceptedUsers.add('B123456');
        final scheduler = _FakeReminderScheduler();
        final adapter = _FakeHeyoungAdapter();
        final controller = _FakeSessionController(
          const SessionState(isLoggedIn: true, userId: 'B123456'),
        );

        await tester.pumpWidget(
          wrap(
            controller: controller,
            deviceStore: deviceStore,
            seatStore: seatStore,
            scheduler: scheduler,
            occupancyChecker: makeChecker(_FakeOccupancyAdapter()),
            service: makeService(deviceStore, adapter, now: expiredNow),
            clockNow: expiredNow,
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('my-seat-assignment-card')));
        await tester.pumpAndSettle();

        expect(find.text('현재 배정된 열람실 좌석이 없어요'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('seat-reminder-switch')));
        await tester.pumpAndSettle();
        expect(scheduler.permissionRequests, 1);
        expect(seatStore.reminders['B123456'], isTrue);
        expect(find.text('배정 중일 때 만료 30분 전에 알려드려요.'), findsOneWidget);

        adapter.pushMessages = [
          {
            'messageid': 'msg-3',
            'subject': _laterExtendedAssignmentMessage.subject,
            'body': _laterExtendedAssignmentMessage.body,
            'sender': _laterExtendedAssignmentMessage.sender,
            'psnm': _laterExtendedAssignmentMessage.senderName,
            'senddate': _laterExtendedAssignmentMessage.sentAtRaw,
          },
        ];
        await tester.tap(find.byKey(const ValueKey('refresh-my-seat-button')));
        await tester.pumpAndSettle();

        expect(find.text('17:05까지 (1시간 5분 남음)'), findsOneWidget);
        expect(scheduler.scheduled.length, 1);
      },
    );

    testWidgets(
      'auto-checks on tab entry only when notice accepted and reminder enabled, with 5-minute cooldown',
      (tester) async {
        // 1. Notice accepted, reminder OFF -> must NOT auto-check
        final deviceStore = _InMemoryDeviceStore()
          ..acceptedUsers.add('B123456');
        final seatStoreOff = _InMemorySeatAssignmentStore()
          ..acceptedUsers.add('B123456');
        final adapterOff = _FakeHeyoungAdapter();
        await tester.pumpWidget(
          wrap(
            controller: _FakeSessionController(
              const SessionState(isLoggedIn: true, userId: 'B123456'),
            ),
            deviceStore: deviceStore,
            seatStore: seatStoreOff,
            scheduler: _FakeReminderScheduler(),
            occupancyChecker: makeChecker(_FakeOccupancyAdapter()),
            service: makeService(deviceStore, adapterOff),
            autoCheckEnabled: true,
          ),
        );
        await tester.pumpAndSettle();
        expect(adapterOff.calls, isEmpty);

        // 2. Only Student Card QR notice accepted + reminder ON -> must NOT auto-check
        await tester.pumpWidget(const SizedBox());
        final seatStoreOn = _InMemorySeatAssignmentStore()
          ..reminders['B123456'] = true;
        final adapterUnaccepted = _FakeHeyoungAdapter();
        await tester.pumpWidget(
          wrap(
            controller: _FakeSessionController(
              const SessionState(isLoggedIn: true, userId: 'B123456'),
            ),
            deviceStore: deviceStore,
            seatStore: seatStoreOn,
            scheduler: _FakeReminderScheduler(),
            occupancyChecker: makeChecker(_FakeOccupancyAdapter()),
            service: makeService(deviceStore, adapterUnaccepted),
            autoCheckEnabled: true,
          ),
        );
        await tester.pumpAndSettle();
        expect(adapterUnaccepted.calls, isEmpty);

        // 3. Seat notice accepted AND reminder ON -> auto-checks once, enforces 5m cooldown, re-checks after 5m
        await tester.pumpWidget(const SizedBox());
        seatStoreOn.acceptedUsers.add('B123456');
        var clock = activeNow;
        final adapterOn = _FakeHeyoungAdapter();
        final scheduler = _FakeReminderScheduler();
        final heyoungClient = HeyoungStudentCardClient(
          deviceStore: deviceStore,
          origin: 'https://heyoung.example:18091',
          dio: Dio()..httpClientAdapter = adapterOn,
          cookieJar: CookieJar(),
        );
        final serviceOn = SeatAssignmentService(
          heyoungClient: heyoungClient,
          now: () => clock,
        );
        await tester.pumpWidget(
          wrap(
            controller: _FakeSessionController(
              const SessionState(
                isLoggedIn: true,
                userId: 'B123456',
                rememberMe: true,
              ),
            ),
            deviceStore: deviceStore,
            seatStore: seatStoreOn,
            scheduler: scheduler,
            occupancyChecker: makeChecker(_FakeOccupancyAdapter()),
            service: serviceOn,
            clock: () => clock,
            autoCheckEnabled: true,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('내 좌석 · 147번'), findsOneWidget);
        expect(scheduler.scheduled.length, 1);

        final pushCallsAfterFirst = adapterOn.calls
            .where((c) => c == 'HMS0102S01')
            .length;
        expect(pushCallsAfterFirst, 1);

        // Resume within 5 minutes -> skipped by cooldown
        clock = clock.add(const Duration(minutes: 4));
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
        expect(
          adapterOn.calls.where((c) => c == 'HMS0102S01').length,
          pushCallsAfterFirst,
        );

        // Resume after 5+ minutes -> auto-checks again
        clock = clock.add(const Duration(minutes: 2));
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
        expect(
          adapterOn.calls.where((c) => c == 'HMS0102S01').length,
          pushCallsAfterFirst + 1,
        );
      },
    );
  });
}
