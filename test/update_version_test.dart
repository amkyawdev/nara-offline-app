import 'package:flutter_test/flutter_test.dart';

import 'package:nara_tts/features/update/version_check.dart';

void main() {
  test('same version is satisfied', () {
    expect(isVersionAtLeast('2.0.6 (8)', '2.0.6'), isTrue);
  });

  test('older version is not satisfied', () {
    expect(isVersionAtLeast('2.0.5 (7)', '2.0.6'), isFalse);
  });

  test('newer version is satisfied', () {
    expect(isVersionAtLeast('2.0.10 (10)', '2.0.9'), isTrue);
  });

  test('missing target version blocks', () {
    expect(isVersionAtLeast('2.0.6', ''), isFalse);
  });
}
