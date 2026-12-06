import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nara_tts/features/tts/services/nara_frontend.dart';

void main() {
  test('short sentences are packed into one chunk', () {
    final List<String> chunks =
        planChunks('ပထမစာကြောင်း။ ဒုတိယစာကြောင်း။', limit: 200);
    expect(chunks.length, 1);
    expect(chunks.single, contains('ပထမ'));
    expect(chunks.single, contains('ဒုတိယ'));
  });

  test('a chunk is split only at the limit', () {
    final List<String> chunks = planChunks('က' * 250, limit: 200);
    expect(chunks.length, 2);
  });

  test('a bare line break becomes a sentence pause', () {
    final NaraFrontend frontend = NaraFrontend(
      lexiconTsv: File('assets/data/lexicon_exceptions.tsv').readAsStringSync(),
      minedTsv: File('assets/data/mined_rules.tsv').readAsStringSync(),
      cmudictTsv: File('assets/data/english_cmudict.tsv').readAsStringSync(),
    );
    expect(frontend.phonemize('ပထမ\nဒုတိယ'), contains('.'));
  });
}
