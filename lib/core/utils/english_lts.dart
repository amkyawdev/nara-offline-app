/// English pronunciation for mixed Burmese/English text.
///
/// Known words use the bundled CMU Pronouncing Dictionary (ARPAbet mapped to
/// IPA). Unknown words fall back to a compact rule-based letter-to-sound
/// approximation. Both emit characters the Nara vocabulary already contains;
/// the rule fallback is deliberately approximate.
library;

/// A Latin word, optionally with inner spaces/punctuation as the reference
/// matches them.
final RegExp _latinRun = RegExp(r"[A-Za-z][A-Za-z'\-\. ]*[A-Za-z]|[A-Za-z]");
final RegExp _latin = RegExp('[A-Za-z]');

/// CMUdict pronunciations (word -> IPA), loaded from the bundled TSV.
final Map<String, String> _cmudict = <String, String>{};

/// Load the CMU Pronouncing Dictionary TSV (`word<TAB>IPA`).
void loadCmudict(String tsv) {
  _cmudict.clear();
  if (tsv.isEmpty) return;
  for (final String line in tsv.split('\n')) {
    if (line.isEmpty || line.startsWith('#')) continue;
    final int tab = line.indexOf('\t');
    if (tab <= 0) continue;
    final String word = line.substring(0, tab).trim().toLowerCase();
    final String ipa = line.substring(tab + 1).trim();
    if (word.isNotEmpty && ipa.isNotEmpty) _cmudict[word] = ipa;
  }
}

/// CMUdict writes diphthongs as two characters; the Nara vocabulary has one
/// dedicated token per diphthong (the same mapping misaki's espeak G2P uses).
const List<List<String>> _diphthongs = <List<String>>[
  <String>['aɪ', 'I'],
  <String>['aʊ', 'W'],
  <String>['eɪ', 'A'],
  <String>['oʊ', 'O'],
  <String>['ɔɪ', 'Y'],
  <String>['əʊ', 'O'],
];

/// Rewrite IPA into the tokens the voice pack was trained on.
///
/// Phonemes are concatenated inside a word, exactly like the reference espeak
/// output; the space token is reserved for word boundaries.
String _modelPhonemes(String ipa) {
  var out = ipa.replaceAll('\u0329', '').replaceAll('\u200d', '');
  for (final List<String> pair in _diphthongs) {
    out = out.replaceAll(pair[0], pair[1]);
  }
  // Stressed r-coloured vowel, spelled the way the reference espeak G2P does.
  out = out.replaceAll('ɝ', 'ɜːɹ');
  return out.replaceAll(RegExp(r'\s+'), '');
}

/// App-specific words where CMUdict disagrees with the espeak reference the
/// voice was trained on (stress placement and abbreviations).
const Map<String, String> _preferred = <String, String>{
  'burma': 'bˈɜːmə',
  'burmese': 'bˈɜːmiːz',
  'myanmar': 'mjˈɑːnmɑːɹ',
  'nara': 'nˈɑːɹə',
  'tts': 'tˌiːtˌiːˈɛs',
  'yangon': 'jˈɑːŋɑːn',
};

/// Words that no letter rule gets right.
const Map<String, String> _exceptions = <String, String>{
  'a': 'ə',
  'about': 'əbaʊt',
  'and': 'ænd',
  'app': 'æp',
  'are': 'ɑr',
  'audio': 'ɔdioʊ',
  'be': 'bi',
  'burma': 'bɜrmə',
  'burmese': 'bɜrmiz',
  'by': 'baɪ',
  'can': 'kæn',
  'copy': 'kɑpi',
  'do': 'du',
  'download': 'daʊnloʊd',
  'english': 'ɪŋɡlɪʃ',
  'for': 'fɔr',
  'from': 'frʌm',
  'good': 'ɡʊd',
  'have': 'hæv',
  'hello': 'həloʊ',
  'how': 'haʊ',
  'i': 'aɪ',
  'in': 'ɪn',
  'is': 'ɪz',
  'it': 'ɪt',
  'language': 'læŋɡwɪdʒ',
  'model': 'mɑdəl',
  'my': 'maɪ',
  'myanmar': 'mjɑnmɑr',
  'nara': 'nɑrɑ',
  'no': 'noʊ',
  'not': 'nɑt',
  'offline': 'ɔflaɪn',
  'okay': 'oʊkeɪ',
  'on': 'ɑn',
  'one': 'wʌn',
  'please': 'pliz',
  'read': 'rid',
  'say': 'seɪ',
  'speak': 'spik',
  'speech': 'spiʧ',
  'text': 'tɛkst',
  'thank': 'θæŋk',
  'thanks': 'θæŋks',
  'that': 'ðæt',
  'the': 'ðə',
  'this': 'ðɪs',
  'three': 'θri',
  'to': 'tu',
  'tts': 'ti ti ɛs',
  'two': 'tu',
  'voice': 'vɔɪs',
  'we': 'wi',
  'what': 'wʌt',
  'with': 'wɪð',
  'words': 'wɜrdz',
  'yes': 'jɛs',
  'you': 'ju',
  'your': 'jɔr',
};

/// Longest-first digraph/trigraph rules.
const List<List<String>> _rules = <List<String>>[
  <String>['ough', 'oʊ'],
  <String>['augh', 'ɔ'],
  <String>['tion', 'ʃən'],
  <String>['sion', 'ʃən'],
  <String>['ture', 'ʧər'],
  <String>['ight', 'aɪt'],
  <String>['eigh', 'eɪ'],
  <String>['ther', 'ðər'],
  <String>['ing', 'ɪŋ'],
  <String>['ck', 'k'],
  <String>['th', 'θ'],
  <String>['sh', 'ʃ'],
  <String>['ch', 'ʧ'],
  <String>['ph', 'f'],
  <String>['wh', 'w'],
  <String>['ng', 'ŋ'],
  <String>['qu', 'kw'],
  <String>['oo', 'u'],
  <String>['ee', 'i'],
  <String>['ea', 'i'],
  <String>['ai', 'eɪ'],
  <String>['ay', 'eɪ'],
  <String>['oa', 'oʊ'],
  <String>['oi', 'ɔɪ'],
  <String>['oy', 'ɔɪ'],
  <String>['ou', 'aʊ'],
  <String>['ow', 'oʊ'],
  <String>['au', 'ɔ'],
  <String>['aw', 'ɔ'],
  <String>['ie', 'i'],
  <String>['ei', 'eɪ'],
  <String>['ar', 'ɑr'],
  <String>['or', 'ɔr'],
  <String>['er', 'ər'],
  <String>['ir', 'ər'],
  <String>['ur', 'ər'],
];

const Map<String, String> _letters = <String, String>{
  'a': 'æ',
  'b': 'b',
  'c': 'k',
  'd': 'd',
  'e': 'ɛ',
  'f': 'f',
  'g': 'ɡ',
  'h': 'h',
  'i': 'ɪ',
  'j': 'ʤ',
  'k': 'k',
  'l': 'l',
  'm': 'm',
  'n': 'n',
  'o': 'ɑ',
  'p': 'p',
  'q': 'k',
  'r': 'r',
  's': 's',
  't': 't',
  'u': 'ʌ',
  'v': 'v',
  'w': 'w',
  'x': 'ks',
  'y': 'j',
  'z': 'z',
};

String _letterToSound(String word) {
  var w = word.toLowerCase().replaceAll(RegExp("[^a-z']"), '');
  if (w.isEmpty) return '';
  final String? preferred = _preferred[w];
  if (preferred != null) return _modelPhonemes(preferred);
  final String? cmu = _cmudict[w];
  if (cmu != null) return _modelPhonemes(cmu);
  final String? fixed = _exceptions[w];
  if (fixed != null) return _modelPhonemes(fixed);

  // A silent final `e` marks a long vowel in English; the vowel rules above
  // already produce a long vowel for most of these, so just drop it.
  var droppedE = false;
  if (w.length > 2 && w.endsWith('e') && !w.endsWith('ee')) {
    w = w.substring(0, w.length - 1);
    droppedE = true;
  }

  final StringBuffer out = StringBuffer();
  int i = 0;
  outer:
  while (i < w.length) {
    for (final List<String> rule in _rules) {
      if (w.startsWith(rule[0], i)) {
        out.write(rule[1]);
        i += rule[0].length;
        continue outer;
      }
    }
    final String char = w[i];
    out.write(_letters[char] ?? '');
    i++;
  }
  if (droppedE && out.isEmpty) out.write('ə');
  return _modelPhonemes(out.toString());
}

String _speakRun(String run) {
  final List<String> words = run.split(RegExp(r'\s+'));
  final List<String> spoken = <String>[];
  for (final String word in words) {
    if (word.isEmpty) continue;
    final String sounds = _letterToSound(word);
    if (sounds.isNotEmpty) spoken.add(sounds);
  }
  return spoken.join(' ');
}

/// Replace Latin runs with approximate phonemes, leaving Burmese untouched.
String replaceEnglishRuns(String text) {
  if (!_latin.hasMatch(text)) return text;
  final StringBuffer out = StringBuffer();
  int last = 0;
  for (final RegExpMatch match in _latinRun.allMatches(text)) {
    out.write(text.substring(last, match.start));
    out.write(_speakRun(match[0]!));
    last = match.end;
  }
  out.write(text.substring(last));
  return out.toString().replaceAll(RegExp('  +'), ' ').trim();
}
