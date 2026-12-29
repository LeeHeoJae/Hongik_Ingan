import 'dart:convert';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hongik_ingan/core/theme/theme.dart';
import 'package:hongik_ingan/features/auth/application/session_controller.dart';
import 'package:hongik_ingan/features/student_card/data/heyoung_password_cipher.dart';
import 'package:hongik_ingan/features/student_card/data/heyoung_student_card_client.dart';
import 'package:hongik_ingan/features/student_card/data/student_card_device_store.dart';
import 'package:hongik_ingan/features/student_card/domain/student_card_models.dart';
import 'package:hongik_ingan/features/student_card/presentation/student_card_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _testChallenge =
    'AbCdEf0123456789!@#\$%^&*()-_=+[]'
    '00112233445566778899aabbccddeeff'
    'fedcba98765432100123456789abcdef';

class _InMemoryDeviceStore extends StudentCardDeviceStore {
  String uuid = '11111111-2222-4333-8444-555555555555';
  final Set<String> acceptedUsers = {};

  @override
  Future<String> readOrCreateDeviceUuid() async => uuid;

  @override
  Future<bool> hasAcceptedNotice(String userId) async =>
      acceptedUsers.contains(userId.toUpperCase());

  @override
  Future<void> acceptNotice(String userId) async {
    acceptedUsers.add(userId.toUpperCase());
  }
}

class _FakeHeyoungAdapter implements HttpClientAdapter {
  final List<String> calls = [];
  final Map<String, Map<String, dynamic>> lastReqData = {};
  final Map<String, Map<String, dynamic>> lastReqCom = {};
  final Map<String, Map<String, dynamic>> lastHeaders = {};
  String loginBusinessCode = '000';
  String loginResponseId = 'b123456';
  String timerSeconds = '15';
  String? customQrPayload;
  int qrCounter = 0;
  int nextQrStatusCode = 200;
  bool throwNetworkErrorOnQr = false;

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
    lastHeaders[serviceId] = Map<String, dynamic>.from(options.headers);

    if (serviceId == 'HCO0501S03') {
      if (throwNetworkErrorOnQr) {
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
        );
      }
      if (nextQrStatusCode != 200) {
        final status = nextQrStatusCode;
        nextQrStatusCode = 200;
        return ResponseBody.fromString(
          jsonEncode({
            'RES_COM': {'tranState': 'N'},
            'RES_ERR': {'errorCode': 'ECM4007'},
          }),
          status,
        );
      }
    }

    final data = switch (serviceId) {
      'HCO0201S01' => {'enckey': _testChallenge},
      'HCO0204S01' => {
        'code': loginBusinessCode,
        'data': {'idno': loginResponseId},
      },
      'CMM0101S05' => {
        'data': [
          {'code2': timerSeconds},
        ],
      },
      'HCO0501S03' => {
        'qrcode': customQrPayload ?? 'QR-PAYLOAD-${++qrCounter}',
      },
      _ => <String, Object>{},
    };

    return ResponseBody.fromString(
      jsonEncode({
        'RES_COM': {'tranState': 'Y'},
        'RES_DAT': data,
      }),
      200,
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

  void signOutNow() {
    state = state.copyWith(isLoggedIn: false);
  }
}

HeyoungStudentCardClient _buildClient(
  _FakeHeyoungAdapter adapter,
  _InMemoryDeviceStore store, {
  DateTime Function()? now,
}) {
  final dio = Dio()..httpClientAdapter = adapter;
  return HeyoungStudentCardClient(
    deviceStore: store,
    origin: 'https://heyoung.example:18091',
    dio: dio,
    cookieJar: CookieJar(),
    now: now,
  );
}

void main() {
  group('encryptHeyoungPassword', () {
    test(
      'matches PBKDF2-SHA1 + AES-256-CBC OpenSSL vector with UTF-8 input',
      () {
        expect(
          encryptHeyoungPassword('홍대!pw#2026', _testChallenge),
          'r3sN2Cy0/dlKz+qzegTK2Q==',
        );
      },
    );

    test('rejects malformed challenge strings', () {
      expect(
        () => encryptHeyoungPassword('pw', 'short'),
        throwsFormatException,
      );
      final badHex = '${_testChallenge.substring(0, 95)}z';
      expect(() => encryptHeyoungPassword('pw', badHex), throwsFormatException);
      final nonAscii = '한${_testChallenge.substring(1)}';
      expect(
        () => encryptHeyoungPassword('pw', nonAscii),
        throwsFormatException,
      );
    });
  });

  group('HeyoungStudentCardClient', () {
    test(
      'completes 5-step login and reuses session without app-specific headers',
      () async {
        final adapter = _FakeHeyoungAdapter();
        final store = _InMemoryDeviceStore();
        var currentTime = DateTime(2026, 12, 22, 13, 0, 0);
        final client = _buildClient(adapter, store, now: () => currentTime);

        final first = await client.issueQr(
          studentId: 'b123456',
          password: '홍대!pw#2026',
        );

        expect(first.payload, 'QR-PAYLOAD-1');
        expect(first.validFor, const Duration(seconds: 15));
        expect(first.remainingSecondsAt(currentTime), 15);
        expect(adapter.calls, [
          'HCO0201S01',
          'HCO0112S02',
          'HCO0204S01',
          'CMM0101S05',
          'HCO0501S03',
        ]);
        expect(adapter.lastReqData['HCO0201S01']!['localeVersion'], '');
        expect(
          adapter.lastHeaders['HCO0501S03']!.containsKey('X-Requested-With'),
          isFalse,
        );
        expect(
          adapter.lastHeaders['HCO0501S03']!['User-Agent'],
          isNot(contains('Heyoung')),
        );
        expect(
          adapter.lastReqData['HCO0204S01']!['pass'],
          'r3sN2Cy0/dlKz+qzegTK2Q==',
        );
        expect(adapter.lastReqData['HCO0204S01']!['moco'], store.uuid);
        expect(adapter.lastReqCom['HCO0501S03']!['univCd'], 'HIUV');

        adapter.calls.clear();
        currentTime = currentTime.add(const Duration(minutes: 6));
        final second = await client.issueQr(
          studentId: 'B123456',
          password: '홍대!pw#2026',
        );
        expect(second.payload, 'QR-PAYLOAD-2');
        expect(adapter.calls, ['HCO0501S03']);
      },
    );

    test('re-authenticates once when QR call returns HTTP 403', () async {
      final adapter = _FakeHeyoungAdapter();
      final store = _InMemoryDeviceStore();
      final client = _buildClient(adapter, store);

      await client.issueQr(studentId: 'B123456', password: 'pw');
      adapter
        ..calls.clear()
        ..nextQrStatusCode = 403;

      final refreshed = await client.issueQr(
        studentId: 'B123456',
        password: 'pw',
      );
      expect(refreshed.payload, 'QR-PAYLOAD-2');
      expect(adapter.calls, [
        'HCO0501S03',
        'HCO0201S01',
        'HCO0112S02',
        'HCO0204S01',
        'CMM0101S05',
        'HCO0501S03',
      ]);
    });

    test('QR과 알림 조회가 겹치면 한 번만 로그인하고 차례로 처리한다', () async {
      final adapter = _FakeHeyoungAdapter()..loginBusinessCode = '999';
      final client = _buildClient(adapter, _InMemoryDeviceStore());
      Future<Object> messages() => client.fetchPushMessages(
        studentId: 'B123456',
        password: 'pw',
        startDate: '20261221',
        endDate: '20261223',
      );

      // 앞선 요청이 실패해도 다음 요청은 이어서 처리한다.
      final failed = expectLater(
        messages(),
        throwsA(isA<StudentCardFailure>()),
      );
      final next = failed.then((_) {
        adapter
          ..loginBusinessCode = '000'
          ..calls.clear();
        return Future.wait([
          client.issueQr(studentId: 'B123456', password: 'pw'),
          messages(),
        ]);
      });
      await next;
      expect(adapter.calls, [
        'HCO0201S01',
        'HCO0112S02',
        'HCO0204S01',
        'CMM0101S05',
        'HCO0501S03',
        'HMS0102S01',
      ]);
    });

    test('accepts business code 002 when account id matches', () async {
      final adapter = _FakeHeyoungAdapter()..loginBusinessCode = '002';
      final store = _InMemoryDeviceStore();
      final client = _buildClient(adapter, store);

      final qr = await client.issueQr(studentId: 'B123456', password: 'pw');
      expect(qr.payload, 'QR-PAYLOAD-1');
    });

    test(
      'rejects unknown business code or mismatched id without requesting QR',
      () async {
        final adapter = _FakeHeyoungAdapter()..loginBusinessCode = '999';
        final store = _InMemoryDeviceStore();
        final client = _buildClient(adapter, store);

        await expectLater(
          client.issueQr(studentId: 'B123456', password: 'pw'),
          throwsA(
            isA<StudentCardFailure>().having(
              (e) => e.kind,
              'kind',
              StudentCardFailureKind.authenticationFailed,
            ),
          ),
        );
        expect(adapter.calls, isNot(contains('HCO0501S03')));

        adapter
          ..calls.clear()
          ..loginBusinessCode = '000'
          ..loginResponseId = 'C999999';
        await expectLater(
          client.issueQr(studentId: 'B123456', password: 'pw'),
          throwsA(isA<StudentCardFailure>()),
        );
        expect(adapter.calls, isNot(contains('HCO0501S03')));
      },
    );

    test('resetSession clears cached session and forces fresh login', () async {
      final adapter = _FakeHeyoungAdapter();
      final store = _InMemoryDeviceStore();
      final client = _buildClient(adapter, store);

      await client.issueQr(studentId: 'B123456', password: 'pw');
      await client.resetSession();
      adapter.calls.clear();

      await client.issueQr(studentId: 'B123456', password: 'pw');
      expect(adapter.calls, contains('HCO0204S01'));
    });

    test('falls back to 30s when MOBILE_TIMER is out of bounds', () async {
      final adapter = _FakeHeyoungAdapter()..timerSeconds = '999';
      final store = _InMemoryDeviceStore();
      final client = _buildClient(adapter, store);

      final tooHigh = await client.issueQr(
        studentId: 'B123456',
        password: 'pw',
      );
      expect(tooHigh.validFor, const Duration(seconds: 30));

      await client.resetSession();
      adapter.timerSeconds = '2';
      final tooLow = await client.issueQr(studentId: 'B123456', password: 'pw');
      expect(tooLow.validFor, const Duration(seconds: 30));
    });

    test('rejects oversized QR payloads', () async {
      final adapter = _FakeHeyoungAdapter()..customQrPayload = 'A' * 513;
      final store = _InMemoryDeviceStore();
      final client = _buildClient(adapter, store);

      await expectLater(
        client.issueQr(studentId: 'B123456', password: 'pw'),
        throwsA(
          isA<StudentCardFailure>().having(
            (e) => e.kind,
            'kind',
            StudentCardFailureKind.protocolError,
          ),
        ),
      );
    });
  });

  group('StudentCardModalView', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    Widget wrap({
      required Widget child,
      required _FakeSessionController controller,
      ThemeData? theme,
      double textScale = 1.0,
    }) {
      return ProviderScope(
        overrides: [sessionControllerProvider.overrideWith(() => controller)],
        child: MaterialApp(
          theme: theme ?? themeData,
          builder: (context, content) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: content!,
          ),
          home: Scaffold(body: child),
        ),
      );
    }

    testWidgets(
      'waits for notice acceptance, then displays QR and boosts brightness',
      (tester) async {
        final adapter = _FakeHeyoungAdapter()..timerSeconds = '20';
        final store = _InMemoryDeviceStore();
        final brightnessEvents = <bool>[];
        final controller = _FakeSessionController(
          const SessionState(isLoggedIn: true, userId: 'B123456'),
        );

        await tester.pumpWidget(
          wrap(
            controller: controller,
            child: StudentCardModalView(
              userId: 'B123456',
              sheetPresentation: true,
              client: _buildClient(adapter, store),
              deviceStore: store,
              resolveCredentials: () async => ('B123456', 'pw'),
              setBrightnessBoost: (enabled) async =>
                  brightnessEvents.add(enabled),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(adapter.calls, isEmpty);
        expect(find.text('동의하고 보기'), findsOneWidget);

        await tester.tap(find.text('동의하고 보기'));
        await tester.pumpAndSettle();

        expect(store.acceptedUsers, contains('B123456'));
        expect(find.bySemanticsLabel('학생증 QR 코드'), findsOneWidget);
        expect(find.textContaining('유효시간'), findsOneWidget);
        expect(brightnessEvents.last, isTrue);

        await tester.pumpWidget(const SizedBox());
        expect(brightnessEvents.last, isFalse);
      },
    );

    testWidgets('centers the QR code in the wide dialog', (tester) async {
      final adapter = _FakeHeyoungAdapter()..timerSeconds = '20';
      final store = _InMemoryDeviceStore()..acceptedUsers.add('B123456');
      final controller = _FakeSessionController(
        const SessionState(isLoggedIn: true, userId: 'B123456'),
      );

      await tester.pumpWidget(
        wrap(
          controller: controller,
          child: StudentCardModalView(
            userId: 'B123456',
            sheetPresentation: false,
            client: _buildClient(adapter, store),
            deviceStore: store,
            resolveCredentials: () async => ('B123456', 'pw'),
            setBrightnessBoost: (_) async {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      final view = tester.getRect(find.byType(StudentCardModalView));
      expect(view.width, greaterThan(352));
      expect(
        tester.getRect(find.bySemanticsLabel('학생증 QR 코드')).center.dx,
        closeTo(view.center.dx, 0.5),
      );

      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('clears QR on pause and reloads on resume', (tester) async {
      final adapter = _FakeHeyoungAdapter()..timerSeconds = '20';
      final store = _InMemoryDeviceStore()..acceptedUsers.add('B123456');
      final brightnessEvents = <bool>[];
      final controller = _FakeSessionController(
        const SessionState(isLoggedIn: true, userId: 'B123456'),
      );

      await tester.pumpWidget(
        wrap(
          controller: controller,
          child: StudentCardModalView(
            userId: 'B123456',
            sheetPresentation: false,
            client: _buildClient(adapter, store),
            deviceStore: store,
            resolveCredentials: () async => ('B123456', 'pw'),
            setBrightnessBoost: (enabled) async =>
                brightnessEvents.add(enabled),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('학생증 QR 코드'), findsOneWidget);
      expect(adapter.qrCounter, 1);

      // Transition through inactive first because Flutter stops pumping frames
      // once the lifecycle reaches paused.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(brightnessEvents, [true, false]);
      expect(find.bySemanticsLabel('학생증 QR 코드'), findsNothing);
      expect(find.byIcon(Icons.error_outline_rounded), findsNothing);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(brightnessEvents.last, isFalse);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(adapter.qrCounter, 2);
      expect(find.bySemanticsLabel('학생증 QR 코드'), findsOneWidget);
      expect(brightnessEvents.last, isTrue);

      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('auto-refreshes when QR expires', (tester) async {
      final adapter = _FakeHeyoungAdapter()..timerSeconds = '5';
      final store = _InMemoryDeviceStore()..acceptedUsers.add('B123456');
      var clock = DateTime(2026, 12, 22, 13, 0, 0);
      final controller = _FakeSessionController(
        const SessionState(isLoggedIn: true, userId: 'B123456'),
      );

      await tester.pumpWidget(
        wrap(
          controller: controller,
          child: StudentCardModalView(
            userId: 'B123456',
            sheetPresentation: true,
            client: _buildClient(adapter, store, now: () => clock),
            deviceStore: store,
            resolveCredentials: () async => ('B123456', 'pw'),
            setBrightnessBoost: (_) async {},
            now: () => clock,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(adapter.qrCounter, 1);

      clock = clock.add(const Duration(seconds: 6));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      expect(adapter.qrCounter, 2);
      expect(find.bySemanticsLabel('학생증 QR 코드'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets(
      'shows retry for network error and hides retry for missing credentials',
      (tester) async {
        final adapter = _FakeHeyoungAdapter()..throwNetworkErrorOnQr = true;
        final store = _InMemoryDeviceStore()..acceptedUsers.add('B123456');
        final controller = _FakeSessionController(
          const SessionState(isLoggedIn: true, userId: 'B123456'),
        );

        await tester.pumpWidget(
          wrap(
            controller: controller,
            child: StudentCardModalView(
              userId: 'B123456',
              sheetPresentation: true,
              client: _buildClient(adapter, store),
              deviceStore: store,
              resolveCredentials: () async => ('B123456', 'pw'),
              setBrightnessBoost: (_) async {},
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('다시 시도'), findsOneWidget);

        await tester.pumpWidget(
          wrap(
            controller: controller,
            child: StudentCardModalView(
              key: const ValueKey('missing-creds'),
              userId: 'B123456',
              sheetPresentation: true,
              client: _buildClient(adapter, store),
              deviceStore: store,
              resolveCredentials: () async => null,
              setBrightnessBoost: (_) async {},
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.bySemanticsLabel('로그아웃한 뒤 정보 저장을 켜고 다시 로그인해 주세요.'),
          findsOneWidget,
        );
        expect(find.text('다시 시도'), findsNothing);
      },
    );

    testWidgets('closes modal immediately on logout', (tester) async {
      final adapter = _FakeHeyoungAdapter();
      final store = _InMemoryDeviceStore()..acceptedUsers.add('B123456');
      final controller = _FakeSessionController(
        const SessionState(isLoggedIn: true, userId: 'B123456'),
      );

      await tester.pumpWidget(
        wrap(
          controller: controller,
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => Dialog(
                  child: StudentCardModalView(
                    userId: 'B123456',
                    sheetPresentation: false,
                    client: _buildClient(adapter, store),
                    deviceStore: store,
                    resolveCredentials: () async => ('B123456', 'pw'),
                    setBrightnessBoost: (_) async {},
                  ),
                ),
              ),
              child: const Text('열기'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      expect(find.byType(StudentCardModalView), findsOneWidget);

      controller.signOutNow();
      await tester.pumpAndSettle();
      expect(find.byType(StudentCardModalView), findsNothing);
    });

    testWidgets('renders without overflow at 320px width and 200% text scale', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final adapter = _FakeHeyoungAdapter();
      final store = _InMemoryDeviceStore()..acceptedUsers.add('B123456');
      final controller = _FakeSessionController(
        const SessionState(isLoggedIn: true, userId: 'B123456'),
      );

      await tester.pumpWidget(
        wrap(
          controller: controller,
          textScale: 2.0,
          child: Column(
            children: [
              Expanded(
                child: StudentCardModalView(
                  userId: 'B123456',
                  sheetPresentation: true,
                  client: _buildClient(adapter, store),
                  deviceStore: store,
                  resolveCredentials: () async => ('B123456', 'pw'),
                  setBrightnessBoost: (_) async {},
                ),
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.bySemanticsLabel('학생증 QR 코드'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
