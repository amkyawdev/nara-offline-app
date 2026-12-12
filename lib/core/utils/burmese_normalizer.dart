/// Burmese text normalisation and number verbalisation.
///
/// Port of `frontend/g2p_my.py::normalize` and `frontend/my_numbers.py`
/// from YeeNyunn/nara-mini-v1 (Apache-2.0). The ordering of the replacements
/// below is load-bearing: changing it changes the phonemes the model receives.
library;

const String _kinzi = 'င်္';

/// Independent vowels that are read as an `အ` base plus a rhyme.
const List<List<String>> _independentToA = <List<String>>[
  <String>['ဣ', 'အိ'],
  <String>['ဤ', 'အီ'],
  <String>['ဥ', 'အု'],
  <String>['ဦ', 'အူ'],
  <String>['ဧ', 'အေ'],
  <String>['ဩ', 'အော'],
  <String>['ဪ', 'အော်'],
];

/// Stacked consonant (`က္` + consonant) becomes an asat-final consonant.
final RegExp _stack = RegExp('([\u1000-\u1021])\u1039');

/// Normalise Burmese text into the single-encoding form the G2P expects.
///
/// Handles zero-width noise, the `့်` ordering variant, `သြော်`/`သြ`, the
/// independent vowels, kinzi, stacked consonants, `ဿ`, `၎င်း` and the
/// abbreviated particles `၌ ၍ ၏`.
String normalizeBurmese(String text) {
  var out = text.replaceAll('\u200b', '').replaceAll('\ufeff', '');
  out = out.replaceAll('့်', '့်');
  out = out.replaceAll('သြော်', 'ဪ');
  out = out.replaceAll('သြ', 'ဩ');
  for (final List<String> pair in _independentToA) {
    out = out.replaceAll(pair[0], pair[1]);
  }
  out = out.replaceAll(_kinzi, 'င်');
  out = out.replaceAllMapped(_stack, (Match m) => '${m[1]}်');
  out = out.replaceAll('ဿ', 'သ်သ');
  out = out.replaceAll('၎င်း', 'လည်းကောင်း');
  out = out
      .replaceAll('၌', 'နှိုက်')
      .replaceAll('၍', 'ရွေ့')
      .replaceAll('၏', 'အိ');
  return out;
}

const List<String> _digitWords = <String>[
  'သုည',
  'တစ်',
  'နှစ်',
  'သုံး',
  'လေး',
  'ငါး',
  'ခြောက်',
  'ခုနစ်',
  'ရှစ်',
  'ကိုး',
];

const Map<int, String> _places = <int, String>{
  1: 'ဆယ်',
  2: 'ရာ',
  3: 'ထောင်',
  4: 'သောင်း',
};

/// A place word followed by another place takes the creaky tone mark.
const Map<String, String> _creaky = <String, String>{
  'ဆယ်': 'ဆယ့်',
  'ရာ': 'ရာ့',
  'ထောင်': 'ထောင့်',
};

const Map<String, String> _myanmarToAscii = <String, String>{
  '၀': '0',
  '၁': '1',
  '၂': '2',
  '၃': '3',
  '၄': '4',
  '၅': '5',
  '၆': '6',
  '၇': '7',
  '၈': '8',
  '၉': '9',
};

/// A `ဝ` run that also contains Myanmar digits is a digit run, not a letter.
final RegExp _waRun = RegExp('(?:[၀-၉]|ဝ(?![ါ-ှ]))+');

final RegExp _myanmarDigitRun = RegExp('[၀-၉]');

const String _digitClass = '[0-9၀-၉]';

/// Numbers, thousands separators, `k`, `%` and kyat amounts.
final RegExp _number = RegExp(
  '(?<int>$_digitClass{1,3}(?:,$_digitClass{3})+|$_digitClass+)'
  '(?:\\.(?<frac>$_digitClass+))?'
  '(?<k>[kK](?![A-Za-z]))?'
  '(?<pct>\\s?%)?'
  '(?<cur>\\s?(?:Ks|KS|ks|MMK|mmk|Kyats?|kyats?)\\b)?',
);

String _belowLakh(int n) {
  final String s = n.toString();
  final List<List<int>> parts = <List<int>>[];
  for (int i = 0; i < s.length; i++) {
    final int digit = int.parse(s[i]);
    final int place = s.length - 1 - i;
    if (digit != 0) parts.add(<int>[digit, place]);
  }
  final List<String> words = <String>[];
  for (int j = 0; j < parts.length; j++) {
    final int digit = parts[j][0];
    final int place = parts[j][1];
    if (place == 0) {
      words.add(_digitWords[digit]);
      continue;
    }
    String unit = _places[place]!;
    if (j < parts.length - 1) unit = _creaky[unit] ?? unit;
    // 10 is `တစ်ဆယ်` but 11 is `ဆယ့်တစ်`.
    final String lead = (digit == 1 && place == 1 && j == 0)
        ? ''
        : _digitWords[digit];
    words.add('$lead$unit');
  }
  return words.join();
}

/// Cardinal in spoken Burmese, lakh-based: 100000 is `တစ်သိန်း`.
String burmeseNumberWords(int n) {
  if (n == 0) return _digitWords[0];
  if (n < 100000) return _belowLakh(n);
  final int lakhs = n ~/ 100000;
  final int rest = n % 100000;
  return '${burmeseNumberWords(lakhs)}သိန်း${rest == 0 ? '' : _belowLakh(rest)}';
}

String _digitByDigit(String s) =>
    s.split('').map((String c) => _digitWords[int.parse(c)]).join(' ');

String _replaceNumber(Match m) {
  final String raw = m.group(1)!.split('').map((String c) => _myanmarToAscii[c] ?? c).join().replaceAll(',', '');
  final String? frac = m.group(2);
  final String out;
  final bool leadingZero = raw.length > 1 && raw.startsWith('0');
  if ((leadingZero && frac == null) || raw.length > 10) {
    out = _digitByDigit(raw);
  } else {
    int n = int.parse(raw);
    if (m.group(3) != null) n *= 1000;
    out = frac == null
        ? burmeseNumberWords(n)
        : '${burmeseNumberWords(n)} ဒသမ ${_digitByDigit(frac.split('').map((String c) => _myanmarToAscii[c] ?? c).join())}';
  }
  final String withPercent = m.group(4) == null ? out : '$out ရာခိုင်နှုန်း';
  return ' ${m.group(5) == null ? withPercent : '$withPercent ကျပ်'} ';
}

/// Rewrite digits as the Burmese words the model was trained to read.
///
/// Long numbers and leading-zero runs are read digit by digit, matching the
/// reference implementation.
String verbalizeNumbers(String text) {
  if (!RegExp(_digitClass).hasMatch(text)) return text;
  var out = text.replaceAllMapped(_waRun, (Match m) {
    final String run = m[0]!;
    return _myanmarDigitRun.hasMatch(run) ? run.replaceAll('ဝ', '၀') : run;
  });
  out = out.replaceAllMapped(_number, _replaceNumber);
  out = out.replaceAll(RegExp('[ \\t]{2,}'), ' ');
  out = out.replaceAll(RegExp(' (?=[!?.,။၊])'), '');
  return out.trim();
}


/// Non-speech annotations in subtitles, e.g. ``[ဂီတ]``, ``[music]`` or
/// ``<applause>``. TTS must skip them instead of reading the words.
final RegExp _speechAnnotations = RegExp(
  r'\[[^\]]*\]|［[^］]*］|\{[^}]*\}|<[^>]{1,40}>',
  dotAll: true,
);
final RegExp _annotationSpaces = RegExp(r'[ \t]{2,}');
final RegExp _spaceBeforePunctuation = RegExp(r'[ \t]+([။၊.!?…;:,])');

String stripSpeechAnnotations(String text) {
  var out = text.replaceAll(_speechAnnotations, ' ');
  out = out.replaceAll(_annotationSpaces, ' ');
  out = out.replaceAllMapped(
    _spaceBeforePunctuation,
    (Match match) => match[1] ?? '',
  );
  out = out.replaceAll(RegExp(r'\n[ \t]*\n+'), '\n');
  return out.trim();
}
