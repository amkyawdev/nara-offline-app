import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:nara_tts/core/utils/burmese_normalizer.dart';
import 'package:nara_tts/core/utils/english_lts.dart';

/// The planner verbalises digits before English LTS runs; these tests cover
/// both the planner order and direct calls.
String _spoken(String text) => replaceEnglishRuns(verbalizeNumbers(text));

void main() {
  setUpAll(() {
    loadCmudict(File('assets/data/english_cmudict.tsv').readAsStringSync());
  });

  group('acronyms are spelled', () {
    test('API', () {
      expect(replaceEnglishRuns('API'), 'A piː I');
    });

    test('GPU', () {
      expect(replaceEnglishRuns('GPU'), 'ʤiː piː juː');
    });

    test('US', () {
      expect(replaceEnglishRuns('US'), 'juː ɛs');
    });

    test('MP4 spells MP and verbalises the digit', () {
      expect(replaceEnglishRuns('MP4'), 'ɛm piː');
      expect(_spoken('MP4'), 'ɛm piː လေး');
    });

    test('3D and 2025 are verbalised first', () {
      expect(_spoken('3D'), 'သုံး dˈiː');
      expect(_spoken('2025'), 'နှစ်ထောင့်နှစ်ဆယ့်ငါး');
    });
  });

  group('acronyms read as words', () {
    test('HELLO is the same as hello', () {
      expect(replaceEnglishRuns('HELLO'), replaceEnglishRuns('hello'));
    });

    test('NASA and NATO read as words', () {
      expect(replaceEnglishRuns('NASA'), replaceEnglishRuns('nasa'));
      expect(replaceEnglishRuns('NATO'), replaceEnglishRuns('nato'));
    });

    test('single A is the same as a', () {
      expect(replaceEnglishRuns('A'), replaceEnglishRuns('a'));
    });

    test('LUT from the prompt data reads as a word', () {
      expect(replaceEnglishRuns('LUT'), replaceEnglishRuns('lut'));
    });
  });

  test('mixed Burmese keeps the Burmese part unchanged', () {
    const String text = 'Nara ကို API နဲ့ ပြလို့ရတယ်';
    final String out = replaceEnglishRuns(text);
    expect(out, 'nˈɑːɹə ကို A piː I နဲ့ ပြလို့ရတယ်');
  });

  test('digits never leak into a Latin phoneme run', () {
    expect(replaceEnglishRuns('MP4'), isNot(contains('4')));
    // A digits-only string has no Latin run, so it is left for the planner.
    expect(replaceEnglishRuns('2025'), '2025');
  });
}
