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
  String get appTagline => 'TTS · Motion · Movie · Recap';
  String get generator => t('အသံထွက်', 'TTS');
  String get settings => t('ဆက်တင်', 'Settings');
  String get settingsGroupPreferences => t('ရွေးချယ်မှုများ', 'Preferences');
  String get settingsGroupAi => t('AI နှင့် cloud', 'AI and cloud');
  String get settingsGroupApp => t('အက်ပ်', 'App');
  String get settingsGroupAbout => t('အကြောင်း', 'About');
  String get themeLabel => t('အပြင်အဆင်', 'Theme');
  String get themeSystem => t('စနစ်အတိုင်း', 'System');
  String get themeLight => t('အလင်း', 'Light');
  String get themeDark => t('အမှောင်', 'Dark');
  String get themeDesc => t(
    'စနစ်၊ အလင်း သို့မဟုတ် အမှောင် ရွေးပါ',
    'Follow the system, or force light or dark.',
  );
  String get cloudAiTitle =>
      t('Cloud AI (ဆာဗာ စီမံ)', 'Cloud AI (server-managed)');
  String get cloudAiBody => t(
    'AI သည် ဆာဗာပေါ်တွင် အလုပ်လုပ်ပြီး အကောင့် လိုအပ်သည်။',
    'AI runs on the server and needs an active account.',
  );
  String get geminiTitle =>
      t('Gemini API key (ရွေးချယ်နိုင်)', 'Gemini API key (optional)');
  String get geminiBody => t(
    'ကိုယ်ပိုင် Gemini key ဖြင့် AI ကို သုံးနိုင်သည်။ key ကို ဤစက်ပေါ်တွင်သာ သိမ်းသည်။',
    'Use your own Gemini key. The key is stored on this device.',
  );
  String get geminiSaved => t('သိမ်းပြီး', 'Saved');
  String get geminiSavedSnack => t(
    'Gemini API key ကို ဤစက်တွင် သိမ်းပြီးပါပြီ။',
    'Gemini API key saved on this device.',
  );
  String get saveKey => t('Key သိမ်းမည်', 'Save key');
  String get removeKey => t('Key ဖျက်မည်', 'Remove key');
  String get removeKeyBody => t(
    'ဤစက်ပေါ်ရှိ Gemini key ကို ဖျက်မည်လား?',
    'Remove the Gemini key stored on this device?',
  );
  String get showKey => t('Key ပြမည်', 'Show key');
  String get hideKey => t('Key ဖျောက်မည်', 'Hide key');
  String get updateTitle => t('Update', 'Update');
  String get updateCheck => t('Update စစ်ဆေးမည်', 'Check for updates');
  String get engineName => t('Nara မော်ဒယ် အင်ဂျင်', 'Nara Model Engine');
  String get appLicenseValue => 'Apache-2.0';
  String get creditsTitle => t('ခရက်ဒစ်များ', 'Credits');
  String get openLicences =>
      t('Open-source လိုင်စင်များ', 'Open-source licences');
  String get userIdLabel => t('အသုံးပြုသူ ID', 'User ID');
  String get signOutConfirm =>
      t('အကောင့်မှ ထွက်မည်လား?', 'Sign out of this account?');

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
  String get welcomeEyebrow =>
      t('အော့ဖ်လိုင်း · ကိုယ်ပိုင် · မြန်မာ', 'OFFLINE · PRIVATE · MYANMAR');
  String get welcomeTitle =>
      t('အသံထွက် · Motion\nRecap Studio', 'TTS · Motion\nRecap Studio');
  String get welcomeBody => t(
    'မြန်မာစာသားကို အသံထွက်ပါ၊ SRT မှ Recap ထုတ်ပါ၊ Motion နှင့် Movie editor ဖြင့် ပြင်ပါ။ '
        'မော်ဒယ်များကို တစ်ကြိမ် ဒေါင်းလုပ်ပြီးပါက အင်တာနက် မလိုပါ။',
    'Speak Myanmar text, build a narrated recap from SRT, and polish it in the Motion '
        'and Movie editors. Download the models once, then work without internet.',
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
  String get alreadyHaveCode => t(
    'Code ရှိပြီးသားလား။ မှတ်ပုံတင်ရန် နှိပ်ပါ',
    'Already have a code? Register here.',
  );
  String get featureOffline => t('အော့ဖ်လိုင်း', 'Offline');
  String get featureOfflineBody => t(
    'မော်ဒယ်ကို တစ်ကြိမ်ဒေါင်းလုပ်ပြီး အင်တာနက်မလိုဘဲ အသုံးပြုနိုင်သည်',
    'Download once, then speak without internet.',
  );
  String get featureVoices => t('အသံ ၄ မျိုး', '4 voices');
  String get featureVoicesBody => t(
    'အမျိုးသမီးနှင့် အမျိုးသား အသံ ၄ မျိုး ရွေးချယ်နိုင်သည်',
    'Choose from four female and male voices.',
  );
  String get featureExport => t('WAV / MP3', 'WAV / MP3');
  String get featureExportBody => t(
    'ဖတ်ပြချက်ကို WAV သို့မဟုတ် MP3 ဖိုင်အဖြစ် သိမ်းနိုင်သည်',
    'Save any reading as a WAV or MP3 file.',
  );
  String get featurePrivate => t('ကိုယ်ပိုင်', 'Private');
  String get featurePrivateBody => t(
    'စာသားများကို ဆာဗာသို့ မပို့ပါ။ စက်ပေါ်တွင်သာ အလုပ်လုပ်သည်',
    'Your text never leaves the device. Everything runs on-device.',
  );
  String get stepRegister => t('မှတ်ပုံတင်ပါ', 'Register');
  String get stepCode => t('Code ထည့်ပါ', 'Enter code');
  String get stepUse => t('အသုံးပြုပါ', 'Start using');

  // Register
  String get registerTitle => t('မှတ်ပုံတင်ခြင်း', 'Registration');
  String get registerSubtitle => t(
    'အက်ပ်အသုံးပြုရန် အီးမေးလ်ဖြင့် မှတ်ပုံတင်ပါ',
    'Register with your email to use the app.',
  );
  String get stepOneRegister =>
      t('၁။ အီးမေးလ် ဖြင့် မှတ်ပုံတင်ပါ', '1. Register with email');
  String get stepTwoCode =>
      t('၂။ Admin ပေးသော Code ထည့်ပါ', '2. Enter the admin code');
  String get emailLabel => t('အီးမေးလ် (Gmail)', 'Email (Gmail)');
  String get emailHint => 'example@gmail.com';
  String get emailNote => t(
    'အတု/ယာယီ အီးမေးလ် လက်မခံပါ။ လိပ်စာကို MX ဖြင့် စစ်ဆေးပါသည်။',
    'Fake or temporary emails are rejected. The address is checked via MX.',
  );
  String get registerButton => t('မှတ်ပုံတင်မည်', 'Register');
  String get codeTitle =>
      t('Admin ပေးသော Code ထည့်ပါ', 'Enter the code from the admin');
  String get codeLabel => t('Code 6 လုံး', '6-digit code');
  String get verifyButton => t('အတည်ပြုမည်', 'Verify');
  String get editEmail => t('အီးမေးလ် ပြန်ပြင်မည်', 'Edit email');
  String get awaitingAdmin => t(
    'Code 6 လုံးကို ရယူရန် Admin ကို ဆက်သွယ်ပါ',
    'Contact the admin to get your 6-digit code',
  );
  String get awaitingAdminBody => t(
    'မှတ်ပုံတင်မှု Bot သို့ ရောက်ရှိပါပြီ။ Admin က အတည်ပြုပြီးလျှင် Code ကို ပေးပို့ပါမည်။',
    'Your registration reached the bot. The admin will send you the code after approval.',
  );
  String get registeredEmail =>
      t('မှတ်ပုံတင်ထားသော အီးမေးလ်', 'Registered email');
  String get userId => 'USER_ID';
  String get userIdNote => t(
    'Admin ကို ဆက်သွယ်ရာတွင် ဤ User ID ကို ပြောပါ',
    'Give this User ID to the admin.',
  );

  // Settings
  String get settingsTitle => t('ဆက်တင်', 'Settings');
  String get settingsSubtitle => t(
    'အက်ပ် အတွေ့အကြုံကို သင့်လိုအပ်ချက်နှင့် ကိုက်ညီအောင် ချိန်ညှိပါ',
    'Tune the app to your needs.',
  );
  String get appearance => t('အသွင်အပြင်', 'Appearance');
  String get language => t('ဘာသာစကား', 'Language');
  String get languageDesc =>
      t('အက်ပ် ဘာသာစကားကို ရွေးပါ', 'Choose the app language.');
  String get myanmar => t('မြန်မာ', 'Myanmar');
  String get english => 'English';
  String get lightMode => t('အလင်းမုဒ်', 'Light mode');
  String get lightModeDesc => t(
    'အလင်းမုဒ် ဖွင့်/ပိတ် (ပိတ်ပါက မှောင်မုဒ်)',
    'Turn light mode on or off (off uses dark mode).',
  );
  String get storagePermission =>
      t('သိုလှောင်မှု ခွင့်ပြုချက်', 'Storage permission');
  String get storagePermissionDesc => t(
    'WAV/MP3 ဖိုင်များ သိမ်း/ဖတ်ရန် ခွင့်ပြုချက်',
    'Permission to save and read WAV/MP3 files.',
  );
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
  String get voiceStorageDesc =>
      t('အသံတစ်ခုလျှင် ၁၉၀ MB ခန့်', 'About 190 MB per voice.');
  String get manageVoices => t('အသံများ စီမံရန်', 'Manage voices');
  String get account => t('အကောင့်', 'Account');
  String get accountDesc => t(
    'မှတ်ပုံတင်ထားသော အီးမေးလ်နှင့် လိုင်စင်',
    'Registered email and license.',
  );
  String get accountTitle => t('အကောင့် အချက်အလက်', 'Account');
  String get noActiveAccount =>
      t('ဤစက်တွင် အကောင့် မရှိသေးပါ။', 'No active account on this device yet.');
  String get registerNow => t('အခု မှတ်ပုံတင်မည်', 'Register now');
  String get refresh => t('ပြန်စစ်မည်', 'Refresh');
  String get subscription => t('Subscription', 'Subscription');
  String get expiryEndingSoon =>
      t('သက်တမ်း ကုန်ဆုံးခါနီး', 'Expiry ending soon');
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
  String get docsSubtitle => t(
    'အသုံးပြုနည်းနှင့် နည်းပညာ အချက်အလက်',
    'How to use the app and how it works.',
  );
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
  String get faqInternetQ =>
      t('အင်တာနက် မလိုဘူးလား။', 'Does it need internet?');
  String get faqInternetA => t(
    'မလိုပါ။ အသံဖိုင် ဒေါင်းလုပ်ပြီးပါက အသံထွက်ခြင်းအားလုံး စက်ပေါ်တွင် အလုပ်လုပ်သည်။',
    'No. After a voice pack is downloaded, all speech runs on the device.',
  );
  String get faqSizeQ =>
      t('အသံဖိုင် ဘယ်လောက်ကြီးလဲ။', 'How big are voice packs?');
  String get faqSizeA => t(
    'အသံတစ်ခုလျှင် ၁၉၀ MB ခန့် ရှိသည်။ နေရာ မလုံလောက်ပါက အသုံးမလိုသော အသံကို ဖျက်နိုင်သည်။',
    'About 190 MB each. You can delete voices you no longer use.',
  );
  String get faqCodeQ =>
      t('Code မရရင် ဘယ်လိုလုပ်မလဲ။', 'What if I do not get a code?');
  String get faqCodeA => t(
    'မှတ်ပုံတင်ပြီးနောက် Admin ကို ဆက်သွယ်ပါ။ Admin က အတည်ပြုပြီးလျှင် Code 6 လုံး ပေးပါမည်။',
    'Contact the admin after registering. The admin approves the request and sends a 6-digit code.',
  );
  String get faqPhoneQ =>
      t('ဖုန်း ပြောင်းရင် ရပါသလား။', 'What if I change phones?');
  String get faqPhoneA => t(
    'လိုင်စင်သည် စက်တစ်ခုတည်းအတွက် ဖြစ်သည်။ ဖုန်းအသစ်တွင် မှတ်ပုံတင်ပြီး Code အသစ် ရယူပါ။',
    'The license is tied to one device. Register on the new phone and get a fresh code.',
  );

  // About
  String get aboutTitle => t('အကြောင်း', 'About');
  String get aboutSubtitle =>
      t('အက်ပ်နှင့် Admin အချက်အလက်', 'App and admin information.');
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
  String get contactOnTikTok =>
      t('TikTok တွင် ဆက်သွယ်ရန်', 'Contact on TikTok');
  String get builtWith => 'Nara Model Engine · Flutter · ONNX Runtime';
  String get aboutBody => t(
    'Zero Recap Offline App သည် မြန်မာ TTS၊ Motion/Movie editing နှင့် အော့ဖ်လိုင်း Recap အတွက် အက်ပ်ဖြစ်သည်။ '
        'Nara Model Engine ကို ဖုန်းပေါ်တွင် ONNX Runtime ဖြင့် တိုက်ရိုက် run သည်။',
    'Zero Recap Offline App combines Myanmar TTS, Motion/Movie editing and offline recaps. It runs the Nara Model Engine on-device with ONNX Runtime.',
  );
  String get adminBody => t(
    'မှတ်ပုံတင်ခြင်း၊ Code နှင့် အက်ပ် အသုံးပြုခွင့်ဆိုင်ရာ မေးခွန်းများအတွက် Admin ကို ဆက်သွယ်ပါ။',
    'Contact the admin for registration, codes and app access questions.',
  );

  // Generator
  String get generatorTitle => t('အသံထွက် စတူဒီယို', 'TTS Generator');
  String get generatorSubtitle => 'Nara Model Engine Offline';
  String get clearConfirmBody => t(
    'စာသား ၂၀၀ လုံးထက် ရှည်နေသည်။ ရှင်းလင်းမလား?',
    'This text is longer than 200 characters. Clear it?',
  );
  String charCount(int count) => t('စာလုံး $count', '$count chars');
  String get today => t('ယနေ့', 'Today');
  String get yesterday => t('မနေ့က', 'Yesterday');
  String get earlier => t('အစောပိုင်း', 'Earlier');
  String get advanced => t('အဆင့်မြင့်', 'Advanced');
  String get quotaRemainingLabel => t('ယနေ့ ကျန်', 'remaining today');
  String get quotaResetTomorrow => t('မနက်ဖန် ပြန်ပြည့်မည်', 'Resets tomorrow');
  String get statusReady => t('အသင့်', 'Ready');
  String get statusError => t('အမှား', 'Error');
  String get noVoiceSelected => t('အသံ မရွေးရသေး', 'No voice selected');
  String get srtLabel => 'SRT';
  String get voices => t('အသံများ', 'Voices');
  String get exportMenu => t('ထုတ်ယူမည်', 'Export');
  String get clearMenu => t('ရှင်းလင်းမည်', 'Clear');
  String get manageVoicesMenu => t('အသံများ စီမံမည်', 'Manage voices');
  String get engineSlow => t(
    'အသံစနစ် ဖွင့်ရန် အချိန်ကြာနေသည်။',
    'The engine is taking longer than usual to start.',
  );
  String get openingEngine => t('အသံစနစ် ဖွင့်နေသည်…', 'Starting the engine…');
  String get noVoiceTitle => t('အသံဖိုင် မရှိသေးပါ', 'No voice installed yet');
  String get noVoiceBody => t(
    'Nara Model Engine အသံတစ်ခုကို တစ်ကြိမ် ဒေါင်းလုပ်ပါ။ ပြီးပါက အင်တာနက် မလိုဘဲ '
        'အသံထွက်နိုင်ပါသည်။ အသံတစ်ခုလျှင် ၁၉၀ MB ခန့် ရှိပါသည်။',
    'Download a Nara Model Engine voice once. After that, speech works without internet. Each voice is about 190 MB.',
  );
  String get chooseVoice =>
      t('အသံ ရွေးချယ် ဒေါင်းလုပ်မည်', 'Choose and download a voice');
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
  String get exportMp3 =>
      t('MP3 (128 kbps) ဖိုင် သိမ်းမည်', 'Save MP3 (128 kbps)');
  String get exportBoth => t('ဒေါင်းလုဒ် (WAV + MP3)', 'Download (WAV + MP3)');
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
  String get recap => t('Recap', 'Recap');
  String get quota => t('အခမဲ့ အသုံးပြုခွင့်', 'Free usage');
  String get approvalRequired =>
      t('Admin အတည်ပြုချက် လိုအပ်ပါသည်', 'Admin approval required');
  String get approvalRequiredBody => t(
    'Admin က အတည်ပြုပြီး Code မပေးမချင်း အက်ပ်ကို အော့ဖ်လိုင်းတွင်ပါ အသုံးမပြုနိုင်ပါ။',
    'The app stays locked, even offline, until the admin approves your account and gives you a code.',
  );
  String get contactAdminForMore => t(
    'အသုံးပြုခွင့် တိုးရန် Admin ကို ဆက်သွယ်ပါ',
    'Contact the admin for more usage.',
  );
  String get quotaExhaustedTitle =>
      t('အခမဲ့ အသုံးပြုခွင့် ကုန်ပါပြီ', 'Free usage finished');
  String get quotaExhaustedBody => t(
    'ဤလုပ်ဆောင်ချက်အတွက် အခမဲ့ အသုံးပြုခွင့် ကုန်ဆုံးပါပြီ။ Admin ကို ဆက်သွယ်ပြီး အသုံးပြုခွင့် တိုးပါ။',
    'The free allowance for this feature is finished. Contact the admin to increase it.',
  );
  String quotaLine(String label, int used, int limit) =>
      '$label  $used / $limit';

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
      t('Nara ASR ဖြင့် စာတန်းထိုး ထုတ်မည်', 'Transcribe with Nara ASR (offline)');
  String get translateToBurmese =>
      t('မြန်မာလို ဘာသာပြန်မည်', 'Translate to Burmese');
  String get translatingCues => t('ဘာသာပြန်နေသည်…', 'Translating…');
  String get downloadAsrModel =>
      t('Nara ASR မော်ဒယ် ဒေါင်းလုပ် (၇၈ MB)', 'Download Nara ASR model (78 MB)');
  String get asrModelNote => t(
    'Nara ASR — မြန်မာ စကားသံမှ စာတန်းထိုး ထုတ်သည့် on-device ONNX မော်ဒယ်။ ပထမအကြိမ် ၇၈ MB ဒေါင်းလုပ်ရပါမည်။',
    'Nara ASR — on-device Burmese speech-to-text ONNX model. The first run downloads about 78 MB.',
  );
  String get asrTranscribing =>
      t('စကားသံမှ စာတန်းထိုး ထုတ်နေသည်…', 'Transcribing audio…');
  String get noSrt => t('SRT ဖိုင် တင်ထားခြင်း မရှိပါ', 'No SRT imported yet');
  String get recapTarget =>
      t('Recap အရှည် (စက္ကန့်)', 'Recap length (seconds)');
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
  String get subtitleFormat =>
      t('စာတန်းထိုး ဖိုင် အမျိုးအစား', 'Subtitle file format');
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
  String get previewAutoFit =>
      t('မူရင်း အချိုး အလိုအလျောက်', 'Auto-fit original ratio');
  String get edit => t('ပြင်မည်', 'Edit');
  String get layoutTarget => t('ရွှေ့မည့်အရာ', 'Move');
  String get layoutSubtitle => t('စာတန်းထိုး', 'Subtitle');
  String get layoutTitle => t('ခေါင်းစဉ်', 'Title');
  String get layoutWatermark => t('ရေစာ', 'Watermark');
  String get layoutLogo => t('လိုဂို', 'Logo');
  String get layoutTextCover => t('စာသား ဖုံး', 'Text cover');
  String get chooseEditingTarget =>
      t('ဘယ်အရာကို ပြင်မလဲ ရွေးပါ', 'Choose what to edit');
  String get editingLabel => t('တည်းဖြတ်နေသည်', 'Editing');
  String get liveViewTouch => t('တိုက်ရိုက် ထိတွေ့မှု', 'Live view touch');
  String get liveViewTouchBody => t(
    'ဖွင့်ထားရင် live view ကို ဆွဲ / ချဲ့ / လှည့် လုပ်နိုင်တယ်',
    'Turn on to drag, pinch and rotate the live view',
  );
  String get liveViewTouchHint =>
      t('ဆွဲ / ချဲ့ / လှည့်', 'Drag / pinch / rotate');
  String get add => t('ထည့်', 'Add');
  String get online => t('အွန်လိုင်း', 'Online');
  String get wiper => t('ကူးပြောင်းမှု', 'Wiper');
  String get translate => t('ဘာသာပြန်', 'Translate');
  String get videoCc => t('ဗီဒီယို CC', 'Video CC');
  String get copySrt => t('SRT ကူးယူ', 'Copy SRT');
  String get copySrtDone => t('SRT ကို ကူးယူပြီးပါပြီ', 'SRT copied');
  String get musicVolume => t('ဂီတ အသံအတိုးအကျယ်', 'Music volume');
  String get textColourLabel => t('စာတန်းထိုး အရောင်', 'Subtitle colour');
  String get titleColourLabel => t('ခေါင်းစဉ် အရောင်', 'Title colour');
  String get titleSizeLabel => t('ခေါင်းစဉ် အရွယ်', 'Title size');
  String get systemLabel => t('စနစ်', 'System');
  String get motionEditorTitle => t('Motion တည်းဖြတ်မှု', 'Motion editor');
  String get motionEditorSubtitle => t(
    'ခေါင်းစဉ် · စာတန်းထိုး · စာသား · လှုပ်ရှားမှု · Keyframes',
    'Title · Subtitles · Text · Animation · Keyframes',
  );
  String get movieEditingTitle => t('ရုပ်ရှင် တည်းဖြတ်မှု', 'Movie editing');
  String get movieEditingSubtitle => t(
    'အရွယ် · Resolution · Effects · In / Out',
    'Size · Resolution · Effects · In / Out',
  );
  String get recapEditorTitle => t('Recap တည်းဖြတ်မှု', 'Recap editor');
  String get recapEditorSubtitle => t(
    'SRT · ပုံ · အသံ · AI · Scene · အသံထွက်',
    'SRT · Image · Audio · AI · Scenes · Voice',
  );
  String get renderTitle => t('Render', 'Render');
  String get renderSubtitle =>
      t('Recap ဗီဒီယိုကို ထုတ်ယူမည်', 'Export the finished recap video');
  String get motionLibrary => t('Motion စာကြည့်တိုက်', 'Motion library');
  String motionCategoryCount(int count) =>
      t('အမျိုးအစား $count ခု', '$count categories');
  String get resetAllLayouts => t(
    'စာတန်းထိုး၊ ခေါင်းစဉ်၊ ရေစာ၊ လိုဂိုနှင့် စာသားဖုံး ပြန်လည်သတ်မှတ်ပြီး',
    'Reset subtitles, title, watermark, logo and text cover',
  );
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
  String get subtitlesWriting => t('စာတန်းထိုး ရေးသားမှု', 'Subtitles Writing');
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
  String get backgroundOpacity =>
      t('နောက်ခံ အလင်း/အမှောင်', 'Background opacity');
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
  String get colourGray => t('မီးခိုး', 'Gray');
  String get colourOrange => t('လိမ္မော်', 'Orange');
  String get colourRed => t('အနီ', 'Red');
  String get colourPink => t('ပန်းရောင်', 'Pink');
  String get colourIndigo => t('နီလာ', 'Indigo');
  String get colourBlue => t('အပြာ', 'Blue');
  String get colourTeal => t('စိမ်းပြာ', 'Teal');
  String get colourGreen => t('အစိမ်း', 'Green');
  String get colourBrown => t('အညို', 'Brown');
  String get colourCream => t('ခရင်မ်', 'Cream');
  String get colourTransparent => t('အကြည်', 'Transparent');
  String get outputSize => t('ထွက်ရှိ ဗီဒီယို အရွယ်', 'Output size');
  String get replace => t('လဲမည်', 'Replace');
  String get autoScriptTitle => t('၁။ Auto Script (AI)', '1. Auto script (AI)');
  String get autoScriptBody => t(
    'ရုပ်ရှင်ကို လေ့လာပြီး recap narration ရေးပါမည်။ Nara ASR transcript '
        'သို့မဟုတ် SRT ကို အခြေခံသည်။ Translate မလုပ်ခင် ဒါကို အရင်လုပ်ပါ။',
    'Studies the movie and writes the recap narration from the Nara ASR '
        'transcript or the SRT. Do this before Translate.',
  );
  String get scriptLocked => t(
    'Payment ချေပြီးသူများသာ အသုံးပြုနိုင်ပါသည် · Admin ကို ဆက်သွယ်ပါ။',
    'Available after payment · Contact the admin',
  );
  String get playbackSpeed => t('အမြန်နှုန်း', 'Speed');
  String get wiperBody => t(
    'Scene ကူးပြောင်းချိန် ဖျောက်ဖျက်မှု effect',
    'Cross-fades between scenes',
  );
  String get recapTime => t('Recap အချိန်', 'Recap time');
  String get openVoices => t('အသံများ ဖွင့်', 'Open voices');
  String get errorCopied => t('အမှားကို ကူးယူပြီး', 'Error copied');
  String get voiceRecordTitle => t('အသံ ဖမ်းမှု', 'Voice record');
  String get voiceRecordBody =>
      t('အသံတို တစ်ခု ဖမ်းပါ', 'Record a short voice clip');
  String get renderSystemTitle => t('Render စနစ်', 'Render system');
  String get imageToolsSubtitle => t(
    'ဘောင် · အနားသတ် · အရိပ် · အလင်းအမှောင်',
    'Frame · Border · Shadow · Opacity',
  );
  String get copyLabel => t('ကူးယူ', 'Copy');
  String get textToolsTitle => t('စာသား ကိရိယာများ', 'Text tools');
  String get textToolsSubtitle =>
      t('ခေါင်းစဉ် · စာတန်းထိုး · စာသားထည့်', 'Title · Subtitles · Add text');
  String get fontsLabel => t('ဖောင့်', 'Fonts');
  String get borderShadow => t('ဘောင် / အရိပ်', 'Border / shadow');
  String overlayOpacityLabel(String percent) =>
      t('အလင်းအမှောင် $percent', 'Opacity $percent');
  String get addTextOverlay => t('စာသား ထပ်ထည့်', 'Add text overlay');
  String get imageToolsTitle => t('ပုံ ကိရိယာများ', 'Image tools');
  String get uploadSheetTitle => t('တင်မှု', 'Upload');
  String get uploadMovie => t('ရုပ်ရှင်', 'Movie');
  String get uploadMovieBody => t('ဗီဒီယို တင်မည်', 'Import a video');
  String get uploadSrt => t('SRT', 'SRT');
  String get uploadSrtBody => t('စာတန်းထိုး တင်မည်', 'Import subtitles');
  String get uploadAudio => t('အသံ', 'Audio');
  String get uploadAudioBody => t('နောက်ခံ ဂီတ', 'Background music');
  String get uploadVoice => t('အသံထွက်', 'Voice');
  String get uploadVoiceBody => t('အသံ အသံဖမ်းမည်', 'Record a voice clip');
  String get uploadImage => t('ပုံ', 'Image');
  String get uploadImageBody => t('Overlay ပုံ', 'Overlay image');

  String get uploadSheetSubtitle => t(
    'ရုပ်ရှင် · SRT · အသံ · အသံထွက် · ပုံ',
    'Movie · SRT · Audio · Voice · Image',
  );
  String get effectsTitle => t('Effects', 'Effects');
  String get effectsPreviewNote => t(
    'အရောင် grade များ live ပြသည်။ particle နှင့် transition များကို render တွင်ထည့်သည်။',
    'Colour grades preview live; particles and transitions apply on render.',
  );
  String get languageLabel => t('ဘာသာစကား', 'Language');
  String get languageMyanmar => t('မြန်မာ', 'Burmese');
  String get languageEnglish => 'English';
  String get languageOther => t('အခြား', 'Other');
  String get languageUnknown => t('မသိ', 'Unknown');
  String get audioUploadTitle => t('အသံ တင်မှု', 'Audio upload');
  String get audioEmpty => t('နောက်ခံ ဂီတ မရှိသေး', 'No background music yet');
  String get imageUploadTitle =>
      t('ပုံ / လိုဂို တင်မှု', 'Image / logo upload');
  String get imageEmpty => t('ပုံ မရှိသေး', 'No image yet');
  String get addImage => t('ပုံ ထည့်', 'Add image');
  String get openImageEditor => t('ပုံ တည်းဖြတ်မှု', 'Open image editor');
  String get imageLocked => t(
    'ပုံ တည်းဖြတ်မှုကို payment ချေပြီးသူများသာ အသုံးပြုနိုင်သည်။ '
        'Admin ကို ဆက်သွယ်ပါ။',
    'The image editor is available after payment. Contact the admin.',
  );
  String get imageUnavailable =>
      t('ပုံ တည်းဖြတ်မှု မရနိုင်ပါ', 'Image editor unavailable');
  String get scenesTitle => t('Scene များ', 'Scenes');
  String get scenesEmptyBody => t(
    'Recap ထဲထည့်မည့် အပိုင်းများ ရွေးရန် scene များကို ရှာပါ။',
    'Detect scenes to choose which parts go into the recap.',
  );
  String scenesSummary(int scenes, int selected) => t(
    'Scene $scenes ခု · ရွေးထား $selected',
    '$scenes scenes · $selected selected',
  );
  String sceneTotal(String value) => t('စုစုပေါင်း $value', 'Total $value');
  String get detectScenes => t('Scene ရှာမည်', 'Detect scenes');
  String get detect => t('ရှာမည်', 'Detect');
  String get viewAllScenes => t('အားလုံးကြည့်', 'View all');
  String get selectAll => t('အားလုံးရွေး', 'Select all');
  String get clearSelection => t('ရွေးမှု ရှင်းမည်', 'Clear');
  String get sceneAutoTitle => t('Scene အလိုအလျောက်', 'Scene auto');
  String get sceneAutoBody => t(
    'Off ထားရင် ရုပ်ရှင်အပြည့်ကို ထည့်မည် (အချိန်ကန့်သတ်မရှိ)',
    'Off uses the full movie with no time limit',
  );
  String get sceneSensitivity =>
      t('Scene အာရုံခံနိုင်မှု', 'Scene sensitivity');
  String get maxScenes => t('Scene အများဆုံး', 'Max scenes');
  String get trimScene => t('ချိန်ညှိ', 'Trim');
  String get splitScene => t('ခွဲမည်', 'Split');
  String get sceneEditTitle => t('Scene ချိန်ညှိ', 'Edit scene range');
  String get sceneSplitTitle => t('Scene ခွဲမည်', 'Split scene');
  String get sceneSplitBody => t(
    'ရွေးထားတဲ့ အမှတ်မှာ ဒီ scene ကို နှစ်ပိုင်းခွဲပါမည်။',
    'This splits the scene in two at the chosen point.',
  );
  String durationValue(String value) => t('ကြာချိန် $value', 'Duration $value');
  String sceneTimeRange(String value) => t('လက်ရှိ $value', 'Current $value');
  String get genderAuto => t('အလိုအလျောက်', 'Auto');
  String get genderMale => t('ယောက်ျား', 'Male');
  String get genderFemale => t('မိန်းမ', 'Female');
  String genderMaleCount(int count) => t('$count ယောက်ျား', '$count male');
  String genderFemaleCount(int count) => t('$count မိန်းမ', '$count female');
  String get scriptStatusIdle => t('မစရသေး', 'Idle');
  String get scriptStatusWriting => t('ရေးနေသည်', 'Writing');
  String get scriptStatusReady => t('အသင့်', 'Ready');
  String get scriptStatusError => t('အမှား', 'Error');
  String get scriptGenerate => t('Auto Script ရေးမည်', 'Generate script');
  String get scriptRewrite => t('ပြန်ရေးမည်', 'Rewrite');
  String get scriptApply => t('Narration အနေနဲ့ သုံး', 'Use as narration');
  String get scriptExpand => t('ချဲ့ကြည့်', 'Expand');
  String get scriptPreviewLabel => t('Script အစမ်း', 'Script preview');
  String get scriptSheetTitle => t('Script တည်းဖြတ်မှု', 'Script editor');
  String stepCounter(int step, int total) =>
      t('အဆင့် $step / $total', 'Step $step of $total');

  String get remove => t('ဖျက်မည်', 'Remove');
  String get durationLabel => t('ကြာချိန်', 'Duration');
  String get sizeLabel => t('အရွယ်', 'Size');
  String get videoEmptyTitle => t('ဗီဒီယို မရှိသေး', 'No video yet');
  String get videoEmptyBody => t(
    'Recap လုပ်ရန် ရုပ်ရှင် သို့မဟုတ် ဗီဒီယိုတစ်ခု ရွေးပါ',
    'Pick a movie or clip to build the recap',
  );
  String get srtEmpty => t('SRT မရှိသေး', 'No SRT yet');
  String cueCount(int count) => t('စာကြောင်း $count', '$count cues');
  String get subtitlesTitle => t('စာတန်းထိုး', 'Subtitles');
  String get movieSizeTitle =>
      t('ရုပ်ရှင် အရွယ်နှင့် resolution', 'Movie size and resolution');
  String get aspectRatioLabel => t('အချိုး', 'Aspect ratio');
  String outputPixels(int width, int height) => '$width x $height';

  String get recapTitleLabel => t('ခေါင်းစဉ်', 'Title');
  String get watermarkLabel => t('Watermark', 'Watermark');
  String get watermarkLocked => t(
    'Watermark ပြင်ရန် payment approved ဖြစ်ရန် လိုအပ်ပါသည်။',
    'Watermark editing requires an approved payment.',
  );
  String get narrationLabel => t('Nara အသံ ထည့်မည်', 'Add Nara narration');
  String get renderRecap => t('Recap ဗီဒီယို ထုတ်မည်', 'Render recap video');
  String get minuteUnit => t('မိနစ်', 'min');
  String get streamCopyTitle => t('Stream Copy (အမြန်)', 'Stream Copy (fast)');
  String get streamCopyBody => t(
    'မူရင်း ဗီဒီယို/အသံကို ပြန်မချုံ့ဘဲ ဖြတ်ထုတ်သည်။ စာတန်းထိုး၊ ခေါင်းစဉ်၊ Watermark နဲ့ Nara အသံ မပါပါ။',
    'Cuts without re-encoding. No subtitles, title, watermark or narration.',
  );
  String get streamCopyRender =>
      t('အမြန် ဖြတ်ထုတ်မည်', 'Cut without re-encoding');
  String get renderingRecap =>
      t('Recap ဗီဒီယို ထုတ်နေသည်…', 'Rendering recap video…');
  String get cancelRender => t('ရပ်မည်', 'Stop');
  String get recapVideoReady =>
      t('Recap ဗီဒီယို အဆင်သင့်', 'Recap video ready');
  String get watchVideo => t('ဖွင့်ကြည့်မည်', 'Watch');
  String get effectsSelected => t('ရွေးထားသော effect', 'Effects selected');
  String get promptHint => t('Prompt တစ်ခု ရွေးပါ', 'Choose a prompt');
  String applyPrompt(String name) => t('$name ကို သုံးမလား?', 'Apply $name?');
  String get applyPromptBody => t(
    'လက်ရှိ ခေါင်းစဉ်၊ effect နှင့် စာတန်းထိုး စတိုင်ကို အစားထိုးပါမည်။',
    'This replaces your current title, effects and subtitle style.',
  );
  String get apply => t('သုံးမည်', 'Apply');
  String get promptSelected => t('ရွေးထားသည်', 'Selected');
  String get promptThumbnail => t('Prompt နမူနာ', 'Prompt thumbnail');

  String get cuesSelected => t('ရွေးထားသော အပိုင်း', 'Selected cues');
  String get quotaTitle => t('အခမဲ့ အသုံးပြုခွင့်', 'Free usage');
  String get premiumUnlimited =>
      t('Payment approved · အကန့်အသတ်မရှိ', 'Payment approved · unlimited');
  String get quotaDesc => t('TTS ၄ ကြိမ် · Recap ၁ ကြိမ်', 'TTS 4 · Recap 1');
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
  String get adminSetsAmount =>
      t('ငွေပမာဏကို Admin က သတ်မှတ်ပါမည်', 'The admin sets the amount');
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

  // Recap studio chrome
  String get saveDraft => t('မူကြမ်း သိမ်း', 'Save draft');
  String get exportAction => t('ထုတ်မည်', 'Export');
  String get undoAction => t('နောက်ပြန်', 'Undo');
  String get redoAction => t('ရှေ့သို့', 'Redo');
  String get draftSaved => t('မူကြမ်း သိမ်းပြီး', 'Draft saved');
  String get draftFailed => t('မူကြမ်း သိမ်းမရပါ', 'Could not save the draft');
  String get toolClip => t('Clip', 'Clip');
  String get toolText => t('စာသား', 'Text');
  String get toolSticker => t('Sticker', 'Sticker');
  String get toolMark => t('Mark', 'Mark');
  String get toolMusic => t('ဂီတ', 'Music');
  String get toolFrame => t('Frame', 'Frame');
  String get clipLabel => t('Clip', 'Clip');
  String get keepRange => t('ထိန်းထားမည်', 'Keep');
  String get chooseMusic => t('စက်ထဲမှ ဂီတ ရွေးမည်', 'Choose music from device');
  String get musicMixedHint => t(
    'ထုတ်ချိန်တွင် ဂီတကို ဗီဒီယိုအသံနှင့် ရောပါမည်။',
    'Music is mixed with the video sound when exporting.',
  );
  String get noStickerYet => t('Sticker မရှိသေးပါ', 'No sticker yet');
  String get outputFrameTitle =>
      t('ဗီဒီယို တစ်ခုလုံး၏ frame', 'Output frame for the whole video');
  String get addSticker => t('ပုံ ထည့်မည်', 'Add image');
  String get resetLayoutLabel => t('အပြင်အဆင် ပြန်ထား', 'Reset layout');
  // Render options
  String get renderAsrTitle => t('ASR on / off', 'ASR on / off');
  String get renderAsrBody => t(
    'စာတန်း မရှိမှ အသံမှ မြန်မာ စာတန်း အလိုအလျောက် ထုတ်မည်',
    'Build Myanmar subtitles from the audio when none exist',
  );
  String get asrWorkflowTitle => t('ASR Auto Workflow', 'ASR Auto Workflow');
  String get asrStepExtract => t(
    'အသံကို ခွဲထုတ်မည် (ffmpeg / stream cutting)',
    'Extract audio (ffmpeg / stream cutting)',
  );
  String get asrStepRun => t('ASR running…', 'ASR running…');
  String get asrStepDone => t('မြန်မာ စာတန်း OK', 'Myanmar subtitles OK');
  String get speakerTitle => t('Speaker on / off', 'Speaker on / off');
  String get speakerBody =>
      t('Nara အသံဖြင့် ဖတ်မည်', 'Narrate with a Nara voice');
  String get speakerModelList =>
      t('Model list — အသံ ရွေးပါ', 'Model list — choose a voice');
  String get speakerNoModel =>
      t('အသံ pack မရှိသေးပါ', 'No voice pack installed');
  String get autoSceneMin => t('အနည်းဆုံး အရှည်', 'Minimum length');
  String get sceneModelsTitle => t('Auto Scene AI models', 'Auto Scene AI models');
  String get sceneModelsBody => t(
    'TransNetV2 31 MB · MobileNetV3 2.7 MB · Silero VAD 0.6 MB — offline scene analysis',
    'TransNetV2 31 MB · MobileNetV3 2.7 MB · Silero VAD 0.6 MB — offline scene analysis',
  );
  String get downloadSceneModels =>
      t('ဒေါင်းလုပ် (34 MB)', 'Download (34 MB)');
  String get sceneModelsReadyLabel =>
      t('Auto Scene models ရပါပြီ', 'Auto Scene models ready');
  String get continuityNote => t(
    'Story continuity protection ဖွင့်ထား — အရေးကြီး setup scene များကို မဖျက်ပါ',
    'Story continuity protection is on — setup scenes are kept',
  );
  String autoSceneTarget(int movieMin, int min, int max) => t(
    'ရုပ်ရှင် $movieMin မိနစ် → Recap target $min–$max မိနစ်',
    'Movie $movieMin min → recap target $min–$max min',
  );
  // Live progress monitor
  String get soundOn => t('အသံ ဖွင့်', 'Sound on');
  String get soundOff => t('အသံ ပိတ်', 'Muted');
  String get monitorTitle =>
      t('တိုက်ရိုက် တိုးတက်မှု စောင့်ကြည့်', 'REAL-TIME MONITOR');
  String get monitorCpu => 'CPU';
  String get monitorRam => 'RAM';
  String get monitorSpeed => 'SPEED';
  String get monitorWaiting =>
      t('ပြင်ဆင်နေသည်…', 'Preparing…');
  String get toolsHint => t(
    'ကိရိယာကို ရွေးပြီး အောက်တွင် ပြင်ပါ',
    'Pick a tool, then edit below',
  );
}
