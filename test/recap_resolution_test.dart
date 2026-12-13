import 'package:flutter_test/flutter_test.dart';

import 'package:nara_tts/features/recap/models/recap_catalog.dart';

void main() {
  const RecapResolution preset =
      RecapResolution(id: '1080p', label: '1080 × 1920', width: 1080, height: 1920);

  test('portrait 4:5 keeps the source aspect ratio', () {
    final RecapResolution resolved = preset.resolve(1080, 1350);
    expect(resolved.width, 1080);
    expect(resolved.height, 1350);
  });

  test('landscape 21:9 keeps the source aspect ratio', () {
    final RecapResolution resolved = preset.resolve(2560, 1080);
    expect(resolved.width, 2560);
    expect(resolved.height, 1080);
  });

  test('square sources render square', () {
    final RecapResolution resolved = preset.resolve(1000, 1000);
    expect(resolved.width, 1080);
    expect(resolved.height, 1080);
  });

  test('odd sizes are rounded to even dimensions', () {
    final RecapResolution resolved = preset.resolve(1000, 1333);
    expect(resolved.width.isEven, isTrue);
    expect(resolved.height.isEven, isTrue);
  });
}
