/// Lightweight two-language strings for the app shell.
library;

enum AppLanguage { my, en }

class L10n {
  const L10n(this._language);

  final AppLanguage _language;

  bool get isMyanmar => _language == AppLanguage.my;

  String t(String my, String en) => isMyanmar ? my : en;

  // Shell / navigation
  String get appName => 'Myanmar TTS App';
  String get appTagline => 'Nara Model Engine Offline';
  String get generator => t('အသံထွက်', 'Generator');
  String get settings => t('ဆက်တင်', 'Settings');
  String get docs => t('စာတမ်း', 'Docs');
  String get about => t('အကြောင်း', 'About');
  String get admin => t('Admin', 'Admin');
  String get connectAdmin => t('Admin ကို ဆက်သွယ်ရန်', 'Connect admin');
  String get back => t('နောက်သို့', 'Back');
  String get close => t('ပိတ်မည်', 'Close');
  String get retry => t('ပြန်ကြိုးစားမည်', 'Retry');
  String get copy => t('ကူးယူ', 'Copy');
  String get clear => t('ရှင်းလင်း', 'Clear');
  String get cancel => t('မလုပ်တော့ပါ', 'Cancel');
  String get save => t('သိမ်းမည်', 'Save');

  // Get started
  String get welcomeEyebrow => t('အော့ဖ်လိုင်း · ကိုယ်ပိုင် · မြန်မာ', 'OFFLINE · PRIVATE · MYANMAR');
  String get welcomeTitle => t('မြန်မာ အသံထွက်\nအော့ဖ်လိုင်း အက်ပ်', 'Myanmar TTS\nfully offline');
  String get welcomeBody => t(
        'စာသားကို ရိုက်ထည့်ပြီး သဘာဝကျတဲ့ မြန်မာအသံဖြင့် ဖတ်ပြပါ။ '
        'မော်ဒယ်ကို တစ်ကြိမ် ဒေါင်းလုပ်ပြီးပါက အင်တာနက် မလိုပါ။',
        'Type any text and hear it in a natural Myanmar voice. '
        'Download a voice once, then use the app without internet.',
      );
  String get getStarted => t('စတင်အသုံးပြုမည်', 'Get started');
  String get alreadyHaveCode =>
      t('Code ရှိပြီးသားလား။ မှတ်ပုံတင်ရန် နှိပ်ပါ', 'Already have a code? Register here.');
  String get featureOffline => t('အော့ဖ်လိုင်း', 'Offline');
  String get featureOfflineBody =>
      t('မော်ဒယ်ကို တစ်ကြိမ်ဒေါင်းလုပ်ပြီး အင်တာနက်မလိုဘဲ အသုံးပြုနိုင်သည်', 'Download once, then speak without internet.');
  String get featureVoices => t('အသံ ၄ မျိုး', '4 voices');
  String get featureVoicesBody =>
      t('အမျိုးသမီးနှင့် အမျိုးသား အသံ ၄ မျိုး ရွေးချယ်နိုင်သည်', 'Choose from four female and male voices.');
  String get featureExport => t('WAV / MP3', 'WAV / MP3');
  String get featureExportBody =>
      t('ဖတ်ပြချက်ကို WAV သို့မဟုတ် MP3 ဖိုင်အဖြစ် သိမ်းနိုင်သည်', 'Save any reading as a WAV or MP3 file.');
  String get featurePrivate => t('ကိုယ်ပိုင်', 'Private');
  String get featurePrivateBody =>
      t('စာသားများကို ဆာဗာသို့ မပို့ပါ။ စက်ပေါ်တွင်သာ အလုပ်လုပ်သည်', 'Your text never leaves the device. Everything runs on-device.');
  String get stepRegister => t('မှတ်ပုံတင်ပါ', 'Register');
  String get stepCode => t('Code ထည့်ပါ', 'Enter code');
  String get stepUse => t('အသုံးပြုပါ', 'Start using');

  // Register
  String get registerTitle => t('မှတ်ပုံတင်ခြင်း', 'Registration');
  String get registerSubtitle =>
      t('အက်ပ်အသုံးပြုရန် အီးမေးလ်ဖြင့် မှတ်ပုံတင်ပါ', 'Register with your email to use the app.');
  String get stepOneRegister => t('၁။ အီးမေးလ် ဖြင့် မှတ်ပုံတင်ပါ', '1. Register with email');
  String get stepTwoCode => t('၂။ Admin ပေးသော Code ထည့်ပါ', '2. Enter the admin code');
  String get emailLabel => t('အီးမေးလ် (Gmail)', 'Email (Gmail)');
  String get emailHint => 'example@gmail.com';
  String get emailNote => t(
        'အတု/ယာယီ အီးမေးလ် လက်မခံပါ။ လိပ်စာကို MX ဖြင့် စစ်ဆေးပါသည်။',
        'Fake or temporary emails are rejected. The address is checked via MX.',
      );
  String get registerButton => t('မှတ်ပုံတင်မည်', 'Register');
  String get codeTitle => t('Admin ပေးသော Code ထည့်ပါ', 'Enter the code from the admin');
  String get codeLabel => t('Code 6 လုံး', '6-digit code');
  String get verifyButton => t('အတည်ပြုမည်', 'Verify');
  String get editEmail => t('အီးမေးလ် ပြန်ပြင်မည်', 'Edit email');
  String get awaitingAdmin =>
      t('Code 6 လုံးကို ရယူရန် Admin ကို ဆက်သွယ်ပါ', 'Contact the admin to get your 6-digit code');
  String get awaitingAdminBody => t(
        'မှတ်ပုံတင်မှု Bot သို့ ရောက်ရှိပါပြီ။ Admin က အတည်ပြုပြီးလျှင် Code ကို ပေးပို့ပါမည်။',
        'Your registration reached the bot. The admin will send you the code after approval.',
      );
  String get registeredEmail => t('မှတ်ပုံတင်ထားသော အီးမေးလ်', 'Registered email');
  String get userId => 'USER_ID';
  String get userIdNote => t(
        'Admin ကို ဆက်သွယ်ရာတွင် ဤ User ID ကို ပြောပါ',
        'Give this User ID to the admin.',
      );

  // Settings
  String get settingsTitle => t('ဆက်တင်', 'Settings');
  String get settingsSubtitle =>
      t('အက်ပ် အတွေ့အကြုံကို သင့်လိုအပ်ချက်နှင့် ကိုက်ညီအောင် ချိန်ညှိပါ', 'Tune the app to your needs.');
  String get appearance => t('အသွင်အပြင်', 'Appearance');
  String get language => t('ဘာသာစကား', 'Language');
  String get languageDesc => t('အက်ပ် ဘာသာစကားကို ရွေးပါ', 'Choose the app language.');
  String get myanmar => t('မြန်မာ', 'Myanmar');
  String get english => 'English';
  String get lightMode => t('အလင်းမုဒ်', 'Light mode');
  String get lightModeDesc =>
      t('အလင်းမုဒ် ဖွင့်/ပိတ် (ပိတ်ပါက မှောင်မုဒ်)', 'Turn light mode on or off (off uses dark mode).');
  String get storagePermission => t('သိုလှောင်မှု ခွင့်ပြုချက်', 'Storage permission');
  String get storagePermissionDesc =>
      t('WAV/MP3 ဖိုင်များ သိမ်း/ဖတ်ရန် ခွင့်ပြုချက်', 'Permission to save and read WAV/MP3 files.');
  String get storagePermissionNote => t(
        'Android 13+ တွင် READ_MEDIA_AUDIO လိုအပ်သည်။ ခွင့်မပြုလည်း အက်ပ်၏ ကိုယ်ပိုင် '
        'ဖိုင် ထုတ်ယူမှု များ ဆက်လက်အလုပ်လုပ်ပါသည်။',
        'Android 13+ uses READ_MEDIA_AUDIO. The app can still export to its private folder if you skip this.',
      );
  String get granted => t('ခွင့်ပြုပြီး', 'Granted');
  String get notGranted => t('မခွင့်ပြုရသေးပါ', 'Not granted');
  String get grant => t('ခွင့်ပြုမည်', 'Grant');
  String get openSystemSettings => t('စနစ် ဆက်တင်', 'System settings');
  String get voiceStorage => t('အသံ သိုလှောင်မှု', 'Voice storage');
  String get voiceStorageDesc => t('အသံတစ်ခုလျှင် ၁၈၆ MB ခန့်', 'About 186 MB per voice.');
  String get manageVoices => t('အသံများ စီမံရန်', 'Manage voices');
  String get account => t('အကောင့်', 'Account');
  String get accountDesc =>
      t('မှတ်ပုံတင်ထားသော အီးမေးလ်နှင့် လိုင်စင်', 'Registered email and license.');
  String get active => t('အသုံးပြုနိုင်ပါပြီ', 'Active');
  String get signOut => t('ထွက်မည်', 'Sign out');
  String get signOutTitle => t('ထွက်မည်', 'Sign out');
  String get signOutBody => t(
        'ဤစက်မှ လိုင်စင်ကို ဖျက်မည်လား။ ပြန်လည်အသုံးပြုရန် Code ပြန်လိုအပ်ပါမည်။',
        'Remove the license from this device? You will need the code again.',
      );
  String get aboutApp => t('အက်ပ် အကြောင်း', 'About the app');

  // Docs
  String get docsTitle => t('စာတမ်း', 'Docs');
  String get docsSubtitle =>
      t('အသုံးပြုနည်းနှင့် နည်းပညာ အချက်အလက်', 'How to use the app and how it works.');
  String get quickStart => t('အမြန်စတင်နည်း', 'Quick start');
  String get pipeline => t('အသံထွက် လုပ်ငန်းစဉ်', 'TTS pipeline');
  String get pipelineDesc => t(
        'စာသားမှ အသံဖိုင်အထိ အက်ပ်အတွင်း အဆင့်ဆင့် ဖြတ်သန်းသွားသည့် လမ်းကြောင်း။',
        'The path from text to an audio file, entirely inside the app.',
      );
  String get voicesTitle => t('အသံများ', 'Voices');
  String get voicesBody => t(
        'Nara Model Engine အသံ ၄ မျိုးရှိသည်။ တစ်ခုလျှင် ၁၈၆ MB ခန့်ရှိပြီး တစ်ကြိမ် ဒေါင်းလုပ်ပါက '
        'အော့ဖ်လိုင်း အသုံးပြုနိုင်သည်။',
        'Four Nara Model Engine voices are available. Each is about 186 MB and works offline after one download.',
      );
  String get exportTitle => t('ဖိုင် ထုတ်ယူခြင်း', 'Export');
  String get exportBody => t(
        'ဖတ်ပြချက်ကို WAV (အရည်အသွေးမြင့်) သို့မဟုတ် MP3 (128 kbps) အဖြစ် သိမ်းနိုင်သည်။ '
        'သိမ်းပြီးနောက် Downloads/Myanmar TTS App ထဲမှာ တွေ့နိုင်သည်။',
        'Save a reading as WAV (high quality) or MP3 (128 kbps). Files appear in Downloads/Myanmar TTS App.',
      );
  String get faqTitle => t('မေးလေ့ရှိသော မေးခွန်းများ', 'FAQ');
  String get faqInternetQ => t('အင်တာနက် မလိုဘူးလား။', 'Does it need internet?');
  String get faqInternetA => t(
        'မလိုပါ။ အသံဖိုင် ဒေါင်းလုပ်ပြီးပါက အသံထွက်ခြင်းအားလုံး စက်ပေါ်တွင် အလုပ်လုပ်သည်။',
        'No. After a voice pack is downloaded, all speech runs on the device.',
      );
  String get faqSizeQ => t('အသံဖိုင် ဘယ်လောက်ကြီးလဲ။', 'How big are voice packs?');
  String get faqSizeA => t(
        'အသံတစ်ခုလျှင် ၁၈၆ MB ခန့် ရှိသည်။ နေရာ မလုံလောက်ပါက အသုံးမလိုသော အသံကို ဖျက်နိုင်သည်။',
        'About 186 MB each. You can delete voices you no longer use.',
      );
  String get faqCodeQ => t('Code မရရင် ဘယ်လိုလုပ်မလဲ။', 'What if I do not get a code?');
  String get faqCodeA => t(
        'မှတ်ပုံတင်ပြီးနောက် Admin ကို ဆက်သွယ်ပါ။ Admin က အတည်ပြုပြီးလျှင် Code 6 လုံး ပေးပါမည်။',
        'Contact the admin after registering. The admin approves the request and sends a 6-digit code.',
      );
  String get faqPhoneQ => t('ဖုန်း ပြောင်းရင် ရပါသလား။', 'What if I change phones?');
  String get faqPhoneA => t(
        'လိုင်စင်သည် စက်တစ်ခုတည်းအတွက် ဖြစ်သည်။ ဖုန်းအသစ်တွင် မှတ်ပုံတင်ပြီး Code အသစ် ရယူပါ။',
        'The license is tied to one device. Register on the new phone and get a fresh code.',
      );

  // About
  String get aboutTitle => t('အကြောင်း', 'About');
  String get aboutSubtitle => t('အက်ပ်နှင့် Admin အချက်အလက်', 'App and admin information.');
  String get appInfo => t('အက်ပ် အချက်အလက်', 'App info');
  String get adminInfo => t('Admin အချက်အလက်', 'Admin info');
  String get version => t('ဗားရှင်း', 'Version');
  String get engine => t('အင်ဂျင်', 'Engine');
  String get license => t('လိုင်စင်', 'License');
  String get offline => t('အော့ဖ်လိုင်း', 'Offline');
  String get yes => t('ဟုတ်သည်', 'Yes');
  String get adminName => 'amkyaw.dev.1';
  String get adminHandle => '@amkyaw.dev.1';
  String get botHandle => '@TTS_App_Accepbot';
  String get contactOnTikTok => t('TikTok တွင် ဆက်သွယ်ရန်', 'Contact on TikTok');
  String get builtWith => 'Nara Model Engine · Flutter · ONNX Runtime';
  String get aboutBody => t(
        'Myanmar TTS App သည် မြန်မာဘာသာစကားအတွက် အော့ဖ်လိုင်း အသံထွက် အက်ပ်ဖြစ်သည်။ '
        'Nara Model Engine ကို ဖုန်းပေါ်တွင် ONNX Runtime ဖြင့် တိုက်ရိုက် run သည်။',
        'Myanmar TTS App is an offline text-to-speech app for Myanmar. It runs the Nara Model Engine on-device with ONNX Runtime.',
      );
  String get adminBody => t(
        'မှတ်ပုံတင်ခြင်း၊ Code နှင့် အက်ပ် အသုံးပြုခွင့်ဆိုင်ရာ မေးခွန်းများအတွက် Admin ကို ဆက်သွယ်ပါ။',
        'Contact the admin for registration, codes and app access questions.',
      );

  // Generator
  String get generatorTitle => t('အသံထွက် စတူဒီယို', 'TTS Generator');
  String get generatorSubtitle => 'Nara Model Engine Offline';
  String get openingEngine => t('အသံစနစ် ဖွင့်နေသည်…', 'Starting the engine…');
  String get noVoiceTitle => t('အသံဖိုင် မရှိသေးပါ', 'No voice installed yet');
  String get noVoiceBody => t(
        'Nara Model Engine အသံတစ်ခုကို တစ်ကြိမ် ဒေါင်းလုပ်ပါ။ ပြီးပါက အင်တာနက် မလိုဘဲ '
        'အသံထွက်နိုင်ပါသည်။ အသံတစ်ခုလျှင် ၁၈၆ MB ခန့် ရှိပါသည်။',
        'Download a Nara Model Engine voice once. After that, speech works without internet. Each voice is about 186 MB.',
      );
  String get chooseVoice => t('အသံ ရွေးချယ် ဒေါင်းလုပ်မည်', 'Choose and download a voice');
  String get importFile => t('SRT/TXT တင်မည်', 'Import SRT/TXT');
  String get importedFile => t('တင်ထားသော ဖိုင်', 'Imported file');
  String get splitLines => t('စာကြောင်းအလိုက် ခွဲဖတ်မည်', 'Split by line');
  String get splitLinesDesc => t(
        'စာကြောင်းတစ်ကြောင်းချင်းကို ဝါကျအဖြစ် သတ်မှတ်ပြီး ဖတ်ပြမည်',
        'Treat each line as its own sentence.',
      );
  String get savedTo => t('သိမ်းထားသည့်နေရာ', 'Saved to');
  String get textPill => t('စာသား', 'Text');
  String get chars => t('လုံး', 'chars');
  String get editorHint => t(
        'ဖတ်ပြစေချင်တဲ့ စာသားကို ဒီမှာ ရိုက်ထည့်ပါ…',
        'Type the text you want to hear…',
      );
  String get play => t('ဖတ်ပြမည်', 'Speak');
  String get speaking => t('ဖတ်ပြနေသည်…', 'Speaking…');
  String get rendering => t('ဖိုင် ပြုလုပ်နေသည်…', 'Rendering…');
  String get stop => t('ရပ်မည်', 'Stop');
  String get speed => t('အမြန်နှုန်း', 'Speed');
  String get exportWav => t('WAV ဖိုင် သိမ်းမည်', 'Save WAV');
  String get exportMp3 => t('MP3 (128 kbps) ဖိုင် သိမ်းမည်', 'Save MP3 (128 kbps)');
  String get exportBoth =>
      t('WAV + MP3 (တူညီသော PCM)', 'WAV + MP3 (same PCM)');
  String get exportOriginalNote => t(
        'Export သည် 1.00× ဖြင့် မူရင်းအသံအတိုင်း ထွက်ပါသည်',
        'Exports always use 1.00× to preserve the original voice.',
      );
  String get openPlayer => t('ဖွင့်နားထောင်မည်', 'Open player');
  String get samples => t('နမူနာ စာကြောင်းများ', 'Sample sentences');
  String get history => t('မကြာသေးမီ ဖတ်ပြခဲ့သည်', 'Recent');
  String get chunk => t('အပိုင်း', 'Chunk');
  String get phoneme => 'PHONEME';
  String get style => 'STYLE';
  String get warnings => t('အသံထွက်မရသော စာလုံး', 'Unpronounceable characters');
  String get debugInfo => t('Debug အချက်အလက်', 'Debug info');
  String get voice => t('အသံ', 'Voice');
  String get manageVoicesTooltip => t('အသံများ စီမံရန်', 'Manage voices');

  // Voices page
  String get voicesPageTitle => t('အသံများ', 'Voices');
  String get voicesIntro => t(
        'အသံတစ်ခုလျှင် ၁၈၆ MB ခန့် ရှိပါသည်။ တစ်ကြိမ် ဒေါင်းလုပ်ပြီးပါက အင်တာနက် မလိုဘဲ အသံထွက်နိုင်ပါသည်။',
        'Each voice is about 186 MB. After one download it works without internet.',
      );
  String get download => t('ဒေါင်းလုပ်', 'Download');
  String get downloading => t('ဒေါင်းလုပ်နေသည်…', 'Downloading…');
  String get stopDownload => t('ရပ်မည်', 'Stop');
  String get select => t('ရွေးမည်', 'Select');
  String get preview => t('နမူနာ', 'Preview');
  String get delete => t('ဖျက်မည်', 'Delete');
  String get deleteVoiceTitle => t('အသံဖိုင် ဖျက်မည်', 'Delete voice');
  String get deleteVoiceBody => t(
        'ဤအသံဖိုင်ကို ဖျက်မည်လား။ ပြန်လည် အသုံးပြုရန် ပြန်ဒေါင်းလုပ်ရပါမည်။',
        'Delete this voice? You will need to download it again to use it.',
      );
  String get keepVoice => t('မဖျက်တော့ပါ', 'Keep');

  // Player
  String get playerTitle => t('အသံ ဖွင့်စက်', 'Audio player');
  String get replay => t('ပြန်ဖွင့်', 'Replay');
  String get share => t('မျှဝေ', 'Share');
  String get openError => t('ဖွင့်၍ မရပါ', 'Could not open');
  String get shareError => t('မျှဝေ၍ မရပါ', 'Could not share');
}
