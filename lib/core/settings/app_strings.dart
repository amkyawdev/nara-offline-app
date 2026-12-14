/// Lightweight two-language strings for the app shell.
library;

enum AppLanguage { my, en }

class L10n {
  const L10n(this._language);

  final AppLanguage _language;

  bool get isMyanmar => _language == AppLanguage.my;

  String t(String my, String en) => isMyanmar ? my : en;

  // Shell / navigation
  String get appName => 'Zero Recap Offline App';
  String get appTagline => 'TTS · Voice Clone · Recap · Offline';
  String get generator => t('အသံထွက်', 'TTS');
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
  String get welcomeTitle => t('အသံထွက် · အသံပုံတူ\nအော့ဖ်လိုင်း Recap', 'TTS · Voice Clone\nOffline Recap');
  String get welcomeBody => t(
        'မြန်မာစာသားကို အသံထွက်ပါ၊ Reference အသံကို ပုံတူကူးပါ၊ SRT မှ Recap ထုတ်ပါ။ '
        'မော်ဒယ်များကို တစ်ကြိမ် ဒေါင်းလုပ်ပြီးပါက အင်တာနက် မလိုပါ။',
        'Speak Myanmar text, clone a reference voice, and build a narrated recap from SRT. '
        'Download the models once, then work without internet.',
      );
  String get getStarted => t('စတင်အသုံးပြုမည်', 'Get started');
  String get continueWithGoogle =>
      t('Google ဖြင့် ဆက်လုပ်မည်', 'Continue with Google');
  String get googleSignInFailed =>
      t('Google Sign-In မအောင်မြင်ပါ', 'Google Sign-In failed');
  String get googleSignInNeedsAndroidClient => t(
        'Google Sign-In အတွက် Android OAuth client လိုအပ်ပါသည်။\n'
        'Package: com.myanmar.tts\n'
        'SHA-1: 6D:27:82:21:F9:4D:62:DD:36:E5:76:E5:B1:03:6A:9E:82:41:BA:8A',
        'Google Sign-In needs an Android OAuth client.\n'
        'Package: com.myanmar.tts\n'
        'SHA-1: 6D:27:82:21:F9:4D:62:DD:36:E5:76:E5:B1:03:6A:9E:82:41:BA:8A',
      );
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
  String get voiceStorageDesc => t('အသံတစ်ခုလျှင် ၁၉၀ MB ခန့်', 'About 190 MB per voice.');
  String get manageVoices => t('အသံများ စီမံရန်', 'Manage voices');
  String get account => t('အကောင့်', 'Account');
  String get accountDesc =>
      t('မှတ်ပုံတင်ထားသော အီးမေးလ်နှင့် လိုင်စင်', 'Registered email and license.');
  String get accountTitle => t('အကောင့် အချက်အလက်', 'Account');
  String get noActiveAccount =>
      t('ဤစက်တွင် အကောင့် မရှိသေးပါ။', 'No active account on this device yet.');
  String get registerNow => t('အခု မှတ်ပုံတင်မည်', 'Register now');
  String get refresh => t('ပြန်စစ်မည်', 'Refresh');
  String get subscription => t('Subscription', 'Subscription');
  String get deviceLockedTitle =>
      t('ဤစက်တွင် အသုံးပြုပြီးဖြစ်သည်', 'This device is already activated');
  String get deviceLockedBody => t(
        'အက်ပ်ကို uninstall လုပ်ပြီး ပြန်ထည့်လည်း ဤစက်တွင် အကောင့်အသစ် ထပ်မံအသုံးမပြုနိုင်ပါ။ ပြန်လည်အသုံးပြုရန် Admin ကို ဆက်သွယ်ပါ။',
        'Reinstalling the app does not unlock a new account on this device. Contact the admin to reset it.',
      );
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
        'Nara Model Engine အသံ ၄ မျိုးရှိသည်။ တစ်ခုလျှင် ၁၉၀ MB ခန့်ရှိပြီး တစ်ကြိမ် ဒေါင်းလုပ်ပါက '
        'အော့ဖ်လိုင်း အသုံးပြုနိုင်သည်။',
        'Four Nara Model Engine voices are available. Each is about 190 MB and works offline after one download.',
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
        'အသံတစ်ခုလျှင် ၁၉၀ MB ခန့် ရှိသည်။ နေရာ မလုံလောက်ပါက အသုံးမလိုသော အသံကို ဖျက်နိုင်သည်။',
        'About 190 MB each. You can delete voices you no longer use.',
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
        'Zero Recap Offline App သည် မြန်မာ TTS၊ အသံပုံတူကူးခြင်းနှင့် အော့ဖ်လိုင်း Recap အတွက် အက်ပ်ဖြစ်သည်။ '
        'Nara Model Engine ကို ဖုန်းပေါ်တွင် ONNX Runtime ဖြင့် တိုက်ရိုက် run သည်။',
        'Zero Recap Offline App combines Myanmar TTS, voice cloning and offline recaps. It runs the Nara Model Engine on-device with ONNX Runtime.',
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
        'အသံထွက်နိုင်ပါသည်။ အသံတစ်ခုလျှင် ၁၉၀ MB ခန့် ရှိပါသည်။',
        'Download a Nara Model Engine voice once. After that, speech works without internet. Each voice is about 190 MB.',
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
      t('ဒေါင်းလုဒ် (WAV + MP3)', 'Download (WAV + MP3)');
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
        'အသံတစ်ခုလျှင် ၁၉၀ MB ခန့် ရှိပါသည်။ တစ်ကြိမ် ဒေါင်းလုပ်ပြီးပါက အင်တာနက် မလိုဘဲ အသံထွက်နိုင်ပါသည်။',
        'Each voice is about 190 MB. After one download it works without internet.',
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

  // Zero Recap shell
  String get clone => t('အသံပုံတူ', 'Voice Clone');
  String get recap => t('Recap', 'Recap');
  String get quota => t('အခမဲ့ အသုံးပြုခွင့်', 'Free usage');
  String get approvalRequired => t('Admin အတည်ပြုချက် လိုအပ်ပါသည်', 'Admin approval required');
  String get approvalRequiredBody => t(
        'Admin က အတည်ပြုပြီး Code မပေးမချင်း အက်ပ်ကို အော့ဖ်လိုင်းတွင်ပါ အသုံးမပြုနိုင်ပါ။',
        'The app stays locked, even offline, until the admin approves your account and gives you a code.',
      );
  String get contactAdminForMore => t('အသုံးပြုခွင့် တိုးရန် Admin ကို ဆက်သွယ်ပါ', 'Contact the admin for more usage.');
  String get quotaExhaustedTitle => t('အခမဲ့ အသုံးပြုခွင့် ကုန်ပါပြီ', 'Free usage finished');
  String get quotaExhaustedBody => t(
        'ဤလုပ်ဆောင်ချက်အတွက် အခမဲ့ အသုံးပြုခွင့် ကုန်ဆုံးပါပြီ။ Admin ကို ဆက်သွယ်ပြီး အသုံးပြုခွင့် တိုးပါ။',
        'The free allowance for this feature is finished. Contact the admin to increase it.',
      );
  String quotaLine(String label, int used, int limit) =>
      '$label  $used / $limit';

  // Voice Clone page
  String get cloneTitle => t('အသံ ပုံတူကူးခြင်း', 'Voice Clone');
  String get cloneSubtitle => t(
        'Reference အသံတိုဖိုင်နှင့် မြန်မာစာသားဖြင့် အော့ဖ်လိုင်း အသံပုံတူ ထုတ်ပါ',
        'Clone a reference voice and speak Burmese text fully offline.',
      );
  String get cloneModelsTitle => t('Clone မော်ဒယ်များ', 'Clone models');
  String get cloneModelsBody => t(
        'tone_extract.onnx နှင့် tone_color.onnx (၁၅၀ MB ခန့်) ကို တစ်ကြိမ် ဒေါင်းလုပ်ပါ။',
        'Download tone_extract.onnx and tone_color.onnx once (about 150 MB).',
      );
  String get downloadCloneModels => t('Clone မော်ဒယ် ဒေါင်းလုပ်မည်', 'Download clone models');
  String get cloneModelsReady => t('Clone မော်ဒယ်များ အဆင်သင့်', 'Clone models ready');
  String get pickReference => t('Reference WAV ရွေးမည်', 'Pick reference WAV');
  String get recordReference => t('အသံ ဖမ်းယူမည်', 'Record reference');
  String get stopRecording => t('ဖမ်းယူမှု ရပ်မည်', 'Stop recording');
  String get recordingReference => t('ဖမ်းယူနေသည်', 'Recording');
  String get referenceSelected => t('ရွေးထားသော Reference', 'Selected reference');
  String get enrollVoice => t('အသံ မှတ်သားမည်', 'Enroll voice');
  String get enrolling => t('အသံ မှတ်သားနေသည်…', 'Enrolling…');
  String get enrollDone => t('အသံ မှတ်သားပြီး', 'Voice enrolled');
  String get cloneTextHint => t(
        'ပုံတူအသံဖြင့် ဖတ်ပြစေချင်သော မြန်မာစာသား…',
        'Burmese text to speak in the cloned voice…',
      );
  String get generateClone => t('ပုံတူအသံ ထုတ်မည်', 'Generate cloned speech');
  String get generatingClone => t('ပုံတူအသံ ထုတ်နေသည်…', 'Generating…');
  String get cloneReady => t('ပုံတူအသံ အဆင်သင့်', 'Cloned speech ready');
  String get cloneHowItWorks => t(
        'Nara က မြန်မာအသံထွက်ကို ထိန်းပြီး OpenVoice က အသံအရောင်ကို ကူးပေးသည်။ Timbre သာ ကူးသည်။',
        'Nara keeps the Burmese pronunciation; OpenVoice transfers the timbre only.',
      );
  String get noCloneProfiles => t('မှတ်သားထားသော အသံ မရှိသေးပါ', 'No enrolled voice yet');
  String get deleteProfile => t('အသံ ဖျက်မည်', 'Delete voice');
  String get cloneReferenceHint => t(
        '၅–၁၀ စက္ကန့်၊ တစ်ဦးတည်း ပြောထားသော 16-bit PCM WAV ရွေးပါ။',
        'Pick a clean 5–10 second, single-speaker 16-bit PCM WAV.',
      );

  // Recap page
  String get recapTitle => t('အော့ဖ်လိုင်း Recap', 'Offline Recap');
  String get recapSubtitle => t(
        'မြန်မာ စာတန်းထိုးမှ ရွေးချယ်ထားသော အပိုင်းများကို Nara အသံဖြင့် Recap အဖြစ် ထုတ်ပါ',
        'Turn selected SRT cues into a narrated offline recap.',
      );
  String get importVideo => t('ဗီဒီယို တင်မည်', 'Import video');
  String get importSrt => t('SRT တင်မည်', 'Import SRT');
  String get extractSubtitles =>
      t('ဗီဒီယိုမှ စာတန်းထိုး ယူမည်', 'Extract from video');
  String get extractRemaining =>
      t('ယနေ့ ကျန်ရှိ ဆွဲထုတ်ခွင့်', 'Extractions left today');
  String get transcribeAudio =>
      t('စကားသံမှ စာတန်းထိုး ထုတ်မည်', 'Transcribe audio (offline)');
  String get translateToBurmese =>
      t('မြန်မာလို ဘာသာပြန်မည်', 'Translate to Burmese');
  String get translatingCues =>
      t('ဘာသာပြန်နေသည်…', 'Translating…');
  String get downloadAsrModel =>
      t('ASR မော်ဒယ် ဒေါင်းလုပ် (၇၈ MB)', 'Download ASR model (78 MB)');
  String get asrModelNote => t(
        'မြန်မာ စကားသံမှ စာတန်းထိုးထုတ်သည့် ONNX မော်ဒယ် — ပထမအကြိမ် ၇၈ MB ဒေါင်းလုပ်ရပါမည်။',
        'Burmese speech-to-subtitle ONNX model — the first run downloads about 78 MB.',
      );
  String get asrTranscribing =>
      t('စကားသံမှ စာတန်းထိုး ထုတ်နေသည်…', 'Transcribing audio…');
  String get noSrt => t('SRT ဖိုင် တင်ထားခြင်း မရှိပါ', 'No SRT imported yet');
  String get recapTarget => t('Recap အရှည် (စက္ကန့်)', 'Recap length (seconds)');
  String get recapScript => t('Recap စာသား', 'Recap script');
  String get generateRecap => t('Recap ထုတ်မည်', 'Generate recap');
  String get recapGenerating => t('Recap ထုတ်နေသည်…', 'Generating recap…');
  String get recapDone => t('Recap အဆင်သင့်', 'Recap ready');
  String get recapAudioNote => t(
        'ရွေးထားသော အပိုင်းများကို MP4 ဗီဒီယို၊ စာတန်းထိုး၊ Nara အသံနှင့် Zero ONNX effect များဖြင့် ထုတ်ပါသည်။',
        'Render the selected segments to MP4 with burned subtitles, Nara narration and Zero ONNX effects.',
      );
  String get recapHowItWorks => t(
        'SRT မှ အပိုင်းများကို ရွေးပြီး ဗီဒီယိုကို ဖြတ်ကာ စာတန်းထိုး၊ အသံနှင့် effect များ ထည့်ပါသည်။ မူရင်းဗီဒီယိုကို မပြောင်းလဲပါ။',
        'Cuts the selected SRT segments, then burns subtitles, narration and effects into a new MP4. The source video is not modified.',
      );
  String get promptGallery => t('Prompt Gallery', 'Prompt Gallery');
  String get effectsMotion => t('Effects & Motion', 'Effects & Motion');
  String get styleOptions => t('စတိုင် ရွေးချယ်မှု', 'Style');
  String get subtitleFont => t('စာတန်းထိုး ဖောင့်', 'Subtitle font');
  String get subtitleStyle => t('စာတန်းထိုး စတိုင်', 'Subtitle style');
  String get subtitlePosition => t('အနေအထား', 'Position');
  String get subtitleAlign => t('ညီညာမှု', 'Alignment');
  String get subtitleSize => t('အရွယ်အစား', 'Size');
  String get subtitleMaxLines => t('အများဆုံး လိုင်း', 'Max lines');
  String get subtitleFormat => t('စာတန်းထိုး ဖိုင် အမျိုးအစား', 'Subtitle file format');
  String get formatSrt => 'SRT';
  String get formatAss => 'ASS';
  String get formatVtt => 'VTT';
  String get liveEditing => t('တိုက်ရိုက် တည်းဖြတ်မှု', 'Live editing');
  String get livePreview => t('တိုက်ရိုက် အစမ်းကြည့်', 'Live preview');
  String get subtitleEditor => t('စာတန်းထိုး တည်းဖြတ်မည်', 'Subtitle editor');
  String get subtitleAnimation =>
      t('စာတန်းထိုး လှုပ်ရှားမှု', 'Subtitle animation');
  String get animNone => t('မလှုပ်ရှား', 'None');
  String get animFade => 'Fade';
  String get animSlideUp => 'Slide up';
  String get animSlideLeft => 'Slide left';
  String get animPop => 'Pop';
  String get animBlurIn => 'Blur in';
  String get animBounce => 'Bounce';
  String get animRotate => 'Rotate';
  String get animZoomOut => 'Zoom out';
  String get animTypewriter => 'Typewriter';
  String get animWave => 'Wave';
  String get animKaraoke => 'Karaoke';
  String get tapToShowControls =>
      t('ထိန်းချုပ်မှု ပြရန် နှိပ်ပါ', 'Tap to show controls');
  String get processingScript => t('Processing script', 'Processing script');
  String get previewAutoFit => t('မူရင်း အချိုး အလိုအလျောက်', 'Auto-fit original ratio');
  String get edit => t('ပြင်မည်', 'Edit');
  String get layoutTarget => t('ရွှေ့မည့်အရာ', 'Move');
  String get layoutSubtitle => t('စာတန်းထိုး', 'Subtitle');
  String get layoutTitle => t('ခေါင်းစဉ်', 'Title');
  String get layoutWatermark => 'Watermark';
  String get touchHint => t(
        'ဗီဒီယိုပေါ်မှာ ဖိဆွဲပြီး ရွှေ့ပါ · နှစ်ချောင်းနဲ့ ချုံ့/ချဲ့ပါ',
        'Drag on the video to move · pinch to resize',
      );
  String get resetLayout => t('ပြန်လည်', 'Reset');
  String get cueEditor => t('စာတန်းထိုး တစ်ကြောင်းချင်း', 'Cue editor');
  String get translateModel => t('ဘာသာပြန် မော်ဒယ်', 'Translate model');
  String get motion => t('Motion', 'Motion');
  String get effects => t('Effects', 'Effects');
  String get motionIntensity => t('Motion ပြင်းအား', 'Motion intensity');
  String get motionDuration => t('Motion အချိန်', 'Motion duration');
  String get effectIntensity => t('Effect ပြင်းအား', 'Effect intensity');
  String get keyframes => t('Keyframes', 'Keyframes');
  String get startFrame => t('အစ', 'Start');
  String get endFrame => t('အဆုံး', 'End');
  String get scaleLabel => t('အရွယ်', 'Scale');
  String get positionX => t('ဘေး X', 'X');
  String get positionY => t('အပေါ်အောက် Y', 'Y');
  String get rotationLabel => t('လှည့်မှု', 'Rotation');
  String get subtitlesWriting =>
      t('စာတန်းထိုး ရေးသားမှု', 'Subtitles Writing');
  String get styleEditing => t('စတိုင် တည်းဖြတ်မှု', 'Style Editing');
  String get textTransitions => t('စာသား ကူးပြောင်းမှု', 'Text Transitions');
  String get saveEdits => t('သိမ်းမည်', 'Save');
  String get savedNotice => t('သိမ်းပြီးပါပြီ', 'Saved');
  String get more => t('ပိုမို', 'More');
  String get sourceOrientation =>
      t('မူရင်း orientation အတိုင်း', 'follows the source orientation');
  String get subtitleSample =>
      t('ဤနေရာတွင် စာတန်းထိုး ပေါ်ပါမည်', 'Subtitle preview appears here');
  List<String> get processingStages => isMyanmar
      ? <String>[
          'စာသား ဖတ်နေသည်',
          'Nara အသံ ထုတ်နေသည်',
          'ဗီဒီယို ဖြတ်နေသည်',
          'စာတန်းထိုး ထည့်နေသည်',
          'MP4 ပြုလုပ်နေသည်',
        ]
      : <String>[
          'Reading the script',
          'Synthesising Nara voice',
          'Cutting the video',
          'Burning subtitles',
          'Encoding the MP4',
        ];
  String get textColor => t('စာသား အရောင်', 'Text colour');
  String get backgroundColor => t('နောက်ခံ အရောင်', 'Background');
  String get backgroundOpacity => t('နောက်ခံ အလင်း/အမှောင်', 'Background opacity');
  String get positionBottom => t('အောက်ခြေ', 'Bottom');
  String get positionMiddle => t('အလယ်', 'Middle');
  String get positionTop => t('ထိပ်', 'Top');
  String get alignLeft => t('ဘယ်', 'Left');
  String get alignCenter => t('အလယ်', 'Center');
  String get alignRight => t('ညာ', 'Right');
  String get colourWhite => t('အဖြူ', 'White');
  String get colourYellow => t('အဝါ', 'Yellow');
  String get colourBlack => t('အမည်း', 'Black');
  String get colourPurple => t('ခရမ်း', 'Purple');
  String get colourTransparent => t('အကြည်', 'Transparent');
  String get outputSize => t('ထွက်ရှိ ဗီဒီယို အရွယ်', 'Output size');
  String get recapTitleLabel => t('ခေါင်းစဉ်', 'Title');
  String get watermarkLabel => t('Watermark', 'Watermark');
  String get watermarkLocked => t(
        'Watermark ပြင်ရန် payment approved ဖြစ်ရန် လိုအပ်ပါသည်။',
        'Watermark editing requires an approved payment.',
      );
  String get narrationLabel => t('Nara အသံ ထည့်မည်', 'Add Nara narration');
  String get renderRecap => t('Recap ဗီဒီယို ထုတ်မည်', 'Render recap video');
  String get minuteUnit => t('မိနစ်', 'min');
  String get image => t('Image', 'Image');
  String get streamCopyTitle => t('Stream Copy (အမြန်)', 'Stream Copy (fast)');
  String get streamCopyBody => t(
        'မူရင်း ဗီဒီယို/အသံကို ပြန်မချုံ့ဘဲ ဖြတ်ထုတ်သည်။ စာတန်းထိုး၊ ခေါင်းစဉ်၊ Watermark နဲ့ Nara အသံ မပါပါ။',
        'Cuts without re-encoding. No subtitles, title, watermark or narration.',
      );
  String get streamCopyRender => t('အမြန် ဖြတ်ထုတ်မည်', 'Cut without re-encoding');
  String get renderingRecap => t('Recap ဗီဒီယို ထုတ်နေသည်…', 'Rendering recap video…');
  String get cancelRender => t('ရပ်မည်', 'Stop');
  String get recapVideoReady => t('Recap ဗီဒီယို အဆင်သင့်', 'Recap video ready');
  String get watchVideo => t('ဖွင့်ကြည့်မည်', 'Watch');
  String get effectsSelected => t('ရွေးထားသော effect', 'Effects selected');
  String get promptHint => t('Prompt တစ်ခု ရွေးပါ', 'Choose a prompt');
  String get cuesSelected => t('ရွေးထားသော အပိုင်း', 'Selected cues');
  String get quotaTitle => t('အခမဲ့ အသုံးပြုခွင့်', 'Free usage');
  String get premiumUnlimited =>
      t('Payment approved · အကန့်အသတ်မရှိ', 'Payment approved · unlimited');
  String get quotaDesc => t(
        'TTS ၄ ကြိမ် · Voice Clone ၃ ကြိမ် · Recap ၁ ကြိမ်',
        'TTS 4 · Voice Clone 3 · Recap 1',
      );
  String get paymentTitle => t('ငွေပေးချေမှု', 'Payment');
  String get paymentPage => t('ငွေပေးချေမှု စာမျက်နှာ', 'Payment page');
  String get paymentPlans => t('အစီအစဉ်များ', 'Plans');
  String get currentPlan => t('လက်ရှိ အစီအစဉ်', 'Current plan');
  String get paymentAmount => t('ငွေပမာဏ', 'Amount');
  String get paymentToken => t('Payment token', 'Payment token');
  String get paymentBot => t('Telegram Bot ဖွင့်မည်', 'Open Telegram bot');
  String get copyUserId => t('USER_ID ကူးယူမည်', 'Copy USER_ID');
  String get userIdCopied => t('USER_ID ကူးယူပြီး', 'USER_ID copied');
  String get paymentPageHint => t(
        'Bot မှာ /pay USER_ID ပို့ပြီး အစီအစဉ်၊ ငွေလွှဲသူနာမည်၊ ပြေစာပုံနှင့် နောက်ဆုံး ဂဏန်း ၆ လုံး ပို့ပါ။ Admin က စစ်ဆေးပြီး Approve လုပ်ပါမည်။',
        'Send /pay USER_ID to the bot, choose a plan, then send the payer name, receipt photo and the last 6 digits. The admin checks and approves.',
      );
  String get paymentRequired =>
      t('ငွေပေးချေမှု လိုအပ်ပါသည်', 'Payment required');
  String get trialEnded => t(
        '၃ ရက် အခမဲ့ အသုံးပြုခွင့် ကုန်ဆုံးပါပြီ',
        'Your 3-day free trial has ended',
      );
  String get paymentNow => t('ငွေပေးချေမည်', 'Make payment');
  String get trialDays => t('ကျန် အခမဲ့ ရက်', 'Free trial days left');
  String get adminSetsAmount => t(
        'ငွေပမာဏကို Admin က သတ်မှတ်ပါမည်',
        'The admin sets the amount',
      );
  String get paymentAccountName => t('အကောင့်အမည်', 'Account name');
  String get paymentName => 'U Aung Myo Kyaw';
  String get paymentKpay => '09677740154';
  String get paymentNote =>
      t('မလွှဲခင် ဖုန်းကြိုဆက်ပါ', 'Call before transferring.');
  String get paymentHowTo => t(
        'Bot ကို /pay USER_ID ပို့ပြီး အစီအစဉ် ရွေးပါ။ ပြီးရင် ငွေလွှဲသူနာမည်၊ ပြေစာပုံနှင့် နောက်ဆုံး ဂဏန်း ၆ လုံး ပို့ပါ။',
        'Send /pay USER_ID to the bot, choose a plan, then send the payer name, receipt photo and last 6 digits.',
      );
  String get plan => t('အစီအစဉ်', 'Plan');
  String get expiry => t('သက်တမ်းကုန်', 'Expiry');
  String get daysLeft => t('ကျန်ရက်', 'Days left');
  String get payment => t('ငွေပေးချေမှု', 'Payment');
  String get docsShort => t('စာတမ်း', 'Docs');
}
