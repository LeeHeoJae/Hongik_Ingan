import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/time/campus_clock.dart';
import 'widgets/home_campus_summary.dart';

/// 기간은 매년 반복하는 `MM-DD` 또는 한 번만 쓰는 `YYYY-MM-DD`이며 양 끝을 포함한다.
typedef HomeSplashEvent = ({String from, String to, String text});
typedef HomeSplashFeed = ({
  List<HomeSplashEvent> events,
  List<String> messages,
});

/// 배포 없이 추가한 문구. 받지 못하면 앱에 내장된 문구만 쓴다.
final homeSplashFeedProvider = FutureProvider.autoDispose<HomeSplashFeed>((
  ref,
) async {
  // 켜 둔 앱에도 새 문구가 들어오도록 시각이 바뀔 때마다 다시 받는다.
  ref.watch(
    homeCampusTimeProvider.select((now) => (campusDateKey(now), now.hour)),
  );
  final dio = Dio(
    BaseOptions(
      baseUrl: kIsWeb
          ? ''
          : const String.fromEnvironment(
              'VOTE_API_BASE_URL',
              defaultValue: 'https://hongik-ingan.vercel.app',
            ),
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 15),
    ),
  );
  ref.onDispose(dio.close);
  final response = await dio.get<Map<String, dynamic>>('/api/splash');
  return parseHomeSplashFeed(response.data!);
}, retry: (_, _) => null);

HomeSplashFeed parseHomeSplashFeed(Map<String, dynamic> json) => (
  events: [
    for (final event in json['events'] as List)
      (
        from: event['from'] as String,
        to: event['to'] as String,
        text: event['text'] as String,
      ),
  ],
  messages: (json['messages'] as List).cast<String>(),
);

final homeSplashMessagesProvider = Provider.autoDispose<List<String>>(
  (ref) => [
    ...homeSplashMessages,
    ...?ref.watch(homeSplashFeedProvider).value?.messages,
  ],
);

/// 오늘 먼저 보여 줄 문구. 서버에서 받은 이벤트가 내장 이벤트보다 우선한다.
final homeSplashEventProvider = Provider.autoDispose<String?>(
  (ref) => homeSplashEventFor(
    ref.watch(homeCampusTimeProvider.select(campusDateKey)),
    [...?ref.watch(homeSplashFeedProvider).value?.events, ...homeSplashEvents],
  ),
);

String? homeSplashEventFor(String today, Iterable<HomeSplashEvent> events) {
  for (final (:from, :to, :text) in events) {
    final day = from.length == 5 ? today.substring(5) : today;
    final started = day.compareTo(from) >= 0;
    final open = day.compareTo(to) <= 0;
    // `12-30`~`01-02`처럼 해를 넘기는 기간도 허용한다.
    if (from.compareTo(to) <= 0 ? started && open : started || open) {
      return text;
    }
  }
  return null;
}

const homeSplashEvents = <HomeSplashEvent>[
  (from: '01-01', to: '01-01', text: '새해 복 많이 받으세요!'),
  (from: '02-14', to: '02-14', text: '초콜릿은 셀프!'),
  (from: '03-14', to: '03-14', text: '3.141592...'),
  (from: '04-01', to: '04-01', text: '이 문구는 거짓말입니다!'),
  (from: '05-05', to: '05-05', text: '마음만은 어린이!'),
  (from: '10-09', to: '10-09', text: '세종대왕님 감사합니다!'),
  (from: '10-31', to: '10-31', text: '으스스스스! 오싹!'),
  (from: '11-11', to: '11-11', text: '빼빼로 1개 획득!'),
  (from: '12-24', to: '12-25', text: '메리 크리스마스!'),
  (from: '12-31', to: '12-31', text: '올해도 수고했어!'),
];

const homeSplashMessages = <String>[
  '과제, 또 왔어?',
  '아 맞다, 과제!',
  '팀플 전원 접속?',
  '엘베 대기 보스전!',
  '50분만 되면 엘베 전쟁!',
  '계단도 운동이다!',
  '공강 만세!',
  '공강은 짧고 점심은 길다!',
  '오늘의 버프: 공강!',
  '수업 끝, 과제 시작!',
  '수업 끝, 복습 시작!',
  '수업 끝, 놀자!',
  '퀘스트 완료: 등교!',
  '상태 이상: 과제 밀림',
  '상태 이상: 졸림',
  '상태 이상: 집 가고 싶음',
  '밥 먹고 한 바퀴',
  'Hello World!',
  '기분 따라 메뉴!',
  '학식 가성비, 찾는 중...',
  '종강까지 로딩 중...',
  '과제할 시간이야...',
  '공부할 시간이야...',
  '캠퍼스가 미로인가요?',
  '시작이 반이면 지금 반!',
  '가만히 있어도 중간이다!',
  '과제도 식후경!',
  '릴스 하나만 더...',
  '졸업은 장기 퀘스트!',
  '파일명: 최종_진짜!',
  '남의 속도는 남의 것!',
  '성적이 전부는 아냐!',
  '거절해도 괜찮아!',
  '도움을 청해도 돼!',
  '진로는 바뀌어도 돼!',
  '관심 분야는 경험부터!',
  '작은 성취도 기록!',
  '결과보다 과정도 기록!',
  '팀플 약속은 글로!',
  '모르면 물어봐도 돼!',
  '계획은 고쳐도 돼!',
  '잠은 필수 준비물!',
  '막히면 일단 표시!',
  '어깨도 좀 펴자!',
  '쉬어도 돼!',
  '전시 한 바퀴, 영감 충전!',
  '빈칸도 계획이야!',
  '밥 먹고 다시 시작!',
  '마감 직전, 도파민 폭주!',
  '팀플 단톡의 정적...',
  '카페인: 임시저장',
  '생각은 만땅, 배터리 3%',
  '책상과 합체!',
  '수업은 끝, 질문은 남았다!',
  '메일 제목도 과제다!',
  '저장했나? 지금 확인!',
  '메뉴 고민은 로딩 중...',
  '강의실 도착, 자리 없음!',
  '오늘의 공강, 어디 갔지?',
  '공강에 뭘 했더라?',
  '수업은 들었고 필기는...',
  '과제 파일: 최종2',
  '일단 앉으면 시작한 거야!',
  '홍익 버프 발동!',
  '널리 이롭게, 오늘도!',
  '가끔은 익숙한 메뉴!',
  '가성비 학식, 발견!',
  '캠퍼스 산책, 경험치+1!',
  '오늘의 미션: 무사 귀가!',
  '홍하예프!',
  '아 증바람 마렵다...',
  '아 집 가고 싶다...',
  '아 공부하기 싫다...',
  '아뇨아뇨아뇨',
  '나다싶',
  '해야 되나? → 해라.',
  '해도 될까? → 하지 마라.',
  '문제는 과제, 해답은 아직...',
  '끝까지 처음처럼!',
  '출석했나? 진짜로?',
  '결과 확인까지가 출석!',
  '이건 로딩이 아니야!',
  '고장 아님! 원래 이래!',
  '놀랍게도 의도된 동작!',
  '방금 그거 봤어?',
  '아무 일도 없었습니다!',
  '이걸 읽을 줄이야!',
  '출석 결과를 절대 확인해!',
  '버그인 줄 알았지?',
  '이 문구는 정상 작동 중!',
  '신속 출결!',
  '뉴진스의 하잎보이요.',
  '담배는 흡연장에서..',
  '"야 일찍 일어나야 성공해, 안 그래?"',
  '방구석 허재',
  '이 이야기의 주인공은 너야',
  'Also try Minecraft!',
  'Flutter로 만들어짐.',
  '공부 빼고 다 재밌다.',
  'Simple is the best.',
  '기말은 뒤집는 곳이 아니다.',
  '열람실은 수면실이 아니다.',
  '교수님도 사람이다.',
  'F도 학점이다.',
  '수업 시간은 자는 시간이 아니다.',
  '수업 시간은 카톡 시간이 아니다.',
  'F는 Future의 F다.',
  '안 하면서 결과만 바란다.',
  'AI보다 내가 나은 게 뭐지..?',
  '성적은 거짓말하지 않는다.',
  'All is Well',
  'Make Hongik Great Again.',
  'My life for Hongik!',
  '드디어 올 것이 왔군..',
  'Not Enough Energy',
  'Show me the money',
  'zi존센 나 자신.',
  '나 혼자만 공강',
  '크리퍼보다 무서운 팀플!',
  '다이아 대신 A+!',
  '100% 순수 학식!',
  '오늘 학식 투표했어?',
  '열람실 빈자리, 앱에서 확인!',
];
