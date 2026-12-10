import 'package:flutter_test/flutter_test.dart';

import 'package:nara_tts/core/utils/srt_parser.dart';

void main() {
  test('parses SRT without blank lines between cues', () {
    const String raw = '1\n'
        '00:00:01,000 --> 00:00:03,000\n'
        'First line\n'
        '2\n'
        '00:00:04,000 --> 00:00:06,000\n'
        'Second line\n';
    final cues = parseSrtCues(raw);
    expect(cues.length, 2);
    expect(cues.first.text, 'First line');
    expect(cues.last.text, 'Second line');
    expect(cues.first.startMs, 1000);
    expect(cues.first.endMs, 3000);
    expect(cues.last.startMs, 4000);
    expect(cues.last.endMs, 6000);
  });

  test('parses SRT content even when the file is named .txt', () {
    const String raw = '1\r\n'
        '00:00:01.000 --> 00:00:02.500\r\n'
        'Hello\r\n\r\n';
    final cues = parseSubtitleFile(raw);
    expect(cues.length, 1);
    expect(cues.single.text, 'Hello');
    expect(cues.single.startMs, 1000);
    expect(cues.single.endMs, 2500);
  });

  test('plain text gets sequential three-second cues', () {
    final cues = parseSubtitleFile('Line one\nLine two\n');
    expect(cues.length, 2);
    expect(cues.first.startMs, 0);
    expect(cues.first.endMs, 3000);
    expect(cues.last.startMs, 3000);
    expect(cues.last.endMs, 6000);
    expect(cues.last.text, 'Line two');
  });
}
