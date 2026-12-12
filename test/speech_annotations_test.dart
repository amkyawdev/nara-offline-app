import 'package:flutter_test/flutter_test.dart';

import 'package:nara_tts/core/utils/burmese_normalizer.dart';

void main() {
  test('strips bracketed non-speech annotations', () {
    expect(
      stripSpeechAnnotations('[ဂီတ] မင်္ဂလာပါ [music]'),
      'မင်္ဂလာပါ',
    );
    expect(
      stripSpeechAnnotations('<applause> Hello (music)'),
      'Hello (music)',
    );
    expect(
      stripSpeechAnnotations('［ဂီတ］ပြီးပါပြီ'),
      'ပြီးပါပြီ',
    );
  });

  test('keeps ordinary parentheses', () {
    expect(stripSpeechAnnotations('(၂) ကြိမ်'), '(၂) ကြိမ်');
  });
}
