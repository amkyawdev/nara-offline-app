/// Persistent app preferences: language and light/dark mode.
library;

import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/core/platform/platform_bridge.dart';
import 'package:nara_tts/core/settings/app_strings.dart';

/// Theme preference. Stored separately from the legacy `lightMode` boolean.
enum AppThemeMode { system, light, dark }

class AppSettings extends ChangeNotifier {
  AppSettings({PlatformBridge? bridge})
    : _bridge = bridge ?? const PlatformBridge();

  final PlatformBridge _bridge;

  AppLanguage _language = AppLanguage.my;
  AppThemeMode _themeMode = AppThemeMode.system;
  String _geminiKey = '';
  bool _loaded = false;

  AppLanguage get language => _language;
  AppThemeMode get themeMode => _themeMode;

  /// Migration rule for the stored preference:
  /// `themeMode` wins; otherwise a legacy `lightMode` boolean maps true ->
  /// light, false -> dark; nothing stored means follow the system.
  static AppThemeMode themeModeFromStored(Map<String, String> values) {
    switch (values['themeMode']) {
      case 'light':
        return AppThemeMode.light;
      case 'dark':
        return AppThemeMode.dark;
      case 'system':
        return AppThemeMode.system;
    }
    if (values.containsKey('lightMode')) {
      return values['lightMode'] == 'false'
          ? AppThemeMode.dark
          : AppThemeMode.light;
    }
    return AppThemeMode.system;
  }

  /// Legacy boolean kept for callers that only know light/dark.
  bool get lightMode => _themeMode != AppThemeMode.dark;
  String get geminiKey => _geminiKey;
  bool get loaded => _loaded;
  L10n get l10n => L10n(_language);

  Future<void> load() async {
    final Map<String, String> values = await _bridge.settings();
    _language = values['language'] == 'en' ? AppLanguage.en : AppLanguage.my;
    _themeMode = themeModeFromStored(values);
    _geminiKey = values['geminiKey'] ?? '';
    _loaded = true;
    notifyListeners();
  }

  Future<void> setLanguage(AppLanguage value) async {
    if (_language == value) return;
    _language = value;
    notifyListeners();
    await _persist();
  }

  Future<void> toggleLanguage() => setLanguage(
    _language == AppLanguage.my ? AppLanguage.en : AppLanguage.my,
  );

  Future<void> setThemeMode(AppThemeMode value) async {
    if (_themeMode == value) return;
    _themeMode = value;
    notifyListeners();
    await _persist();
  }

  /// Legacy setter; maps to the explicit light/dark modes.
  Future<void> setLightMode(bool value) =>
      setThemeMode(value ? AppThemeMode.light : AppThemeMode.dark);

  Future<void> setGeminiKey(String value) async {
    final String next = value.trim();
    if (_geminiKey == next) return;
    _geminiKey = next;
    notifyListeners();
    await _persist();
  }

  Future<void> _persist() => _bridge.saveSettings(<String, String>{
    'language': _language.name,
    'lightMode': (_themeMode != AppThemeMode.dark).toString(),
    'themeMode': _themeMode.name,
    'geminiKey': _geminiKey,
  });
}

class AppSettingsScope extends InheritedNotifier<AppSettings> {
  const AppSettingsScope({
    super.key,
    required AppSettings settings,
    required super.child,
  }) : super(notifier: settings);

  static AppSettings of(BuildContext context) {
    final AppSettingsScope? scope = context
        .dependOnInheritedWidgetOfExactType<AppSettingsScope>();
    assert(scope != null, 'AppSettingsScope is missing above this widget');
    return scope!.notifier!;
  }
}

extension AppSettingsContext on BuildContext {
  AppSettings get appSettings => AppSettingsScope.of(this);
  L10n get l10n => L10n(appSettings.language);
}
