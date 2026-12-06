/// Burmese grapheme-to-phoneme for Nara Mini v1.
///
/// Line-by-line port of `frontend/g2p_my.py` from YeeNyunn/nara-mini-v1
/// (Apache-2.0), including its quirks: the mined schwa/voicing rules, the
/// `တစ်` reduction, and the space/comma merge pass. The phoneme strings this
/// produces are what the voice pack's vocabulary indexes.
library;

import 'package:nara_tts/core/utils/burmese_normalizer.dart';

/// Raised when a syllable does not fit the model's phonology.
class SyllableParseError implements Exception {
  SyllableParseError(this.syllable);
  final String syllable;

  @override
  String toString() => 'SyllableParseError($syllable)';
}

class G2pResult {
  const G2pResult(this.phon, this.errors);

  /// Space-separated syllable tokens, e.g. `m-ɪɴ-˧ g-ə l-a-˧`.
  final String phon;

  /// Syllables the parser rejected; they are dropped from [phon].
  final List<String> errors;
}

/// The mined contextual rules, indexed exactly as the reference expects.
class MinedRules {
  const MinedRules(this.voicing, this.schwa);

  /// `previous syllable|current syllable` → voice the onset.
  final Set<String> voicing;

  /// `next syllable|current syllable` → reduce the rhyme to a schwa.
  final Set<String> schwa;

  static const MinedRules empty = MinedRules(<String>{}, <String>{});
}

/// `ဣ-ဧ` plus `ဩ` `ဪ`.
bool _isIndependentVowel(int c) =>
    (c >= 0x1023 && c <= 0x1027) || c == 0x1029 || c == 0x102A;

bool _isConsonant(int c) => c >= 0x1000 && c <= 0x1021;

bool _isSyllableStart(int c) => _isConsonant(c) || _isIndependentVowel(c);

/// Medials, vowel signs, tone marks, asat and the `ော်` sentinel.
const Set<int> _continuation = <int>{
  0x102B, 0x102C, 0x102D, 0x102E, 0x102F, 0x1030, 0x1031, 0x1032, //
  0x1036, 0x1037, 0x1038, 0x103A, 0x103B, 0x103C, 0x103D, 0x103E,
  0xE001,
};

const int _asat = 0x103A;

final RegExp _latinRun = RegExp("[A-Za-z][A-Za-z']*");

/// Split normalised text into syllables, Latin words and single other chars.
List<String> splitSyllables(String text) {
  final List<String> out = <String>[];
  String cur = '';
  int i = 0;
  while (i < text.length) {
    final int c = text.codeUnitAt(i);
    if (_isSyllableStart(c)) {
      // A consonant followed by asat closes the previous syllable.
      final bool isFinal = i + 1 < text.length && text.codeUnitAt(i + 1) == _asat;
      if (cur.isNotEmpty && !isFinal) {
        out.add(cur);
        cur = String.fromCharCode(c);
      } else {
        cur += String.fromCharCode(c);
      }
      i++;
    } else if (_continuation.contains(c)) {
      cur += String.fromCharCode(c);
      i++;
    } else {
      if (cur.isNotEmpty) {
        out.add(cur);
        cur = '';
      }
      final Match? latin = _latinRun.matchAsPrefix(text, i);
      if (latin != null) {
        out.add(latin[0]!);
        i = latin.end;
        continue;
      }
      out.add(String.fromCharCode(c));
      i++;
    }
  }
  if (cur.isNotEmpty) out.add(cur);
  return out;
}

/// Onsets keyed by consonant code point.
const Map<int, String> _onset = <int, String>{
  0x1000: 'k', 0x1001: 'kʰ', 0x1002: 'g', 0x1003: 'g', 0x1004: 'ŋ',
  0x1005: 's', 0x1006: 'sʰ', 0x1007: 'z', 0x1008: 'z', 0x1009: 'ɲ',
  0x100A: 'ɲ', 0x100B: 't', 0x100C: 'tʰ', 0x100D: 'd', 0x100E: 'd',
  0x100F: 'n', 0x1010: 't', 0x1011: 'tʰ', 0x1012: 'd', 0x1013: 'd',
  0x1014: 'n', 0x1015: 'p', 0x1016: 'pʰ', 0x1017: 'b', 0x1018: 'b',
  0x1019: 'm', 0x101A: 'j', 0x101B: 'j', 0x101C: 'l', 0x101D: 'w',
  0x101E: 'θ', 0x101F: 'h', 0x1020: 'l', 0x1021: 'ʔ',
};

const Map<String, String> _velarPalatal = <String, String>{
  'k': 'tɕ',
  'kʰ': 'tɕʰ',
  'g': 'dʑ',
};

const Map<String, String> _aspirate = <String, String>{
  'm': 'm̥',
  'n': 'n̥',
  'ɲ': 'ɲ̥',
  'ŋ': 'ŋ̊',
  'l': 'l̥',
  'j': 'ʃ',
  'w': 'w̥',
};

/// Independent vowels: onset, rhyme, tone.
const Map<String, List<String>> _independentSyllable = <String, List<String>>{
  'ဣ': <String>['ʔ', 'i', 'ˀ'],
  'ဤ': <String>['ʔ', 'i', '˧'],
  'ဥ': <String>['ʔ', 'u', 'ˀ'],
  'ဦ': <String>['ʔ', 'u', '˧'],
  'ဧ': <String>['ʔ', 'e', '˧'],
  'ဩ': <String>['ʔ', 'ɔ', '˥'],
  'ဪ': <String>['ʔ', 'ɔ', '˧'],
};

/// Open rhymes: rhyme and tone.
const Map<String, List<String>> _openRhyme = <String, List<String>>{
  '': <String>['a', 'ˀ'],
  'ာ': <String>['a', '˧'],
  'ိ': <String>['i', 'ˀ'],
  'ီ': <String>['i', '˧'],
  'ု': <String>['u', 'ˀ'],
  'ူ': <String>['u', '˧'],
  'ေ': <String>['e', '˧'],
  'ဲ': <String>['ɛ', '˥'],
  'ော': <String>['ɔ', '˥'],
  'ို': <String>['o', '˧'],
};

/// Final classes. `က ဂ` close with a glottal stop, `င` with a nasal, etc.
const Set<int> _finalK = <int>{0x1000, 0x1002};
const Set<int> _finalS = <int>{0x1005, 0x1007};
const Set<int> _finalT = <int>{
  0x1010, 0x1012, 0x1015, 0x1017, 0x100B, 0x100D, 0x101E,
};
const Set<int> _finalN = <int>{0x1014, 0x1019, 0x100F};
const Set<int> _finalNg = <int>{0x1004};
const Set<int> _finalNy = <int>{0x1009};

String? _finalClass(int c) {
  if (_finalK.contains(c)) return 'F_K';
  if (_finalS.contains(c)) return 'F_S';
  if (_finalT.contains(c)) return 'F_T';
  if (_finalN.contains(c)) return 'F_N';
  if (_finalNg.contains(c)) return 'F_NG';
  if (_finalNy.contains(c)) return 'F_NY';
  return null;
}

/// Closed rhymes keyed `vowel sign|final class`.
const Map<String, String> _closedRhyme = <String, String>{
  '|F_K': 'ɛʔ',
  '|F_S': 'ɪʔ',
  '|F_T': 'aʔ',
  'ိ|F_T': 'eɪʔ',
  'ု|F_T': 'oʊʔ',
  'ွ|F_T': 'ʊʔ',
  'ို|F_K': 'aɪʔ',
  'ော|F_K': 'aʊʔ',
  'ွ|F_S': 'ɪʔ',
  'ိ|F_S': 'ɪʔ',
  'ု|F_S': 'ʊʔ',
  '|F_NG': 'ɪɴ',
  '|F_NY': 'ɪɴ',
  '|F_N': 'aɴ',
  'ာ|F_T': 'aʔ',
  'ာ|F_N': 'aɴ',
  'ေ|F_T': 'ɪʔ',
  'ု|F_K': 'oʊʔ',
  'ာ|F_NY': 'ɪɴ',
  'ိ|F_K': 'eɪʔ',
  'ိ|F_NG': 'eɪɴ',
  'ို|F_N': 'aɪɴ',
  'ိ|F_N': 'eɪɴ',
  'ု|F_N': 'oʊɴ',
  'ွ|F_N': 'ʊɴ',
  'ို|F_NG': 'aɪɴ',
  'ော|F_NG': 'aʊɴ',
};

const Map<String, String> _punctuation = <String, String>{
  '၊': ',',
  '။': '.',
  ',': ',',
  '.': '.',
  '?': '?',
  '!': '!',
  ' ': ' ',
};

/// The vowel-sign order the reference canonicalises to before lookup.
const String _rhymeOrder = 'ေိီုူာဲ';

final RegExp _syllableRe = RegExp(
  r'^([\u1000-\u1021])'
  r'([\u103B\u103C\u103D\u103E]*)'
  r'([\u102B\u102C\u102D\u102E\u102F\u1030\u1031\u1032]*)'
  r'(?:([\u1000-\u1021])\u103A)?'
  r'(\u1036?)(\u1037?)(\u1038?)(\u1037?)$',
);

/// Parse one syllable into `onset[-medial]-rhyme[-tone]`.
String parseSyllable(String syllable) {
  final List<String>? independent = _independentSyllable[syllable];
  if (independent != null) {
    return '${independent[0]}-${independent[1]}-${independent[2]}';
  }

  final Match? m = _syllableRe.firstMatch(syllable);
  if (m == null) throw SyllableParseError(syllable);

  final int base = m[1]!.codeUnitAt(0);
  final String medials = m[2]!;
  String vowels = m[3]!;
  final String finalConsonant = m[4] ?? '';
  final String anusvara = m[5]!;
  final String dot1 = m[6]!;
  final String visarga = m[7]!;
  final String dot2 = m[8]!;
  final String dot = dot1.isNotEmpty ? dot1 : dot2;

  String onset = _onset[base]!;
  String medial = '';
  if (medials.contains('ှ')) onset = _aspirate[onset] ?? onset;
  if (medials.contains('ျ') || medials.contains('ြ')) {
    if (_velarPalatal.containsKey(onset)) {
      onset = _velarPalatal[onset]!;
    } else if (onset == 'ŋ') {
      onset = 'ɲ';
    } else if (onset == 'ʃ' || onset == 'j') {
      // already palatal
    } else {
      medial = 'j';
    }
  }
  bool hasW = medials.contains('ွ');
  vowels = vowels.replaceAll('ါ', 'ာ');

  final List<String> sorted = vowels.split('')
    ..sort((String a, String b) =>
        _rhymeOrder.indexOf(a).compareTo(_rhymeOrder.indexOf(b)));
  final String vkey = sorted.join();

  String? rhyme;
  String? tone;

  if (finalConsonant.isNotEmpty || anusvara.isNotEmpty) {
    final String? fc =
        anusvara.isNotEmpty ? 'F_N' : _finalClass(finalConsonant.codeUnitAt(0));
    if (finalConsonant == 'ယ') {
      rhyme = vkey == 'ို' ? 'o' : 'ɛ';
      tone = '˧';
    } else if (finalConsonant == 'လ' || finalConsonant == 'ဟ') {
      final List<String>? open = _openRhyme[vkey];
      if (open == null) throw SyllableParseError(syllable);
      rhyme = open[0];
      tone = '˧';
    } else if (finalConsonant == 'ည') {
      rhyme = vkey == 'ေ' ? 'ɛ' : 'e';
      tone = '˧';
    } else if (fc != null) {
      String wkey =
          (hasW && vkey.isEmpty && _closedRhyme.containsKey('ွ|$fc')) ? 'ွ' : vkey;
      if (wkey == 'ွ') hasW = false;
      rhyme = _closedRhyme['$wkey|$fc'];
      if (rhyme == null) throw SyllableParseError(syllable);
      if (base == 0x101D && vkey.isEmpty) {
        // `ဝ` before a final reads as a rounded vowel.
        rhyme = const <String, String>{'aʔ': 'ʊʔ', 'aɴ': 'ʊɴ'}[rhyme] ?? rhyme;
      }
      tone = rhyme.endsWith('ʔ') ? null : '˧';
    } else {
      throw SyllableParseError(syllable);
    }
  } else {
    final List<String>? open = _openRhyme[vkey];
    if (open == null) throw SyllableParseError(syllable);
    rhyme = open[0];
    tone = open[1];
  }

  if (tone != null) {
    if (visarga.isNotEmpty) {
      tone = '˥';
    } else if (dot.isNotEmpty) {
      tone = 'ˀ';
    }
  }

  final List<String> parts = <String>[onset];
  if (hasW) medial = medial.isEmpty ? 'w' : '${medial}w';
  if (medial.isNotEmpty) parts.add(medial);
  parts.add(rhyme);
  if (tone != null) parts.add(tone);
  return parts.join('-');
}

/// Voiced counterparts used by the mined rules.
const Map<String, String> _voiced = <String, String>{
  'k': 'g',
  'kʰ': 'g',
  's': 'z',
  'sʰ': 'z',
  't': 'd',
  'tʰ': 'd',
  'p': 'b',
  'pʰ': 'b',
  'tɕ': 'dʑ',
  'tɕʰ': 'dʑ',
  'θ': 'ð',
};

/// Classifier nouns that keep `တစ်` unreduced.
const Set<String> _classifiers = <String>{
  'ယောက်', 'ခု', 'ခါ', 'နေ့', 'ချက်', 'ချောင်း', 'လုံး', 'ဖက်', 'ကောင်', //
  'ရက်', 'မျိုး', 'ပတ်', 'ခေါက်', 'စု', 'ပါး', 'စီး', 'ဆူ', 'ရွက်',
  'စောင်', 'လက်', 'ပင်', 'အုပ်', 'ထည်', 'ခွန်း', 'လှမ်း', 'ဝိုင်း',
  'သျှူး', 'ချောင်', 'နာရီ', 'မိနစ်', 'လ', 'နှစ်', 'ကြိမ်', 'ဦး',
  'ပုဒ်', 'ခန်း', 'တန်း',
};

bool _titReduces(List<String> chunk, int i) {
  final String next = chunk[i + 1];
  if (_classifiers.contains(next)) return true;
  if (i > 0) {
    final String pair = '${chunk[i - 1]}|${chunk[i]}';
    if (i + 3 <= chunk.length && '${chunk[i + 1]}|${chunk[i + 2]}' == pair) {
      return false;
    }
    if (i >= 3 && '${chunk[i - 3]}|${chunk[i - 2]}' == pair) return false;
    if (chunk[i - 1] == next) return false;
  }
  return true;
}

List<String?> _applyMined(
  List<String> chunk,
  List<String?> parses,
  MinedRules rules,
) {
  final List<String?> out = List<String?>.of(parses);
  for (int i = 0; i < chunk.length; i++) {
    final String syllable = chunk[i];
    final String? parse = out[i];
    if (parse == null) continue;
    final List<String> parts = parse.split('-');
    if (syllable == 'တစ်' && i + 1 < chunk.length && _titReduces(chunk, i)) {
      out[i] = 't-ə';
      continue;
    }
    if (i > 0 &&
        rules.voicing.contains('${chunk[i - 1]}|$syllable') &&
        _voiced.containsKey(parts[0])) {
      parts[0] = _voiced[parts[0]]!;
      out[i] = parts.join('-');
    }
    if (i + 1 < chunk.length &&
        rules.schwa.contains('${chunk[i + 1]}|$syllable')) {
      out[i] = '${parts[0]}-ə';
    }
  }
  return out;
}

final Set<int> _medialTail = 'ါာိီုူေဲံ့း်ျြွှ'.codeUnits.toSet();

/// Parse the exception lexicon (tab separated: grapheme, phonemes).
Map<String, String> parseLexicon(String tsv) {
  final Map<String, String> lex = <String, String>{};
  for (final String line in tsv.split(RegExp(r'\r?\n'))) {
    if (line.isEmpty || line.startsWith('#')) continue;
    final List<String> cols = line.split('\t');
    if (cols.length < 2) continue;
    final String key = normalizeBurmese(cols[0])
        .replaceAll('ော်', '\ue001')
        .replaceAll('ေါ်', '\ue001');
    lex[key] = cols[1];
  }
  return lex;
}

/// Parse the mined contextual rules (tab separated: kind, context, syllable).
MinedRules parseMinedRules(String tsv) {
  final Set<String> voicing = <String>{};
  final Set<String> schwa = <String>{};
  for (final String line in tsv.split(RegExp(r'\r?\n'))) {
    if (line.isEmpty || line.startsWith('#')) continue;
    final List<String> cols = line.split('\t');
    if (cols.length < 3) continue;
    final String key = '${cols[1]}|${cols[2]}';
    if (cols[0] == 'voicing') {
      voicing.add(key);
    } else {
      schwa.add(key);
    }
  }
  return MinedRules(voicing, schwa);
}

/// Text to phoneme tokens.
G2pResult burmeseG2p(
  String text, {
  required Map<String, String> lexicon,
  MinedRules mined = MinedRules.empty,
}) {
  var work = normalizeBurmese(text)
      .replaceAll('ော်', '\ue001')
      .replaceAll('ေါ်', '\ue001');

  final List<String> out = <String>[];
  final List<String> errors = <String>[];
  final List<String> keys = lexicon.keys.toList()
    ..sort((String a, String b) => b.length.compareTo(a.length));

  // Longest-match the exception lexicon, refusing matches that cut a syllable.
  final List<List<String>> chunks = <List<String>>[];
  int i = 0;
  while (i < work.length) {
    String? hit;
    for (final String key in keys) {
      if (!work.startsWith(key, i)) continue;
      final int end = i + key.length;
      if (end < work.length && _medialTail.contains(work.codeUnitAt(end))) {
        continue;
      }
      hit = key;
      break;
    }
    if (hit != null) {
      chunks.add(<String>['PHON', lexicon[hit]!]);
      i += hit.length;
    } else {
      chunks.add(<String>['RAW', work[i]]);
      i++;
    }
  }

  void flush(String buffer) {
    final List<String> syllables = splitSyllables(buffer);
    final List<String> run = <String>[];

    void closeRun() {
      if (run.isEmpty) return;
      final List<String?> parses = <String?>[];
      for (final String syllable in run) {
        try {
          if (syllable == '\ue001') {
            parses.add('ʔ-ɔ-˧');
          } else if (syllable.contains('\ue001')) {
            final String parsed =
                parseSyllable(syllable.replaceAll('\ue001', 'ော'));
            parses.add(parsed.replaceFirst(RegExp(r'ɔ-˥$'), 'ɔ-˧'));
          } else {
            parses.add(parseSyllable(syllable));
          }
        } on SyllableParseError {
          parses.add(null);
          errors.add(syllable);
        }
      }
      for (final String? parse in _applyMined(run, parses, mined)) {
        if (parse != null) out.add(parse);
      }
      run.clear();
    }

    for (final String syllable in syllables) {
      if (syllable.isNotEmpty &&
          (_isSyllableStart(syllable.codeUnitAt(0)) ||
              syllable.contains('\ue001'))) {
        run.add(syllable);
      } else {
        closeRun();
        final String? punct = _punctuation[syllable];
        if (punct != null) {
          out.add(punct);
        } else if (syllable.trim().isNotEmpty) {
          out.add(syllable);
        } else {
          out.add(' ');
        }
      }
    }
    closeRun();
  }

  String buffer = '';
  for (final List<String> chunk in chunks) {
    if (chunk[0] == 'RAW') {
      buffer += chunk[1];
    } else {
      if (buffer.isNotEmpty) {
        flush(buffer);
        buffer = '';
      }
      out.add(chunk[1]);
    }
  }
  if (buffer.isNotEmpty) flush(buffer);

  // Punctuation clean-up: spaces become commas between Burmese runs, repeated
  // terminators collapse, and leading/trailing separators are dropped.
  final List<String> merged = <String>[];
  for (int idx = 0; idx < out.length; idx++) {
    final String token = out[idx];
    if (token == ' ') {
      String? next;
      for (int k = idx + 1; k < out.length; k++) {
        if (out[k] != ' ') {
          next = out[k];
          break;
        }
      }
      final bool lastIsStop = merged.isNotEmpty &&
          const <String>[',', '.', '?', '!'].contains(merged.last);
      if (merged.isNotEmpty &&
          !lastIsStop &&
          !isEnglishToken(merged.last) &&
          (next == null || !isEnglishToken(next))) {
        merged.add(',');
      }
    } else if (const <String>['.', '?', '!', ','].contains(token)) {
      if (merged.isNotEmpty && merged.last == ',') {
        merged[merged.length - 1] = token;
      } else if (merged.isNotEmpty &&
          const <String>['.', '?', '!'].contains(merged.last)) {
        if (token != merged.last) merged.add(token);
      } else {
        merged.add(token);
      }
    } else {
      merged.add(token);
    }
  }
  while (merged.isNotEmpty && merged.last == ',') {
    merged.removeLast();
  }
  while (merged.isNotEmpty &&
      const <String>[',', '.', '?', '!'].contains(merged.first)) {
    merged.removeAt(0);
  }
  return G2pResult(merged.join(' '), errors);
}

/// Tokens that already carry IPA/English phonemes rather than Burmese syllables.
final RegExp englishTokenRe = RegExp('[A-Za-zæðθŋʒɐ-ʯᵻˈˌː]');

bool isEnglishToken(String token) =>
    !token.contains('-') && englishTokenRe.hasMatch(token);
