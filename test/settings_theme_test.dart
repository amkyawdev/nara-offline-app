import 'package:flutter_test/flutter_test.dart';

import 'package:nara_tts/core/settings/app_settings.dart';

void main() {
  test('legacy false means dark', () {
    expect(
      AppSettings.themeModeFromStored(<String, String>{'lightMode': 'false'}),
      AppThemeMode.dark,
    );
  });

  test('legacy true means light', () {
    expect(
      AppSettings.themeModeFromStored(<String, String>{'lightMode': 'true'}),
      AppThemeMode.light,
    );
  });

  test('themeMode wins over the legacy boolean', () {
    expect(
      AppSettings.themeModeFromStored(<String, String>{
        'themeMode': 'dark',
        'lightMode': 'true',
      }),
      AppThemeMode.dark,
    );
  });

  test('absent values follow the system', () {
    expect(
      AppSettings.themeModeFromStored(const <String, String>{}),
      AppThemeMode.system,
    );
  });
}
