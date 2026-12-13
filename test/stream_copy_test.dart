import 'package:flutter_test/flutter_test.dart';
import 'package:nara_tts/core/platform/nara_method_channel.dart';

void main() {
  test('recap segments serialize with the keys the native side reads', () {
    const RecapSegmentInput segment = RecapSegmentInput(
      startMs: 1200,
      endMs: 3400,
      text: 'ပထမ',
    );
    expect(segment.toMap(), <String, Object?>{
      'startMs': 1200,
      'endMs': 3400,
      'text': 'ပထမ',
    });
  });

  test('a copied render is flagged as stream copied', () {
    const RecapRenderResult result = RecapRenderResult(
      path: '/tmp/recap.mp4',
      durationMs: 9000,
      width: 1080,
      height: 1920,
      mode: 'copy',
    );
    expect(result.streamCopied, isTrue);
  });

  test('a transcoded render keeps the default mode', () {
    const RecapRenderResult result = RecapRenderResult(
      path: '/tmp/recap.mp4',
      durationMs: 9000,
      width: 1080,
      height: 1920,
    );
    expect(result.mode, 'transcode');
    expect(result.streamCopied, isFalse);
  });
}
