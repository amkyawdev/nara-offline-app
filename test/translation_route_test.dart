import 'package:flutter_test/flutter_test.dart';
import 'package:nara_tts/features/recap/services/translation_service.dart';

void main() {
  test('auto model uses the ModelScope worker only', () {
    final TranslationRoute route = TranslationRoute.of('auto');
    expect(route.cloud, isTrue);
    expect(route.offline, isFalse);
  });

  test('modelscope and groq stay on the cloud worker', () {
    for (final String engine in <String>['modelscope', 'groq']) {
      final TranslationRoute route = TranslationRoute.of(engine);
      expect(route.cloud, isTrue);
      expect(route.offline, isFalse);
    }
  });

  test('offline never calls the cloud', () {
    final TranslationRoute route = TranslationRoute.of('offline');
    expect(route.offline, isTrue);
    expect(route.cloud, isFalse);
  });

  test('an unknown engine falls back to the cloud worker', () {
    final TranslationRoute route = TranslationRoute.of('something-new');
    expect(route.cloud, isTrue);
    expect(route.offline, isFalse);
  });
}
