final class ReleaseChangelogEntry {
  const ReleaseChangelogEntry({required this.version, required this.items});

  final String version;
  final List<String> items;
}

const releaseChangelogs = <String, ReleaseChangelogEntry>{
  '1.7.0': ReleaseChangelogEntry(
    version: '1.7.0',
    items: [
      '열람실 내 좌석 만료 알림과 좌석 조회 안정성을 개선했어요.',
      '열람실 좌석 추이 그래프를 24시까지 확인할 수 있어요.',
      '출결·학식·열람실 화면의 색상과 안내 문구를 더 간결하게 다듬었어요.',
    ],
  ),
};

ReleaseChangelogEntry? changelogForUpdate({
  required String currentVersion,
  required String? lastSeenVersion,
}) {
  final current = currentVersion.trim();
  final previous = lastSeenVersion?.trim() ?? '';
  if (current.isEmpty || previous.isEmpty || previous == current) {
    return null;
  }
  return releaseChangelogs[current];
}
