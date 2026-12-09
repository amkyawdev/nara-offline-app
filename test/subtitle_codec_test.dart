import 'package:flutter_test/flutter_test.dart';

import 'package:nara_tts/core/utils/subtitle_codec.dart';
import 'package:nara_tts/features/tts/services/nara_frontend.dart';

void main() {
  const List<SrtCue> cues = <SrtCue>[
    SrtCue(index: 1, startMs: 1000, endMs: 3000, text: 'မင်္ဂလာပါ'),
    SrtCue(index: 2, startMs: 4000, endMs: 6000, text: 'ကျေးဇူးတင်ပါတယ်'),
  ];

  test('SRT encoder keeps cue timing and text', () {
    final String out = encodeSubtitle(cues, SubtitleFormat.srt);
    expect(out, contains('00:00:01,000 --> 00:00:03,000'));
    expect(out, contains('မင်္ဂလာပါ'));
    expect(out, contains('2\n00:00:04,000 --> 00:00:06,000'));
  });

  test('VTT encoder uses a WEBVTT header and dot timestamps', () {
    final String out = encodeSubtitle(cues, SubtitleFormat.vtt);
    expect(out.startsWith('WEBVTT'), isTrue);
    expect(out, contains('00:00:01.000 --> 00:00:03.000'));
  });

  test('ASS encoder writes a Dialogue line', () {
    final String out = encodeSubtitle(cues, SubtitleFormat.ass, title: 'Test');
    expect(out, contains('[Script Info]'));
    expect(out, contains('PlayResX: 1080'));
    expect(out, contains('Dialogue: 0,0:00:01.00,0:00:03.00'));
    expect(out, contains('မင်္ဂလာပါ'));
  });
}
