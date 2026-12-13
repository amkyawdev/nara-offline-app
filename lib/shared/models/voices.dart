/// The four Nara Mini v1 voices, with the checksums published in the model's
/// `SHA256SUMS`. A download is only accepted when all three files match.
library;

enum NaraVoiceGender { female, male }

class NaraVoice {
  const NaraVoice({
    required this.id,
    required this.gender,
    required this.name,
    required this.myanmarName,
    required this.tagline,
    required this.encoderSha256,
    required this.decoderSha256,
    required this.metadataSha256,
  });

  /// Directory name in the model repo, e.g. `ko-banyar`.
  final String id;

  final NaraVoiceGender gender;

  /// Display name, e.g. `Ko Banyar`.
  final String name;

  /// The name in Myanmar script.
  final String myanmarName;

  /// One line about the voice character.
  final String tagline;

  final String encoderSha256;
  final String decoderSha256;
  final String metadataSha256;

  /// Voice packs are downloaded from the model's own repository.
  String urlFor(String file) =>
      'https://huggingface.co/YeeNyunn/nara-mini-v1/resolve/main/onnx/$id/$file';

  /// Roughly 190 MB per voice: 78 MB encoder plus 112 MB decoder.
  static const int downloadBytes = 111686677 + 78268090 + 40669;
}

const List<NaraVoice> naraVoices = <NaraVoice>[
  NaraVoice(
    id: 'shoon',
    gender: NaraVoiceGender.female,
    name: 'Shoon',
    myanmarName: 'ရွှန်',
    tagline: 'ရှင်းလင်းပြီး နူးညံ့သော အမျိုးသမီးအသံ',
    encoderSha256: '96d01ea2e861cfc38b0423b56f56896404a786382b2af1f4a8299464df6b06ae',
    decoderSha256: '317c6248bbee3091152333e0d9976c3005bbf30e131552d4fb2585e879291814',
    metadataSha256: 'e98214f5c1f9710bb4e0ae3e40e6baa3ef3a8667400c0f2bdae8980020717d1a',
  ),
  NaraVoice(
    id: 'thazin',
    gender: NaraVoiceGender.female,
    name: 'Thazin',
    myanmarName: 'သဇင်',
    tagline: 'တည်ငြိမ်ပြီး ပြတ်သားသော အသံ',
    encoderSha256: '61f4e9c34624540d8e9ab8163f741b785bc2f17f7db8a98694aa87720d1fa7cd',
    decoderSha256: '2fea887904a2e7098757e4a1a111b6c59ceae8f1ce76f78f8600cb0e66e58824',
    metadataSha256: '56aabb3af53b530e522155ea78edca6547f3eed35da47ff39522d18c4b3a83be',
  ),
  NaraVoice(
    id: 'ko-banyar',
    gender: NaraVoiceGender.male,
    name: 'Ko Banyar',
    myanmarName: 'ကိုဗညား',
    tagline: 'နက်ရှိုင်းပြီး အေးဆေးသော အမျိုးသားအသံ',
    encoderSha256: '272ea5129a268995d17e7c551380fa021300d275f6d1d8c4c4b267bf389f6c77',
    decoderSha256: '021077f87009fd406c0b83645c94401f03c4f69cd767a5fb8197d3ba659d250c',
    metadataSha256: '4d08270607b233aef90d819ef37ed34411c28ac68ae5015343b81e506cb6a694',
  ),
  NaraVoice(
    id: 'htet-myat',
    gender: NaraVoiceGender.male,
    name: 'Htet Myat',
    myanmarName: 'ထက်မြတ်',
    tagline: 'လန်းဆန်းပြီး မြန်ဆန်သော အမျိုးသားအသံ',
    encoderSha256: 'c9ddd2726904c91a56f3dc9bb43bbf3e75a6f472a820e4e61db4e25af617b5bd',
    decoderSha256: '408df3eb84f516d27a2a09d416572ca58712412148c5fd2fd403df225c727f48',
    metadataSha256: '4f9d724b894d9ad17f055361b465addf4a2b6f20c0b63ae9592a6665015c5c2f',
  ),
];

const List<String> samplePassages = <String>[
  'မြန်မာဘာသာစကားကို offline မှာ အသံထွက်နိုင်ပါပြီ',
  'မင်္ဂလာပါ။ ကျွန်တော်တို့ မြန်မာ အသံထွက် အက်ပ်မှ ကြိုဆိုပါတယ်။',
  'ဒီနေ့ ရာသီဥတုက အရမ်းပူတယ်။ ရေများများ သောက်ပါ။',
  'မြန်မာဘာသာစကားကို အော့ဖ်လိုင်းမှာ အသံထွက်နိုင်ပါပြီ။',
  'ဈေးမှာ ငွေ ၅၀၀၀ ကျပ် ပေးပြီး စာအုပ် ဝယ်ခဲ့တယ်။',
  'ကျေးဇူးတင်ပါတယ်။ နောက်တစ်ခါ ပြန်လာခဲ့ပါဦး။',
];
