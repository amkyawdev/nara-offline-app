/// Syllable → model character mapping.
///
/// Port of `frontend/char_map.py` from YeeNyunn/nara-mini-v1 (Apache-2.0).
/// These strings are the keys of the voice pack vocabulary; every one of them
/// must survive this mapping or the model hears a different word.
library;

/// One model character per phoneme.
const Map<String, String> phonemeChar = <String, String>{
  'k': 'k',
  'g': 'ɡ',
  'ŋ': 'ŋ',
  's': 's',
  'z': 'z',
  'ɲ': 'ɲ',
  't': 't',
  'd': 'd',
  'n': 'n',
  'p': 'p',
  'b': 'b',
  'm': 'm',
  'j': 'j',
  'r': 'r',
  'l': 'l',
  'w': 'w',
  'θ': 'θ',
  'ð': 'ð',
  'h': 'h',
  'ʔ': 'ʔ',
  'ʃ': 'ʃ',
  'f': 'f',
  'kʰ': 'kʰ',
  'sʰ': 'sʰ',
  'tʰ': 'tʰ',
  'pʰ': 'pʰ',
  'tɕ': 'ʧ',
  'tɕʰ': 'ʧʰ',
  'dʑ': 'ʤ',
  'm̥': 'ʰm',
  'n̥': 'ʰn',
  'ɲ̥': 'ʰɲ',
  'ŋ̊': 'ʰŋ',
  'l̥': 'ʰl',
  'w̥': 'w',
  'a': 'a',
  'i': 'i',
  'u': 'u',
  'e': 'e',
  'ɛ': 'ɛ',
  'ɔ': 'ɔ',
  'o': 'o',
  'ə': 'ə',
  'ɴ': 'ɴ',
  'ʔfin': 'ʔ',
  'eɪ': 'A',
  'oʊ': 'O',
  'aɪ': 'I',
  'aʊ': 'W',
  '˧': '→',
  '˥': '↗',
  'ˀ': '↓',
};

/// Rhymes that occupy more than one model character.
const Map<String, List<String>> rhymeSplit = <String, List<String>>{
  'ɪɴ': <String>['i', 'ɴ'],
  'aɴ': <String>['a', 'ɴ'],
  'eɪɴ': <String>['A', 'ɴ'],
  'oʊɴ': <String>['O', 'ɴ'],
  'ʊɴ': <String>['u', 'ɴ'],
  'aɪɴ': <String>['I', 'ɴ'],
  'aʊɴ': <String>['W', 'ɴ'],
  'ɪʔ': <String>['i', 'ʔ'],
  'ʊʔ': <String>['u', 'ʔ'],
  'aʔ': <String>['a', 'ʔ'],
  'ɛʔ': <String>['ɛ', 'ʔ'],
  'eɪʔ': <String>['A', 'ʔ'],
  'oʊʔ': <String>['O', 'ʔ'],
  'aɪʔ': <String>['I', 'ʔ'],
  'aʊʔ': <String>['W', 'ʔ'],
  'a': <String>['a'],
  'i': <String>['i'],
  'u': <String>['u'],
  'e': <String>['e'],
  'ɛ': <String>['ɛ'],
  'ɔ': <String>['ɔ'],
  'o': <String>['o'],
  'ə': <String>['ə'],
};

/// Tone marks, as they appear in a parsed syllable.
const Set<String> toneMarks = <String>{'˧', '˥', 'ˀ'};

/// `k-a-˧` → `ka→`.
///
/// Throws [StateError] for a phoneme outside the model's inventory, mirroring
/// the reference implementation's `KeyError`.
String syllableToChars(String syllable) {
  final List<String> parts = syllable.split('-');
  final String? tone =
      toneMarks.contains(parts.last) ? parts.last : null;
  final List<String> core =
      tone == null ? parts : parts.sublist(0, parts.length - 1);
  final String onset = core.first;
  final List<String> medials = core.sublist(1, core.length - 1);
  final String rhyme = core.last;

  final StringBuffer out = StringBuffer();
  final String? onsetChar = phonemeChar[onset];
  if (onsetChar == null) throw StateError('unknown onset $onset');
  out.write(onsetChar);
  for (final String medial in medials) {
    final String? char = phonemeChar[medial];
    if (char == null) throw StateError('unknown medial $medial');
    out.write(char);
  }
  final List<String>? split = rhymeSplit[rhyme];
  if (split == null) throw StateError('unknown rhyme $rhyme');
  for (final String char in split) {
    out.write(phonemeChar[char] ?? char);
  }
  if (tone != null) out.write(phonemeChar[tone]!);
  return out.toString();
}
