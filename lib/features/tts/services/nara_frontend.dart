/// The complete text side of Nara Mini v1: number verbalisation, name
/// pronunciation, English fallback, Burmese G2P, chunking and tokenisation.
///
/// Mirrors `synthesize.py` from YeeNyunn/nara-mini-v1 (Apache-2.0):
/// `phonemize(to_tokens(prepare_names(piece)))`, then a vocabulary lookup.
library;

import 'package:nara_tts/core/utils/burmese_g2p.dart';
import 'package:nara_tts/core/utils/burmese_normalizer.dart';
import 'package:nara_tts/core/utils/english_lts.dart';
import 'package:nara_tts/core/utils/nara_names.dart';
import 'package:nara_tts/core/utils/phoneme_chars.dart';
import 'package:nara_tts/shared/models/voice_metadata.dart';

/// Anything that looks like the start of a word the reference would map through
/// the syllable table.
final RegExp _wordStart = RegExp(r'^[A-Za-z\u1000-\u109F]');

class NaraFrontend {
  NaraFrontend({
    required String lexiconTsv,
    required String minedTsv,
    String cmudictTsv = '',
  })  : _lexicon = parseLexicon(lexiconTsv),
        _mined = parseMinedRules(minedTsv) {
    loadCmudict(cmudictTsv);
  }

  final Map<String, String> _lexicon;
  final MinedRules _mined;

  /// Phoneme characters for one passage. Steps are ordered exactly as the
  /// reference orders them; swapping them changes the pronunciation.
  String phonemize(String text) {
    final String prepared =
        replaceEnglishRuns(replaceNames(_lineBreaks(text)));
    final G2pResult result =
        burmeseG2p(prepared, lexicon: _lexicon, mined: _mined);
    final List<String> out = <String>[];
    for (final String token in result.phon.split(' ')) {
      if (token.isEmpty) continue;
      try {
        if (const <String>[',', '.', '?', '!'].contains(token)) {
          out.add(token);
        } else if (token.contains('-')) {
          out.add(syllableToChars(token));
        } else if (rhymeSplit.containsKey(token)) {
          out.add(token);
        } else if (englishTokenRe.hasMatch(token)) {
          out.add(token);
        } else if (_wordStart.hasMatch(token)) {
          out.add(syllableToChars(token));
        }
      } on StateError {
        continue;
      }
    }
    return out.join(' ');
  }

  /// Burmese syllables the parser rejected, for the diagnostics panel.
  List<String> rejectedSyllables(String text) {
    final String prepared =
        replaceEnglishRuns(replaceNames(_lineBreaks(text)));
    return burmeseG2p(prepared, lexicon: _lexicon, mined: _mined).errors;
  }
}

/// A line break is a sentence boundary, so the model gets a real pause there.
String _lineBreaks(String text) =>
    text.replaceAll(RegExp(r'[ \t]*\r?\n[ \t\r\n]*'), '။ ');

/// One passage ready for the encoder.
class PlannedChunk {
  const PlannedChunk({
    required this.text,
    required this.phonemes,
    required this.tokens,
    required this.styleIndex,
  });

  final String text;
  final String phonemes;
  final List<int> tokens;
  final int styleIndex;

  int get tokenCount => tokens.length;
}

/// One parsed SRT cue.
class SrtCue {
  const SrtCue({
    required this.index,
    required this.startMs,
    required this.endMs,
    required this.text,
    this.gender,
  });

  final int index;
  final int startMs;
  final int endMs;
  final String text;

  /// `male`, `female` or null when the speaker was not detected.
  final String? gender;
}

/// One SRT cue planned for the model.
class PlannedSrtCue {
  const PlannedSrtCue({
    required this.startMs,
    required this.endMs,
    required this.text,
    required this.chunks,
  });

  final int startMs;
  final int endMs;
  final String text;
  final List<PlannedChunk> chunks;
}

/// Turns text into encoder-ready chunks for one voice.
class NaraTextPlanner {
  NaraTextPlanner({required this.metadata, required this.frontend});

  final NaraVoiceMetadata metadata;
  final NaraFrontend frontend;

  /// Longest sensible passage per encoder run; the model's context is 512.
  static const int contextLimit = 508;

  /// Chunk one passage. Empty when the text contains nothing speakable.
  List<PlannedChunk> plan(
    String rawText, {
    bool normalizeNumbers = true,
    int limit = 200,
    int firstLimit = 0,
  }) {
    final String cleanText = stripSpeechAnnotations(rawText);
    final String spoken =
        normalizeNumbers ? verbalizeNumbers(cleanText) : cleanText;
    final List<String> pieces =
        planChunks(spoken, limit: limit, firstLimit: firstLimit);
    final List<PlannedChunk> chunks = <PlannedChunk>[];
    for (final String piece in pieces) {
      _emit(piece, chunks, 0);
    }
    return chunks;
  }

  /// Tokenise one piece, halving it when the encoder context would overflow.
  void _emit(String piece, List<PlannedChunk> out, int depth) {
    final String phonemes = frontend.phonemize(piece);
    final List<int> tokens = <int>[];
    for (final int rune in phonemes.runes) {
      final int? id = metadata.vocab[String.fromCharCode(rune)];
      if (id != null) tokens.add(id);
    }
    if (tokens.isEmpty) return;
    if (tokens.length > contextLimit) {
      if (depth >= 4) {
        throw StateError('A passage exceeds the phoneme context limit');
      }
      for (final String part in _splitAroundMiddle(piece)) {
        _emit(part, out, depth + 1);
      }
      return;
    }
    out.add(PlannedChunk(
      text: piece,
      phonemes: phonemes,
      tokens: tokens,
      styleIndex: metadata.styleIndexFor(tokens.length),
    ));
  }

  /// Split at the space nearest the middle, so a syllable cluster survives.
  List<String> _splitAroundMiddle(String piece) {
    final List<int> runes = piece.runes.toList();
    if (runes.length < 2) return <String>[piece];
    final int middle = runes.length ~/ 2;
    int cut = -1;
    for (int offset = 0; offset < runes.length; offset++) {
      final int left = middle - offset;
      final int right = middle + offset;
      if (left > 0 && runes[left] == 0x20) {
        cut = left;
        break;
      }
      if (right < runes.length && runes[right] == 0x20) {
        cut = right;
        break;
      }
    }
    if (cut <= 0) cut = middle;
    final String head = String.fromCharCodes(runes.sublist(0, cut)).trim();
    final String tail = String.fromCharCodes(runes.sublist(cut)).trim();
    if (head.isEmpty || tail.isEmpty) return <String>[piece];
    return <String>[head, tail];
  }

  /// A one-line preview of the tokens, for the debug row in the UI.
  String describe(PlannedChunk chunk) =>
      '${chunk.tokenCount} tokens · style ${chunk.styleIndex}';
}

const Set<int> _sentenceEnd = <int>{0x104B, 0x21, 0x3F, 0x2026, 0x0A};
const Set<int> _clauseEnd = <int>{0x104A};

List<String> _splitAfter(String text, Set<int> terminators) {
  final List<String> parts = <String>[];
  final StringBuffer current = StringBuffer();
  int i = 0;
  while (i < text.length) {
    final int c = text.codeUnitAt(i);
    current.writeCharCode(c);
    i++;
    if (!terminators.contains(c)) continue;
    while (i < text.length && _isSpace(text.codeUnitAt(i))) {
      i++;
    }
    parts.add(current.toString());
    current.clear();
  }
  if (current.isNotEmpty) parts.add(current.toString());
  return parts;
}

bool _isSpace(int c) => c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D;

/// Break an over-long clause at a space, never inside a syllable cluster.
List<String> _breakLong(String clause, int limit) {
  final List<String> out = <String>[];
  var rest = clause;
  while (rest.runes.length > limit) {
    final List<int> chars = rest.runes.toList();
    int cut = -1;
    for (int i = limit - 1; i >= 0; i--) {
      if (chars[i] == 0x20) {
        cut = i;
        break;
      }
    }
    if (cut <= 0) cut = limit;
    out.add(String.fromCharCodes(chars.sublist(0, cut)));
    rest = String.fromCharCodes(chars.sublist(cut)).trim();
  }
  if (rest.trim().isNotEmpty) out.add(rest.trim());
  return out;
}

List<String> _speechUnits(String text, int limit) {
  final List<String> units = <String>[];
  for (final String sentence in _splitAfter(text, _sentenceEnd)) {
    for (final String clause in _splitAfter(sentence, _clauseEnd)) {
      units.addAll(_breakLong(clause, limit));
    }
  }
  return units;
}

/// Cut the first chunk short so the first audio arrives sooner. The cut is
/// always at whitespace so a syllable cluster is never split.
List<String> _shortenFirst(List<String> pieces, int firstLimit) {
  if (pieces.isEmpty || firstLimit <= 0) return pieces;
  final List<int> first = pieces.first.runes.toList();
  if (first.length <= firstLimit) return pieces;
  final int floor = (firstLimit * 0.4).floor().clamp(1, firstLimit);
  int cut = -1;
  for (int i = firstLimit < first.length ? firstLimit : first.length - 1;
      i >= floor;
      i--) {
    if (first[i] == 0x20) {
      cut = i;
      break;
    }
  }
  if (cut <= 0) return pieces;
  final String head = String.fromCharCodes(first.sublist(0, cut)).trim();
  final String tail = String.fromCharCodes(first.sublist(cut)).trim();
  if (head.isEmpty || tail.isEmpty) return pieces;
  return <String>[head, tail, ...pieces.sublist(1)];
}

/// Sentence-aware chunk plan: a chunk boundary is a real pause.
///
/// Units are packed up to [limit] before a boundary is inserted. Punctuation
/// inside a packed piece is left to the model, so `။`/`၊` do not each add an
/// extra inter-chunk gap on top of the model's own pause.
List<String> planChunks(
  String text, {
  int limit = 200,
  int firstLimit = 0,
}) {
  final List<String> pieces = <String>[];
  var current = '';
  for (final String unit in _speechUnits(text, limit)) {
    if (current.isNotEmpty &&
        current.runes.length + 1 + unit.runes.length > limit) {
      pieces.add(current);
      current = unit;
    } else {
      current = current.isEmpty ? unit : '$current $unit';
    }
  }
  if (current.isNotEmpty) pieces.add(current);
  return _shortenFirst(pieces, firstLimit);
}
