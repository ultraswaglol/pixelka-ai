import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

enum ResponseMode { text, voice }

enum ChatLayoutStyle { messenger, fullWidth }

class SettingsService extends ChangeNotifier {
  final _storage = const FlutterSecureStorage();

  static const _keyResponseMode = 'response_mode';
  static const _keyThemeMode = 'theme_mode';
  static const _keyLocale = 'locale';
  static const _keyChatLayoutStyle = 'chat_layout_style';
  static const _keyThinkingMode = 'thinking_mode_enabled';
  static const _keyAutoExecuteActions = 'auto_execute_actions_enabled';
  static const _keyAutoExecuteWarningSeen = 'auto_execute_warning_seen';

  ResponseMode _responseMode = ResponseMode.text;
  ThemeMode _themeMode = ThemeMode.system;
  Locale? _locale;
  bool _isLoading = true;
  ChatLayoutStyle _chatLayoutStyle = ChatLayoutStyle.messenger;
  bool _thinkingModeEnabled = false;
  bool _autoExecuteActions = false;
  bool _hasSeenAutoExecuteWarning = false;

  ResponseMode get responseMode => _responseMode;
  ThemeMode get themeMode => _themeMode;
  Locale? get locale => _locale;
  bool get isLoading => _isLoading;
  ChatLayoutStyle get chatLayoutStyle => _chatLayoutStyle;
  bool get thinkingModeEnabled => _thinkingModeEnabled;
  bool get autoExecuteActions => _autoExecuteActions;
  bool get hasSeenAutoExecuteWarning => _hasSeenAutoExecuteWarning;

  SettingsService() {
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    try {
      final responseModeString = await _storage.read(key: _keyResponseMode);
      if (responseModeString == 'voice') {
        _responseMode = ResponseMode.voice;
      } else {
        _responseMode = ResponseMode.text;
      }

      final themeModeString = await _storage.read(key: _keyThemeMode);
      switch (themeModeString) {
        case 'light':
          _themeMode = ThemeMode.light;
          break;
        case 'dark':
          _themeMode = ThemeMode.dark;
          break;
        default:
          _themeMode = ThemeMode.system;
          break;
      }

      final localeString = await _storage.read(key: _keyLocale);
      if (localeString != null && localeString.isNotEmpty) {
        _locale = Locale(localeString);
      } else {
        _locale = null;
      }

      final styleString = await _storage.read(key: _keyChatLayoutStyle);
      if (styleString == 'fullWidth') {
        _chatLayoutStyle = ChatLayoutStyle.fullWidth;
      } else {
        _chatLayoutStyle = ChatLayoutStyle.messenger;
      }

      final thinkingString = await _storage.read(key: _keyThinkingMode);
      _thinkingModeEnabled = thinkingString == 'true';

      final autoExecString = await _storage.read(key: _keyAutoExecuteActions);
      _autoExecuteActions = autoExecString == 'true';

      final warningSeenString =
          await _storage.read(key: _keyAutoExecuteWarningSeen);
      _hasSeenAutoExecuteWarning = warningSeenString == 'true';
    } catch (e) {
      debugPrint('Error loading settings: $e');
      _responseMode = ResponseMode.text;
      _themeMode = ThemeMode.system;
      _locale = null;
      _chatLayoutStyle = ChatLayoutStyle.messenger;
      _thinkingModeEnabled = false;
      _autoExecuteActions = false;
      _hasSeenAutoExecuteWarning = false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> setResponseMode(ResponseMode mode) async {
    if (_responseMode == mode) return;
    _responseMode = mode;
    await _storage.write(key: _keyResponseMode, value: mode.name);
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeMode = mode;
    await _storage.write(key: _keyThemeMode, value: mode.name);
    notifyListeners();
  }

  Future<void> setLocale(Locale? locale) async {
    if (_locale == locale) return;
    _locale = locale;
    await _storage.write(key: _keyLocale, value: locale?.languageCode ?? '');
    notifyListeners();
  }

  Future<void> setChatLayoutStyle(ChatLayoutStyle style) async {
    if (_chatLayoutStyle == style) return;
    _chatLayoutStyle = style;
    await _storage.write(key: _keyChatLayoutStyle, value: style.name);
    notifyListeners();
  }

  Future<void> setThinkingMode(bool enabled) async {
    if (_thinkingModeEnabled == enabled) return;
    _thinkingModeEnabled = enabled;
    await _storage.write(
      key: _keyThinkingMode,
      value: enabled ? 'true' : 'false',
    );
    notifyListeners();
  }

  Future<void> markAutoExecuteWarningSeen() async {
    if (_hasSeenAutoExecuteWarning) return;
    _hasSeenAutoExecuteWarning = true;
    await _storage.write(key: _keyAutoExecuteWarningSeen, value: 'true');
    notifyListeners();
  }

  Future<void> setAutoExecuteActions(bool enabled) async {
    if (_autoExecuteActions == enabled) return;
    _autoExecuteActions = enabled;
    await _storage.write(
      key: _keyAutoExecuteActions,
      value: enabled ? 'true' : 'false',
    );
    notifyListeners();
  }
}