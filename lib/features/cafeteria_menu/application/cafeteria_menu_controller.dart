import 'package:hongik_ingan/core/network/school_request_options.dart';
import 'package:hongik_ingan/core/time/campus_clock.dart';
import 'package:hongik_ingan/features/cafeteria_menu/data/cafeteria_menu_service.dart';
import 'package:hongik_ingan/features/cafeteria_menu/domain/cafeteria_menu.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'cafeteria_menu_controller.g.dart';

const Object _unset = Object();

class CafeteriaMenuState {
  const CafeteriaMenuState({
    required this.baseDate,
    required this.selectedDate,
    required this.dates,
    this.isLoading = false,
    this.menus = const [],
    this.selectedCafeteriaName,
    this.error,
    this.fetchedAt,
  });

  final DateTime baseDate;
  final DateTime selectedDate;
  final List<DateTime> dates;
  final bool isLoading;
  final List<DailyMenu> menus;
  final String? selectedCafeteriaName;
  final String? error;
  final DateTime? fetchedAt;

  bool get hasSelectedError =>
      (selectedMenu == null && error != null) ||
      selectedMenu?.refreshError != null ||
      selectedMenu?.status == MenuDayStatus.parseFailed ||
      selectedMenu?.status == MenuDayStatus.networkError;

  bool get isShowingCurrentWeek =>
      baseDate.weekday >= DateTime.saturday &&
      dates.isNotEmpty &&
      MenuDateRange.isSameDate(
        dates.first,
        MenuDateRange.currentWeekdaysFor(baseDate).first,
      );

  DailyMenu? get selectedMenu {
    for (final menu in menus) {
      if (MenuDateRange.isSameDate(menu.date, selectedDate)) {
        return menu;
      }
    }
    return null;
  }

  CafeteriaMenu? get selectedCafeteria {
    final menu = selectedMenu;
    if (menu == null || menu.cafeterias.isEmpty) {
      return null;
    }
    for (final cafeteria in menu.cafeterias) {
      if (cafeteria.name == selectedCafeteriaName) {
        return cafeteria;
      }
    }
    return _defaultCafeteria(menu) ?? menu.cafeterias.first;
  }

  CafeteriaMenuState copyWith({
    DateTime? baseDate,
    DateTime? selectedDate,
    List<DateTime>? dates,
    bool? isLoading,
    List<DailyMenu>? menus,
    Object? selectedCafeteriaName = _unset,
    Object? error = _unset,
    Object? fetchedAt = _unset,
  }) {
    return CafeteriaMenuState(
      baseDate: baseDate ?? this.baseDate,
      selectedDate: selectedDate ?? this.selectedDate,
      dates: dates ?? this.dates,
      isLoading: isLoading ?? this.isLoading,
      menus: menus ?? this.menus,
      selectedCafeteriaName: identical(selectedCafeteriaName, _unset)
          ? this.selectedCafeteriaName
          : selectedCafeteriaName as String?,
      error: identical(error, _unset) ? this.error : error as String?,
      fetchedAt: identical(fetchedAt, _unset)
          ? this.fetchedAt
          : fetchedAt as DateTime?,
    );
  }

  static CafeteriaMenu? _defaultCafeteria(DailyMenu? menu) {
    if (menu == null || menu.cafeterias.isEmpty) {
      return null;
    }
    for (final cafeteria in menu.cafeterias) {
      if (cafeteria.isDormitory) {
        return cafeteria;
      }
    }
    return menu.cafeterias.first;
  }

  /// 현재 [menu]에서 실제로 선택 가능한 식당 이름을 반환.
  ///
  /// [preferredName]가 존재한다면 [preferredName]을 반환하고,
  /// 존재하지 않는다면 유효한 식당을 반환한다.
  /// 식당 정보가 없는 날에는 다음 날짜에서도 선호 식당을 유지할 수 있도록
  /// [preferredName]을 그대로 보존한다.
  static String? _resolveCafeteriaName(DailyMenu? menu, String? preferredName) {
    if (menu == null || menu.cafeterias.isEmpty) {
      return preferredName;
    }
    if (preferredName != null &&
        menu.cafeterias.any((cafeteria) => cafeteria.name == preferredName)) {
      return preferredName;
    }
    return _defaultCafeteria(menu)?.name;
  }
}

@Riverpod(keepAlive: true)
class CafeteriaMenuController extends _$CafeteriaMenuController {
  late CafeteriaMenuService _cafeteriaMenuService;
  late DateTime Function() _clock;

  Future<void>? _inflightFetch;
  bool _inflightFetchForced = false;
  final Map<DateTime, ({Future<void> future, bool forceRefresh})>
  _inflightDayFetches = {};
  final Map<DateTime, String> _menuCacheDays = {};
  DateTime? _requestBaseDate;
  String? _requestCacheDay;
  int _requestGeneration = 0;

  @override
  CafeteriaMenuState build() {
    _requestGeneration++;
    _requestBaseDate = null;
    _requestCacheDay = null;
    _inflightFetch = null;
    _inflightFetchForced = false;
    _inflightDayFetches.clear();
    _menuCacheDays.clear();
    _cafeteriaMenuService = ref.watch(cafeteriaMenuServiceProvider);
    _clock = ref.watch(campusClockProvider);
    final today = MenuDateRange.dateOnly(_clock());
    return CafeteriaMenuState(
      baseDate: today,
      selectedDate: MenuDateRange.initialSelectedDateFor(today),
      dates: MenuDateRange.displayWeekdaysFor(today),
    );
  }

  /// [baseDate] 기준으로 주간 메뉴 중 조회하지 않은 메뉴를 불러옴.
  ///
  /// 첫 화면에서 이미 조회한 오늘 메뉴를 유지한 채,
  /// 메뉴를 펼쳤을 때 나머지 날짜를 병렬로 채운다.
  /// 같은 기준일의 메뉴가 이미 있다면 다시 요청하지 않는다.
  /// 중복 네트워크 요청을 방지한다.
  /// [forceRefresh]가 참이면 기존 메뉴가 있어도 새로 조회한다.
  Future<void> fetchMenus({DateTime? baseDate, bool forceRefresh = false}) {
    final base = MenuDateRange.dateOnly(baseDate ?? _clock());
    final cacheDay = campusDateKey(_clock());
    final generation = _prepareRequest(base, cacheDay);
    if (_inflightFetch != null) {
      if (!forceRefresh || _inflightFetchForced) {
        return _inflightFetch!;
      }
      return _inflightFetch!
          .then<void>((_) {}, onError: (Object _) {})
          .then((_) => fetchMenus(baseDate: base, forceRefresh: true));
    }
    if (base.weekday >= DateTime.saturday) {
      final fetchedAt = state.fetchedAt;
      if (!forceRefresh &&
          state.baseDate == base &&
          fetchedAt != null &&
          _clock().difference(fetchedAt) < const Duration(minutes: 5) &&
          state.dates.every((date) => _hasReadableMenu(date, cacheDay))) {
        return Future<void>.value();
      }
      final request = _performWeekendFetch(
        base,
        cacheDay,
        forceRefresh,
        generation,
      );
      _inflightFetch = request;
      _inflightFetchForced = forceRefresh;
      return request.whenComplete(() {
        if (identical(_inflightFetch, request)) {
          _inflightFetch = null;
          _inflightFetchForced = false;
        }
        _stopLoadingIfIdle();
      });
    }
    final targets = MenuDateRange.displayWeekdaysFor(base)
        .where((date) => forceRefresh || !_hasReadableMenu(date, cacheDay))
        .toList(growable: false);
    if (targets.isEmpty) return Future<void>.value();

    final request = Future.wait(
      targets.map(
        (date) =>
            fetchMenuForDate(date, baseDate: base, forceRefresh: forceRefresh),
      ),
    );
    _inflightFetch = request;
    _inflightFetchForced = forceRefresh;

    return request.whenComplete(() {
      if (identical(_inflightFetch, request)) {
        _inflightFetch = null;
        _inflightFetchForced = false;
      }
      _stopLoadingIfIdle();
    });
  }

  Future<void> _performWeekendFetch(
    DateTime base,
    String cacheDay,
    bool forceRefresh,
    int generation,
  ) async {
    state = state.copyWith(
      baseDate: base,
      menus: _retainMenus(state.menus, base),
      isLoading: true,
      error: null,
    );
    final responseMenus = await _cafeteriaMenuService.fetchMenus(
      baseDate: base,
      cacheMode: forceRefresh
          ? NetworkCacheMode.revalidate
          : NetworkCacheMode.preferCache,
    );
    if (!ref.mounted || generation != _requestGeneration) return;
    final List<DailyMenu> menus;
    if (responseMenus.every((menu) => !menu.isReadable) &&
        state.menus.any((menu) => menu.isReadable)) {
      // Keep the displayed week, including a previously loaded weekend fallback.
      final message = responseMenus.first.message ?? '식당 메뉴를 불러오지 못했어요.';
      menus = List.unmodifiable([
        for (final date in state.dates)
          _retainOnFailure(
            DailyMenu.failure(
              date: date,
              status: responseMenus.first.status,
              message: message,
            ),
          ),
      ]);
    } else {
      menus = List.unmodifiable(responseMenus.map(_retainOnFailure));
    }
    final dates = List<DateTime>.unmodifiable(menus.map((menu) => menu.date));
    final selectedDate = dates.contains(state.selectedDate)
        ? state.selectedDate
        : MenuDateRange.isSameDate(
            dates.first,
            MenuDateRange.currentWeekdaysFor(base).first,
          )
        ? dates.last
        : dates.first;
    final hasReadableMenu = menus.any(
      (menu) => menu.isReadable && menu.refreshError == null,
    );
    _menuCacheDays.clear();
    for (final menu in menus) {
      _recordMenuCacheDay(menu, cacheDay);
    }
    state = state.copyWith(
      dates: dates,
      selectedDate: selectedDate,
      menus: menus,
      selectedCafeteriaName: CafeteriaMenuState._resolveCafeteriaName(
        _findMenuByDate(menus, selectedDate),
        state.selectedCafeteriaName,
      ),
      error: hasReadableMenu ? null : '식당 메뉴를 불러오지 못했어요.',
      fetchedAt: hasReadableMenu ? _clock() : state.fetchedAt,
    );
  }

  /// 첫 화면에 필요한 오늘의 메뉴만 조회.
  Future<void> fetchInitialMenu({bool forceRefresh = false}) {
    final base = MenuDateRange.dateOnly(_clock());
    return fetchMenuForDate(
      MenuDateRange.initialSelectedDateFor(base),
      baseDate: base,
      forceRefresh: forceRefresh,
    );
  }

  /// [date]의 메뉴를 조회.
  Future<void> fetchMenuForDate(
    DateTime date, {
    DateTime? baseDate,
    bool forceRefresh = false,
  }) {
    final base = MenuDateRange.dateOnly(baseDate ?? _clock());
    if (base.weekday >= DateTime.saturday) {
      return fetchMenus(baseDate: base, forceRefresh: forceRefresh);
    }
    final dates = MenuDateRange.displayWeekdaysFor(base);
    final targetDate = MenuDateRange.dateOnly(date);
    if (!dates.any((item) => MenuDateRange.isSameDate(item, targetDate))) {
      return Future<void>.value();
    }

    final cacheDay = campusDateKey(_clock());
    final generation = _prepareRequest(base, cacheDay);
    if (!forceRefresh && _hasReadableMenu(targetDate, cacheDay)) {
      return Future<void>.value();
    }

    final existing = _inflightDayFetches[targetDate];
    if (existing != null) {
      if (!forceRefresh || existing.forceRefresh) {
        return existing.future;
      }
      return existing.future
          .then<void>((_) {}, onError: (Object _) {})
          .then(
            (_) => fetchMenuForDate(
              targetDate,
              baseDate: base,
              forceRefresh: true,
            ),
          );
    }

    late final Future<void> request;
    request =
        _performDayFetch(
          base: base,
          dates: dates,
          targetDate: targetDate,
          cacheDay: cacheDay,
          forceRefresh: forceRefresh,
          generation: generation,
        ).whenComplete(() {
          if (identical(_inflightDayFetches[targetDate]?.future, request)) {
            _inflightDayFetches.remove(targetDate);
          }
          _stopLoadingIfIdle();
        });
    _inflightDayFetches[targetDate] = (
      future: request,
      forceRefresh: forceRefresh,
    );
    return request;
  }

  /// [targetDate]의 메뉴 한 건을 조회해 현재 주간 메뉴 상태에 반영.
  ///
  /// 서버 응답 날짜가 요청 날짜와 다르거나 조회에 실패하면
  /// 해당 날짜만 오류 상태로 기록해 다른 날짜 메뉴는 유지한다.
  Future<void> _performDayFetch({
    required DateTime base,
    required List<DateTime> dates,
    required DateTime targetDate,
    required String cacheDay,
    required bool forceRefresh,
    required int generation,
  }) async {
    final page = dates.indexWhere(
      (date) => MenuDateRange.isSameDate(date, targetDate),
    );
    if (page < 0) return;

    final selectedDate =
        dates.any((date) => MenuDateRange.isSameDate(date, state.selectedDate))
        ? state.selectedDate
        : MenuDateRange.initialSelectedDateFor(base);
    state = state.copyWith(
      baseDate: base,
      selectedDate: selectedDate,
      dates: dates,
      menus: _retainMenus(state.menus, base),
      isLoading: true,
      error: null,
    );

    final menu = await _cafeteriaMenuService.fetchValidatedDayMenu(
      page: page + 1,
      expectedDate: targetDate,
      cacheMode:
          forceRefresh ||
              _findMenuByDate(state.menus, targetDate)?.refreshError != null
          ? NetworkCacheMode.revalidate
          : NetworkCacheMode.preferCache,
      cacheDay: cacheDay,
    );

    if (!ref.mounted || generation != _requestGeneration) return;
    final mergedMenus = _mergeMenu(state.menus, _retainOnFailure(menu));
    final hasReadableMenu = menu.isReadable && menu.refreshError == null;
    _recordMenuCacheDay(menu, cacheDay);
    state = state.copyWith(
      menus: mergedMenus,
      selectedCafeteriaName: CafeteriaMenuState._resolveCafeteriaName(
        _findMenuByDate(mergedMenus, state.selectedDate),
        state.selectedCafeteriaName,
      ),
      error: hasReadableMenu ? null : '식당 메뉴를 불러오지 못했어요.',
      fetchedAt: hasReadableMenu ? _clock() : state.fetchedAt,
    );
  }

  void selectDate(DateTime date) {
    final selectedDate = MenuDateRange.dateOnly(date);
    final menu = _findMenuByDate(state.menus, selectedDate);
    state = state.copyWith(
      selectedDate: selectedDate,
      selectedCafeteriaName: CafeteriaMenuState._resolveCafeteriaName(
        menu,
        state.selectedCafeteriaName,
      ),
    );
  }

  void selectCafeteria(String name) {
    state = state.copyWith(selectedCafeteriaName: name);
  }

  Future<void> refresh() {
    return fetchMenus(forceRefresh: true);
  }

  bool _hasReadableMenu(DateTime date, String cacheDay) {
    if (_menuCacheDays[MenuDateRange.dateOnly(date)] != cacheDay) return false;
    final menu = _findMenuByDate(state.menus, date);
    return menu != null && menu.isReadable && menu.refreshError == null;
  }

  int _prepareRequest(DateTime baseDate, String cacheDay) {
    if (_requestBaseDate != baseDate || _requestCacheDay != cacheDay) {
      _requestBaseDate = baseDate;
      _requestCacheDay = cacheDay;
      _requestGeneration++;
      _inflightFetch = null;
      _inflightDayFetches.clear();
      final retainedDates = _retainedMenuDates(baseDate);
      _menuCacheDays.removeWhere((date, _) => !retainedDates.contains(date));
    }
    return _requestGeneration;
  }

  void _recordMenuCacheDay(DailyMenu menu, String cacheDay) {
    final date = MenuDateRange.dateOnly(menu.date);
    if (menu.isReadable && menu.refreshError == null) {
      _menuCacheDays[date] = cacheDay;
    } else {
      _menuCacheDays.remove(date);
    }
  }

  // Weekdays retain the displayed week; weekends also retain the fallback week.
  Set<DateTime> _retainedMenuDates(DateTime baseDate) => {
    ...MenuDateRange.displayWeekdaysFor(baseDate),
    if (baseDate.weekday >= DateTime.saturday)
      ...MenuDateRange.currentWeekdaysFor(baseDate),
  };

  List<DailyMenu> _retainMenus(List<DailyMenu> menus, DateTime baseDate) {
    final dates = _retainedMenuDates(baseDate);
    if (menus.every(
      (menu) => dates.contains(MenuDateRange.dateOnly(menu.date)),
    )) {
      return menus;
    }
    return List.unmodifiable(
      menus.where((menu) => dates.contains(MenuDateRange.dateOnly(menu.date))),
    );
  }

  List<DailyMenu> _mergeMenu(List<DailyMenu> currentMenus, DailyMenu menu) {
    final mergedMenus = <DailyMenu>[
      ...currentMenus.where(
        (item) => !MenuDateRange.isSameDate(item.date, menu.date),
      ),
      menu,
    ]..sort((left, right) => left.date.compareTo(right.date));
    return List.unmodifiable(mergedMenus);
  }

  DailyMenu _retainOnFailure(DailyMenu menu) {
    if (menu.isReadable) return menu;
    final previous = _findMenuByDate(state.menus, menu.date);
    return previous?.isReadable == true
        ? previous!.withRefreshError(menu.message ?? '식당 메뉴를 불러오지 못했어요.')
        : menu;
  }

  void _stopLoadingIfIdle() {
    if (!ref.mounted) return;
    if (_inflightFetch != null || _inflightDayFetches.isNotEmpty) return;
    if (state.isLoading) {
      state = state.copyWith(isLoading: false);
    }
  }

  /// [menus] 중에서 [date]에 해당하는 날짜의 [DailyMenu]를 반환.
  DailyMenu? _findMenuByDate(List<DailyMenu> menus, DateTime date) {
    for (final menu in menus) {
      if (MenuDateRange.isSameDate(menu.date, date)) {
        return menu;
      }
    }
    return null;
  }
}
