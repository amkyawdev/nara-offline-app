/// Romanised Burmese name pronunciation.
///
/// Port of `frontend/nara_names.py` from YeeNyunn/nara-mini-v1 (Apache-2.0).
/// Burmese names are written in Latin script far more often than in Myanmar
/// script, so the model ships a small pronouncing map for them. Ambiguous words
/// only convert when they sit next to another known name.
library;

const Map<String, String> _nameMap = <String, String>{
  'ma': 'ma→',
  'daw': 'dɔ→',
  'ko': 'ko→',
  'u': 'ʔu↗',
  'tin': 'tiɴ→',
  'shwe': 'ʃwe→',
  'aung': 'ʔaʊɴ→',
  'kyaw': 'ʧɔ→',
  'zaw': 'zɔ→',
  'hla': 'ʰla→',
  'htet': 'tʰɛʔ',
  'naing': 'naɪɴ→',
  'thu': 'θu→',
  'moe': 'mo↗',
  'myat': 'mjaʔ',
  'min': 'miɴ→',
  'nyunt': 'ɲʊɴ↓',
  'khin': 'kʰiɴ→',
  'mya': 'mja↗',
  'hnin': 'ʰniɴ→',
  'su': 'su→',
  'phyo': 'pʰjo↗',
  'htun': 'tʰʊɴ→',
  'tun': 'tʊɴ→',
  'oo': 'ʔu↗',
  'zin': 'ziɴ→',
  'thet': 'θɛʔ',
  'nay': 'ne→',
  'lin': 'liɴ→',
  'kaung': 'kaʊɴ→',
  'shein': 'ʃeɪɴ→',
  'hein': 'heɪɴ→',
  'myo': 'mjo↗',
  'thant': 'θaɴ↓',
  'san': 'saɴ↗',
  'win': 'wɪɴ→',
  'may': 'me→',
  'soe': 'so↗',
  'ye': 'jɛ↗',
  'wai': 'we→',
  'thida': 'θi→ də ɡa→',
};

/// Words that are also ordinary English; convert only next to another name.
const Set<String> _ambiguous = <String>{
  'win',
  'may',
  'san',
  'u',
  'so',
  'soe',
  'ye',
  'tin',
  'ma',
};

final RegExp _nameWord = RegExp(r'\b[A-Z][a-z]+\b|\bU\b');

/// Rewrite capitalised Burmese names as phonemes.
String replaceNames(String text) {
  final List<RegExpMatch> words = _nameWord.allMatches(text).toList();
  final Set<int> keep = <int>{};
  for (int i = 0; i < words.length; i++) {
    final String word = words[i][0]!.toLowerCase();
    if (!_nameMap.containsKey(word)) continue;
    if (_ambiguous.contains(word)) {
      final bool prevOk = i > 0 &&
          _nameMap.containsKey(words[i - 1][0]!.toLowerCase()) &&
          text.substring(words[i - 1].end, words[i].start).trim().isEmpty;
      final bool nextOk = i + 1 < words.length &&
          _nameMap.containsKey(words[i + 1][0]!.toLowerCase()) &&
          text.substring(words[i].end, words[i + 1].start).trim().isEmpty;
      if (!prevOk && !nextOk) continue;
    }
    keep.add(i);
  }
  final StringBuffer out = StringBuffer();
  int last = 0;
  for (int i = 0; i < words.length; i++) {
    if (!keep.contains(i)) continue;
    out.write(text.substring(last, words[i].start));
    out.write(_nameMap[words[i][0]!.toLowerCase()]!);
    last = words[i].end;
  }
  out.write(text.substring(last));
  return out.toString();
}
