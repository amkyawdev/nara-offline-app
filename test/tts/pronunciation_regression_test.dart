import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:nara_tts/core/utils/burmese_normalizer.dart';
import 'package:nara_tts/core/utils/english_lts.dart';

/// Locked pronunciation for the words support reports most often.
///
/// Changing a rule in english_lts.dart must update this table deliberately.
/// The planner verbalises digits before English LTS, so the helper mirrors
/// that order.
String _spoken(String text) => replaceEnglishRuns(verbalizeNumbers(text));

const Map<String, String> _expected = <String, String>{
  'API': 'A piː I',
  'GPU': 'ʤiː piː juː',
  'US': 'juː ɛs',
  'NASA': 'nˈæsə',
  'NATO': 'nˈAtO',
  'HELLO': 'həlˈO',
  'LUT': 'lʌt',
  'RGB': 'ɑːr ʤiː biː',
  'VFX': 'viː ɛf ɛks',
  'CTA': 'siː tiː A',
  'SRT': 'ɛs ɑːr tiː',
  'TTS': 'tˌiːtˌiːˈɛs',
  'PDF': 'piː diː ɛf',
  'MP4': 'ɛm piː လေး',
  '3D': 'သုံး dˈiː',
  '2025': 'နှစ်ထောင့်နှစ်ဆယ့်ငါး',
  'Myanmar': 'mjˈɑːnmɑːɹ',
  'Nara': 'nˈɑːɹə',
  'Yangon': 'jˈɑːŋɑːn',
  'Nara ကို API နဲ့': 'nˈɑːɹə ကို A piː I နဲ့',
};

void main() {
  setUpAll(() {
    loadCmudict(File('assets/data/english_cmudict.tsv').readAsStringSync());
  });

  for (final MapEntry<String, String> entry in _expected.entries) {
    test('pronounces ${entry.key}', () {
      expect(_spoken(entry.key), entry.value);
    });
  }
}
