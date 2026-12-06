import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nara_tts/core/utils/english_lts.dart';
import 'package:nara_tts/features/tts/services/nara_frontend.dart';

/// Non-private keys of the Nara voice vocabulary (`voice.json`). Every
/// character the English frontend emits must be one of these, otherwise the
/// tokenizer silently drops it.
const String _modelVocab =
    r''' !"$(),.:;?AIOQSTWYabcdefghijklmnopqrstuvwxyzæçðøŋœɐɑɒɔɕɖəɚɛɜɟɡɣɤɥɨɪɯɰɲɳɴɸɹɻɽɾʁʂʃʈʊʋʌʎʒʔʝʣʤʥʦʧʨʰʲˈˌː̃βθχᵊᵝᵻ—“”…→↓↗↘ꭧ''';

const List<String> _twoCharDiphthongs = <String>[
  'aɪ',
  'aʊ',
  'eɪ',
  'oʊ',
  'ɔɪ',
];

void main() {
  setUpAll(() {
    loadCmudict(File('assets/data/english_cmudict.tsv').readAsStringSync());
  });

  test('diphthongs collapse to the model single-character tokens', () {
    expect(replaceEnglishRuns('offline'), contains('I'));
    expect(replaceEnglishRuns('download'), contains('W'));
    expect(replaceEnglishRuns('hello'), contains('O'));
    expect(replaceEnglishRuns('voice'), contains('Y'));
    expect(replaceEnglishRuns('game'), contains('A'));
    for (final String word in <String>[
      'offline',
      'download',
      'voice',
      'model',
      'app',
      'hello',
      'english',
      'language',
      'game',
      'cloud',
    ]) {
      final String out = replaceEnglishRuns(word);
      for (final String diphthong in _twoCharDiphthongs) {
        expect(out, isNot(contains(diphthong)),
            reason: '$word still emits $diphthong: $out');
      }
    }
  });

  test('stressed STRUT and NURSE vowels keep a stress mark', () {
    expect(replaceEnglishRuns('other'), contains('ˈʌ'));
    expect(replaceEnglishRuns('study'), contains('ˈʌ'));
    expect(replaceEnglishRuns('public'), contains('ˈʌ'));
    expect(replaceEnglishRuns('words'), contains('ˈɜː'));
    expect(replaceEnglishRuns('learn'), contains('ˈɜː'));
  });

  test('app-specific words follow the espeak reference', () {
    expect(replaceEnglishRuns('Myanmar'), 'mjˈɑːnmɑːɹ');
    expect(replaceEnglishRuns('TTS'), 'tˌiːtˌiːˈɛs');
    expect(replaceEnglishRuns('Nara'), 'nˈɑːɹə');
  });

  test('phonemes are concatenated inside a word', () {
    expect(replaceEnglishRuns('offline'), 'ˈɔflIn');
    expect(replaceEnglishRuns('download'), 'dˈWnlOd');
    expect(replaceEnglishRuns('model'), 'mˈɑːdəl');
  });

  test('mixed Burmese/English text matches the reference tokenisation', () {
    final NaraFrontend frontend = NaraFrontend(
      lexiconTsv: File('assets/data/lexicon_exceptions.tsv').readAsStringSync(),
      minedTsv: File('assets/data/mined_rules.tsv').readAsStringSync(),
      cmudictTsv: File('assets/data/english_cmudict.tsv').readAsStringSync(),
    );
    expect(
      frontend.phonemize('မြန်မာဘာသာစကားကို offline မှာ အသံထွက်နိုင်ပါပြီ'),
      'mjaɴ→ ma→ ba→ ða→ sə ɡa↗ ko→ ˈ ɔ flIn ʰma→ , ʔa↓ θaɴ→ tʰwɛʔ nIɴ→ ba→ bji→',
    );
    expect(
      frontend.phonemize('Myanmar TTS App ကို download လုပ်ပါ'),
      'mj ˈ ɑ ː nm ɑ ː ɹ t ˌ i ː t ˌ i ː ˈ ɛ s ˈ æ p ko→ d ˈ WnlOd lOʔ ba→',
    );
  });

  test('every character in the bundled dictionary is in the vocabulary', () {
    final String tsv =
        File('assets/data/english_cmudict.tsv').readAsStringSync();
    final Set<int> seen = <int>{};
    for (final String line in tsv.split('\n')) {
      if (line.isEmpty || line.startsWith('#')) continue;
      final int tab = line.indexOf('\t');
      if (tab < 0) continue;
      seen.addAll(line.substring(tab + 1).runes);
    }
    for (final int rune in seen) {
      final String char = String.fromCharCode(rune);
      expect(_modelVocab.contains(char), isTrue,
          reason: 'dictionary emits $char (U+${rune.toRadixString(16)})');
    }
  });

  test('every character the English frontend emits is in the vocabulary', () {
    for (final String word in <String>[
      'offline',
      'download',
      'voice',
      'model',
      'app',
      'hello',
      'english',
      'language',
      'myanmar',
      'nara',
      'tts',
      'record',
      'zero',
      'north',
      'learn',
      'zzzz',
    ]) {
      final String out = replaceEnglishRuns(word);
      for (final int rune in out.runes) {
        final String char = String.fromCharCode(rune);
        expect(_modelVocab.contains(char), isTrue,
            reason: '$word emits $char (U+${rune.toRadixString(16)})');
      }
    }
  });
}
