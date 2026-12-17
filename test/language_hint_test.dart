import 'package:flutter_test/flutter_test.dart';

import 'package:nara_tts/core/utils/language_hint.dart';

void main() {
  test('detects Burmese script', () {
    expect(detectLanguageHint(<String>['မင်္ဂလာပါ ကမ္ဘာ']), 'my');
  });

  test('detects Latin script', () {
    expect(detectLanguageHint(<String>['hello world']), 'en');
  });

  test('empty text is unknown', () {
    expect(detectLanguageHint(const <String>[]), 'unknown');
    expect(detectLanguageHint(<String>['1234']), 'unknown');
  });

  test('other scripts are reported as other', () {
    expect(detectLanguageHint(<String>['こんにちは世界']), 'other');
  });
}
