/// 디버그 모드에서 고를 수 있는 학기.
enum TimetableTerm {
  first('1학기', '1학기'),
  second('2학기', '2학기'),
  summer('여름계절', '(하계|여름)'),
  winter('겨울계절', '동계');

  const TimetableTerm(this.label, this._headingName);

  final String label;

  /// 학교 시간표 제목에서 `학년도` 뒤에 오는 이름.
  final String _headingName;

  bool get seasonal => this == summer || this == winter;

  /// 학교 시간표 페이지가 이 학기를 보여주는지 여부.
  bool isShownIn(String pageText) =>
      RegExp('학년도\\s*$_headingName').hasMatch(pageText);
}
