import 'package:shared_preferences/shared_preferences.dart';

import 'user_dao.dart';

class AppConfig {
  static final AppConfig _instance = AppConfig._internal();

  factory AppConfig({
    Future<SharedPreferences> Function()? loadPreferences,
    UserDao? userDao,
  }) {
    if (loadPreferences == null && userDao == null) return _instance;
    return AppConfig._internal(
      loadPreferences: loadPreferences,
      userDao: userDao,
    );
  }

  AppConfig._internal({
    Future<SharedPreferences> Function()? loadPreferences,
    UserDao? userDao,
  }) : _loadPreferences = loadPreferences ?? SharedPreferences.getInstance,
       _userDao = userDao ?? UserDao();

  final Future<SharedPreferences> Function() _loadPreferences;
  final UserDao _userDao;
  SharedPreferences? _prefs;
  Future<void>? _initFuture;
  bool _rememberMe = false;
  bool _autoLogin = false;
  String? _themeModeName;
  String? _lastSeenVersion;
  bool _rememberMeWritten = false;
  bool _autoLoginWritten = false;
  bool _themeModeWritten = false;
  bool _lastSeenVersionWritten = false;
  bool _credentialsCleared = false;
  bool _passwordCleared = false;

  String? savedId;
  String? savedPw;

  bool get isInitialized => _prefs != null;

  Future<void> init() =>
      _initFuture ??= _init().onError<Object>((error, stack) {
        _initFuture = null;
        Error.throwWithStackTrace(error, stack);
      });

  void clearSavedCredentials() {
    _credentialsCleared = true;
    _passwordCleared = true;
    savedId = null;
    savedPw = null;
  }

  void clearSavedPassword() {
    _passwordCleared = true;
    savedPw = null;
  }

  Future<void> _init() async {
    final prefs = await _loadPreferences();
    final rememberMe = prefs.getBool('remember_me') ?? false;
    final autoLogin = prefs.getBool('auto_login') ?? false;
    final themeModeName = prefs.getString('theme_mode');
    final lastSeenVersion = prefs.getString('last_seen_version');
    final credentials = rememberMe ? await _userDao.load() : (null, null);
    if (!_rememberMeWritten) _rememberMe = rememberMe;
    if (!_autoLoginWritten) _autoLogin = autoLogin;
    if (!_themeModeWritten) _themeModeName = themeModeName;
    if (!_lastSeenVersionWritten) _lastSeenVersion = lastSeenVersion;
    if (!_credentialsCleared) {
      savedId = credentials.$1;
      if (!_passwordCleared) savedPw = credentials.$2;
    }
    _prefs = prefs;
  }

  // SharedPreferences updates its cache before the storage write completes.
  // Expose only values whose initialization or write has succeeded.
  bool get rememberMe => _rememberMe;

  Future<void> setRememberMe(bool value) async {
    await _setBool('remember_me', value);
    _rememberMeWritten = true;
    _rememberMe = value;
  }

  bool get autoLogin => _autoLogin;

  Future<void> setAutoLogin(bool value) async {
    await _setBool('auto_login', value);
    _autoLoginWritten = true;
    _autoLogin = value;
  }

  String? get themeModeName => _themeModeName;

  Future<void> setThemeModeName(String value) async {
    await _setString('theme_mode', value);
    _themeModeWritten = true;
    _themeModeName = value;
  }

  String? get lastSeenVersion => _lastSeenVersion;

  Future<void> setLastSeenVersion(String value) async {
    await _setString('last_seen_version', value);
    _lastSeenVersionWritten = true;
    _lastSeenVersion = value;
  }

  Future<void> _setBool(String key, bool value) async {
    final prefs = _prefs ?? await _loadPreferences();
    if (!await prefs.setBool(key, value)) {
      throw StateError('Login settings could not be saved.');
    }
  }

  Future<void> _setString(String key, String value) async {
    final prefs = _prefs ?? await _loadPreferences();
    if (!await prefs.setString(key, value)) {
      throw StateError('App settings could not be saved.');
    }
  }
}
