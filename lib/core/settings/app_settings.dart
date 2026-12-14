/// Persistent app preferences: language and light/dark mode.
library;

import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/core/platform/platform_bridge.dart';
import 'package:nara_tts/core/settings/app_strings.dart';

class AppSettings extends ChangeNotifier {
  AppSettings({PlatformBridge? bridge})
      : _bridge = bridge ?? const PlatformBridge();

  final PlatformBridge _bridge;

  AppLanguage _language = AppLanguage.my;
  bool _lightMode = true;
  String _geminiKey = '';
  bool _loaded = false;

  AppLanguage get language => _language;
  bool get lightMode => _lightMode;
  String get geminiKey => _geminiKey;
  bool get loaded => _loaded;
  L10n get l10n => L10n(_language);

  Future<void> load() async {
    final Map<String, String> values = await _bridge.settings();
    _language = values['language'] == 'en' ? AppLanguage.en : AppLanguage.my;
    _lightMode = values['lightMode'] != 'false';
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

  Future<void> setLightMode(bool value) async {
    if (_lightMode == value) return;
    _lightMode = value;
    notifyListeners();
    await _persist();
  }

  Future<void> setGeminiKey(String value) async {
    final String next = value.trim();
    if (_geminiKey == next) return;
    _geminiKey = next;
    notifyListeners();
    await _persist();
  }

  Future<void> _persist() => _bridge.saveSettings(<String, String>{
        'language': _language.name,
        'lightMode': _lightMode.toString(),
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
    final AppSettingsScope? scope =
        context.dependOnInheritedWidgetOfExactType<AppSettingsScope>();
    assert(scope != null, 'AppSettingsScope is missing above this widget');
    return scope!.notifier!;
  }
}

extension AppSettingsContext on BuildContext {
  AppSettings get appSettings => AppSettingsScope.of(this);
  L10n get l10n => L10n(appSettings.language);
}
