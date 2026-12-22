/// Offline Recap state: local video + SRT -> MP4 recap with burned subtitles,
/// Nara narration and the Zero ONNX prompt/effect presets.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'package:nara_tts/app/version.dart';
import 'package:nara_tts/core/platform/nara_method_channel.dart';
import 'package:nara_tts/core/platform/platform_bridge.dart';
import 'package:nara_tts/core/quota/quota_service.dart';
import 'package:nara_tts/core/utils/srt_parser.dart';
import 'package:nara_tts/core/utils/subtitle_codec.dart';
import 'package:nara_tts/features/auth/providers/activation_controller.dart';
import 'package:nara_tts/features/recap/models/recap_catalog.dart';
import 'package:nara_tts/features/recap/models/recap_scene.dart';
import 'package:nara_tts/features/recap/services/asr_service.dart';
import 'package:nara_tts/features/recap/services/recap_script_service.dart';
import 'package:nara_tts/features/recap/services/scene_selection_service.dart';
import 'package:nara_tts/features/recap/services/translation_service.dart';
import 'package:nara_tts/features/tts/providers/tts_provider.dart';
import 'package:nara_tts/features/tts/services/nara_frontend.dart';
import 'package:nara_tts/shared/models/voices.dart';

class RecapController extends ChangeNotifier {
  RecapController({
    required this.studio,
    required this.quota,
    required this.activation,
    NaraEngine? engine,
    PlatformBridge? bridge,
  }) : engine = engine ?? NaraEngine(),
       _bridge = bridge ?? const PlatformBridge();

  final StudioController studio;
  final QuotaService quota;
  final ActivationController activation;
  final NaraEngine engine;
  final PlatformBridge _bridge;
  StreamSubscription<EngineEvent>? _subscription;

  /// The Image Editor supplies its overlay maps here, so preview and export
  /// share one data model.
  List<Map<String, Object?>> Function()? overlayProvider;

  bool loading = true;
  bool busy = false;
  bool pickingVideo = false;
  String? error;
  String? notice;

  String? videoName;
  int videoSize = 0;
  String? videoUri;
  String? videoPath;
  int videoDurationMs = 0;
  int videoWidth = 0;
  int videoHeight = 0;
  bool videoHasAudio = true;
  String? srtName;
  List<SrtCue> cues = const <SrtCue>[];
  List<SrtCue> selectedCues = const <SrtCue>[];
  List<RecapScene> scenes = const <RecapScene>[];
  bool detectingScenes = false;

  /// True once the user edits the scene list; auto mode then keeps their pick.
  bool scenesCustomized = false;

  /// Auto Scene target window (seconds) for the current movie length.
  /// 10-20 min -> 1-2 min, 20-40 -> 2-3, 40-60 -> 3-5, 60-90 -> 4-7,
  /// 90-120 -> 5-10. Shorter movies keep a 1-2 min recap.
  (int, int) get autoTargetSeconds {
    final int minutes = (videoDurationMs / 60000).round();
    if (minutes < 20) return (60, 120);
    if (minutes < 40) return (120, 180);
    if (minutes < 60) return (180, 300);
    if (minutes < 90) return (240, 420);
    if (minutes <= 120) return (300, 600);
    return (300, 600);
  }

  /// Midpoint of [autoTargetSeconds], used when a movie is imported.
  int get recommendedTargetSeconds {
    final (int, int) range = autoTargetSeconds;
    return ((range.$1 + range.$2) / 2).round();
  }
  double sceneThreshold = 0.32;
  int sceneMax = 24;
  int currentPositionMs = 0;
  int? currentCueIndex;
  String script = '';
  double targetSeconds = 120;

  /// When false the recap uses the whole movie instead of sampling scenes.
  bool autoScene = true;

  List<RecapPrompt> prompts = const <RecapPrompt>[];
  List<RecapEffect> effects = const <RecapEffect>[];
  String? selectedPromptId;
  bool _initStarted = false;
  Set<String> selectedEffectIds = <String>{};
  String selectedMotionId = 'none';
  List<MotionKeyframe> motionKeyframes = const <MotionKeyframe>[];
  int motionDurationMs = 2000;
  double motionIntensity = 0.7;
  double effectIntensity = 0.7;
  bool motionCustom = false;
  String fontId = 'sans';
  String resolutionId = '1080p';
  String title = '';
  String watermark = 'Zero Recap';
  bool narrationEnabled = true;
  bool muteOriginal = false;
  String subtitlePosition = 'bottom';
  String subtitleAlign = 'center';
  double subtitleSize = 0.052;
  int subtitleMaxLines = 2;
  double backgroundOpacity = 0.55;
  int textColor = 0xFFFFFFFF;
  /// Title has its own colour and size; subtitles no longer change it.
  int titleColor = 0xFFFFFFFF;
  double titleSize = 0.045;
  int backgroundColor = 0xFF000000;
  int outlineColor = 0xFF000000;
  SubtitleFormat subtitleFormat = SubtitleFormat.srt;
  String subtitleAnimation = 'fade';

  /// Normalised centre positions for the touch layout. `-1` keeps the
  /// position/alignment dropdown behaviour.
  double subtitleX = -1;
  double subtitleY = -1;
  double subtitleScale = 1;
  double titleX = -1;
  double titleY = -1;
  double titleScale = 1;
  double watermarkX = -1;
  double watermarkY = -1;
  double watermarkScale = 1;
  String layoutTarget = 'subtitle';

  double renderProgress = 0;
  String renderStage = '';
  bool translating = false;

  /// Lossless cut: copy encoded samples instead of re-encoding.
  bool streamCopy = false;

  /// Set when the device cannot mux the copy, so the switch stops retrying.
  bool streamCopyFailed = false;
  bool autoRunning = false;
  String autoStage = '';
  String? originalSrtPath;
  String? audioPath;
  String? audioName;
  int audioSize = 0;
  double musicVolume = 0.35;
  String translateModel = 'deepseek-ai/DeepSeek-V4.1-Flash-1017';
  String translateEngine = 'auto';
  String asrEngine = 'nara';

  /// `offline` = Tiny + NMT, `online` = Groq + ModelScope.
  String systemMode = 'offline';
  String geminiKey = '';

  /// AI-written recap script (movie study -> Burmese narration).
  RecapScript? recapScript;
  bool scriptGenerating = false;
  String scriptStage = '';
  String? scriptError;
  final RecapScriptService _scriptService = RecapScriptService();
  final SceneSelectionService _sceneSelection = SceneSelectionService();

  /// Scene start times chosen by the AI selection prompt (null = local rules).
  Set<int>? aiSceneStarts;

  /// Auto Scene model availability and download progress.
  bool sceneTransnetReady = false;
  bool sceneMobilenetReady = false;
  bool sceneVadReady = false;
  bool sceneModelsDownloading = false;
  double sceneModelsProgress = 0;
  String sceneModelsStage = '';

  bool get sceneModelsReady =>
      sceneTransnetReady && sceneMobilenetReady && sceneVadReady;
  final TranslationService _translation = TranslationService();
  final AsrService _asr = AsrService();
  /// Nara ASR (offline Burmese speech-to-text) model is installed.
  bool naraAsrReady = false;
  bool translateReady = false;
  bool translateDownloading = false;
  double translateProgress = 0;
  String translateStage = '';
  Timer? _asrTicker;
  bool asrDownloading = false;
  double asrProgress = 0;
  String asrStage = '';

  /// Render option: run the Nara ASR auto workflow before rendering.
  bool renderAsr = false;

  /// True while the render-time ASR workflow is the active stage.
  bool asrInRender = false;
  RecapRenderResult? output;
  String? srtPath;
  String? jobPath;
  String? renderLogPath;

  int get selectedCount => selectedCues.length;

  SrtCue? get currentCue {
    if (currentCueIndex != null && currentCueIndex! < cues.length) {
      return cues[currentCueIndex!];
    }
    return cues.isNotEmpty ? cues.first : null;
  }

  int get currentCueSelectedIndex {
    if (currentCueIndex != null && currentCueIndex! < cues.length) {
      return currentCueIndex!;
    }
    return cues.isEmpty ? -1 : 0;
  }

  /// Called by the live player. Only notifies when the active cue changes.
  /// The active cue is looked up in the full uploaded SRT/TXT list so the live
  /// view follows the movie's own subtitle timings.
  void setCurrentPosition(int ms) {
    currentPositionMs = ms;
    int? active;
    for (var i = 0; i < cues.length; i++) {
      final SrtCue cue = cues[i];
      if (ms >= cue.startMs && ms <= cue.endMs) {
        active = i;
        break;
      }
    }
    if (active != currentCueIndex) {
      currentCueIndex = active;
      notifyListeners();
    }
  }

  RecapPrompt? get selectedPrompt {
    for (final RecapPrompt prompt in prompts) {
      if (prompt.id == selectedPromptId) return prompt;
    }
    return null;
  }

  RecapFontOption get font {
    for (final RecapFontOption item in recapFonts) {
      if (item.id == fontId) return item;
    }
    return recapFonts.first;
  }

  RecapResolution get resolution {
    for (final RecapResolution item in recapResolutions) {
      if (item.id == resolutionId) return item;
    }
    return recapResolutions.last;
  }

  /// The selected preset with the source orientation applied.
  RecapResolution get effectiveResolution =>
      resolution.resolve(videoWidth, videoHeight);

  List<RecapEffect> get availableEffects => effects
      .where((RecapEffect e) => e.available && e.id != 'layer_explode')
      .toList(growable: false);

  int get selectedSeconds {
    final int ms = selectedCues.fold<int>(
      0,
      (int sum, SrtCue cue) => sum + (cue.endMs - cue.startMs).clamp(0, 600000),
    );
    return (ms / 1000).round();
  }

  Future<void> init() async {
    if (_initStarted) return;
    _initStarted = true;
    try {
      prompts = await RecapCatalog.prompts();
      effects = await RecapCatalog.effects();
      final bool promptKnown = prompts.any(
        (RecapPrompt prompt) => prompt.id == selectedPromptId,
      );
      if (prompts.isNotEmpty && !promptKnown) {
        selectPrompt(prompts.first.id);
      }
      final AsrStatus asr = await engine.asrStatus();
      naraAsrReady = asr.ready;
      final Map<String, bool> sceneModels = await engine.sceneModelsStatus();
      sceneTransnetReady = sceneModels['transnet'] ?? false;
      sceneMobilenetReady = sceneModels['mobilenet'] ?? false;
      sceneVadReady = sceneModels['vad'] ?? false;
      final AsrStatus offline = await engine.translateStatus();
      translateReady = offline.ready;
      _subscription ??= engine.events.listen(_onEvent);
    } on Object catch (exception) {
      error = 'Recap catalog ဖတ်၍ မရပါ - $exception';
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  void _onEvent(EngineEvent event) {
    if (event.type == 'recapProgress') {
      final int percent = (event.index ?? 0).clamp(0, 100);
      renderProgress = percent / 100;
      renderStage = event.message ?? '';
      notifyListeners();
    } else if (event.type == 'asrDownload') {
      asrDownloading = true;
      final int total = event.bytesTotal ?? 0;
      final int done = event.done ?? 0;
      asrProgress = total > 0 ? (done / total).clamp(0.0, 1.0) : 0;
      asrStage = event.file ?? '';
      notifyListeners();
    } else if (event.type == 'sceneModelDownload') {
      sceneModelsDownloading = true;
      final int done = event.done ?? 0;
      final int total = event.total ?? 0;
      sceneModelsProgress = total > 0 ? (done / total).clamp(0.0, 1.0) : 0;
      sceneModelsStage = event.file ?? '';
      notifyListeners();
    } else if (event.type == 'asrProgress') {
      final int percent = (event.index ?? 0).clamp(0, 100);
      asrProgress = percent / 100;
      asrStage = event.message ?? '';
      notifyListeners();
    } else if (event.type == 'translateDownload') {
      translateDownloading = true;
      final int total = event.bytesTotal ?? 0;
      final int done = event.done ?? 0;
      translateProgress = total > 0 ? (done / total).clamp(0.0, 1.0) : 0;
      notifyListeners();
    }
  }

  Future<void> pickAudioFile() async {
    final PickedVideoFile? file = await _bridge.pickAudioFile();
    if (file == null) return;
    audioPath = file.path ?? file.uri;
    audioName = file.name;
    audioSize = file.size;
    notifyListeners();
  }

  Future<void> pickVideo() async {
    if (pickingVideo) return;
    pickingVideo = true;
    notifyListeners();
    final PickedVideoFile? file = await _bridge.pickVideoFile();
    if (file == null) {
      pickingVideo = false;
      notifyListeners();
      return;
    }
    videoName = file.name;
    videoSize = file.size;
    videoPath = file.path;
    videoUri = file.path != null ? Uri.file(file.path!).toString() : file.uri;
    error = null;
    notifyListeners();
    final String? uri = videoUri;
    if (uri != null) {
      try {
        final VideoInfo info = await engine.videoInfo(uri);
        videoDurationMs = info.durationMs;
        videoWidth = info.width;
        videoHeight = info.height;
        videoHasAudio = info.hasAudio;
        scenes = const <RecapScene>[];
        scenesCustomized = false;
        targetSeconds = recommendedTargetSeconds.toDouble();
        if (cues.isNotEmpty) _selectCues();
        notifyListeners();
      } on Object {
        // Metadata is optional; rendering still works from the SRT times.
      }
    }
    pickingVideo = false;
    notifyListeners();
  }

  Future<void> importSrt() async {
    final PickedTextFile? file = await _bridge.pickTextFile();
    if (file == null) return;
    final List<SrtCue> parsed = parseSubtitleFile(file.content);
    if (parsed.isEmpty) {
      error = 'SRT/TXT ဖိုင်ထဲမှာ စာတန်းထိုး မတွေ့ပါ။';
      notifyListeners();
      return;
    }
    final bool hasTiming = file.content.contains('-->');
    srtName = file.name;
    cues = parsed;
    currentPositionMs = 0;
    currentCueIndex = null;
    error = null;
    _selectCues();
    notice = hasTiming
        ? '${parsed.length} cues loaded'
        : 'Plain text: ${parsed.length} lines timed at 3s each';
    notifyListeners();
  }

  /// Pull the video's embedded subtitle track instead of importing an SRT.
  Future<void> extractEmbedded() async {
    final String? uri = videoUri;
    if (uri == null) {
      error = 'ဗီဒီယို ဖိုင် အရင်ရွေးပါ။';
      notifyListeners();
      return;
    }
    if (busy) return;
    if (activation.paymentStatus != 'approved') {
      error = 'ဤစနစ်ကို payment approved ဖြစ်သူများသာ အသုံးပြုနိုင်ပါသည်။ Admin ကို ဆက်သွယ်ပါ။';
      notifyListeners();
      return;
    }
    final QuotaResult allowed = await quota.consume(
      QuotaFeature.subtitleExtract,
    );
    if (!allowed.allowed) {
      error = 'ယနေ့ စာတန်းထိုး ဆွဲထုတ်ခွင့် ၅ ကြိမ် ပြည့်ပါပြီ။ မနက်ဖန် ပြန်ကြိုးစားပါ။';
      notifyListeners();
      return;
    }
    busy = true;
    error = null;
    notice = null;
    notifyListeners();
    try {
      final List<EmbeddedSubtitle> found = await engine.extractSubtitles(uri);
      if (found.isEmpty) {
        await quota.refund(QuotaFeature.subtitleExtract);
        error = 'ဗီဒီယိုထဲမှာ စာတန်းထိုး မတွေ့ပါ။ SRT ဖိုင်ဖြင့် ထည့်ပါ။';
        return;
      }
      cues = found
          .asMap()
          .entries
          .map(
            (MapEntry<int, EmbeddedSubtitle> entry) => SrtCue(
              index: entry.key + 1,
              startMs: entry.value.startMs,
              endMs: entry.value.endMs,
              text: entry.value.text,
              gender: entry.value.gender,
            ),
          )
          .toList(growable: false);
      srtName = 'Embedded subtitles';
      _selectCues();
      notice = '${cues.length} cues found in the video';
    } on Object catch (exception) {
      await quota.refund(QuotaFeature.subtitleExtract);
      error = 'စာတန်းထိုး ယူ၍ မရပါ - $exception';
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> translateCues() async {
    final String? license = activation.license;
    final String email = activation.email;
    if (license == null || license.isEmpty || email.isEmpty) {
      error = 'ဘာသာပြန်ရန် အကောင့် လိုင်စင် လိုအပ်ပါသည်။';
      notifyListeners();
      return;
    }
    if (!activation.isPaymentApproved && !activation.isAdmin) {
      error = 'Translate ကို payment ချေပြီးသူများသာ အသုံးပြုနိုင်ပါသည်။ Admin ကို ဆက်သွယ်ပါ။';
      notifyListeners();
      return;
    }
    if (cues.isEmpty) {
      error = 'ဘာသာပြန်ရန် စာတန်းထိုး အရင်တင်ပါ။';
      notifyListeners();
      return;
    }
    final RegExp myanmar = RegExp(r'[\u1000-\u109F]');
    final int already = cues
        .where((SrtCue cue) => myanmar.hasMatch(cue.text))
        .length;
    if (already >= (cues.length * 0.6).ceil()) {
      notice = 'စာသားတွေ မြန်မာဘာသာ ဖြစ်နေပြီ — ဘာသာပြန် မလိုပါ။';
      notifyListeners();
      return;
    }
    if (translating || busy) return;
    if (translateEngine == 'gemini' && geminiKey.isEmpty) {
      error = 'Gemini အတွက် Settings မှာ API key ထည့်ပါ။';
      notifyListeners();
      return;
    }
    if (translateEngine == 'offline' && !translateReady) {
      error = 'Offline NMT မော်ဒယ် မရှိသေးပါ — Download နှိပ်ပါ။';
      notifyListeners();
      return;
    }
    translating = true;
    error = null;
    notice = null;
    translateProgress = 0;
    translateStage = 'ဘာသာပြန်နေပါသည်...';
    notifyListeners();
    try {
      final List<String> translated = <String>[];
      const int batchSize = 20;
      for (int start = 0; start < cues.length; start += batchSize) {
        final int end = (start + batchSize).clamp(0, cues.length);
        final List<SrtCue> batch = cues.sublist(start, end);
        final List<String> part = await _translation.translate(
          email: email,
          license: license,
          texts: batch.map((SrtCue cue) => cue.text).toList(growable: false),
          model: translateModel,
          engine: translateEngine,
          geminiKey: geminiKey,
        );
        if (part.length != batch.length) {
          throw StateError('ဘာသာပြန် တုံ့ပြန်မှု မမှန်ပါ။');
        }
        translated.addAll(part);
        translateProgress = end / cues.length;
        translateStage = 'ဘာသာပြန်နေပါသည်...';
        notice = 'ဘာသာပြန် $end / ${cues.length}';
        notifyListeners();
      }
      translateProgress = 1;
      translateStage = 'ဘာသာပြန်ပြီးပါပြီ (100%)';
      cues = cues
          .asMap()
          .entries
          .map(
            (MapEntry<int, SrtCue> entry) => SrtCue(
              index: entry.key + 1,
              startMs: entry.value.startMs,
              endMs: entry.value.endMs,
              text: translated[entry.key],
              gender: entry.value.gender,
            ),
          )
          .toList(growable: false);
      _selectCues();
      notice = 'စာတန်းထိုးများကို မြန်မာလို ဘာသာပြန်ပြီးပါပြီ';
    } on Object catch (exception) {
      error = 'ဘာသာပြန်၍ မရပါ - $exception';
    } finally {
      translating = false;
      notifyListeners();
    }
  }

  Future<void> downloadTranslateModels() async {
    if (translateDownloading) return;
    translateDownloading = true;
    translateProgress = 0;
    error = null;
    notifyListeners();
    try {
      final AsrStatus status = await engine.downloadTranslateModels();
      translateReady = status.ready;
      if (!translateReady) {
        error = 'Offline NMT မော်ဒယ် ဒေါင်းလုပ် မအောင်မြင်ပါ။';
      } else {
        notice = 'Offline NMT အဆင်သင့် — English → Myanmar';
      }
    } on Object catch (exception) {
      error = 'Offline NMT ဒေါင်းလုပ် မရပါ - $exception';
    } finally {
      translateDownloading = false;
      notifyListeners();
    }
  }

  /// Study the cues and write a Burmese recap script with the worker.
  Future<void> generateRecapScript() async {
    final String? email = activation.email;
    final String? license = activation.license;
    if (email == null || email.isEmpty || license == null || license.isEmpty) {
      error = 'Recap script ရေးရန် အကောင့် လိုင်စင် လိုအပ်ပါသည်။';
      notifyListeners();
      return;
    }
    if (!activation.isPaymentApproved && !activation.isAdmin) {
      error = 'Auto Script ကို payment ချေပြီးသူများသာ အသုံးပြုနိုင်ပါသည်။ Admin ကို ဆက်သွယ်ပါ။';
      notifyListeners();
      return;
    }
    if (cues.isEmpty) {
      error = 'Recap script ရေးရန် စာတန်းထိုး အရင်တင်ပါ။';
      notifyListeners();
      return;
    }
    if (scriptGenerating || busy) return;
    scriptGenerating = true;
    scriptError = null;
    error = null;
    notice = null;
    scriptStage = 'Studying the story';
    notifyListeners();
    try {
      final RecapScript script = await _scriptService.generate(
        email: email,
        license: license,
        targetSeconds: targetSeconds.round(),
        cues: cues
            .map(
              (SrtCue cue) => RecapCueInput(
                startMs: cue.startMs,
                endMs: cue.endMs,
                text: cue.text,
              ),
            )
            .toList(growable: false),
      );
      recapScript = script;
      scriptStage = '';
      notice =
          'Recap script: ${script.scenes.length} scenes (${script.engine})';
    } on Object catch (exception) {
      scriptError = '$exception';
    } finally {
      scriptGenerating = false;
      notifyListeners();
    }
  }

  /// Replace the cues with the recap scenes so narration and subtitles use it.
  void applyRecapScript() {
    final RecapScript? script = recapScript;
    if (script == null || script.scenes.isEmpty) return;
    cues = script.scenes
        .asMap()
        .entries
        .map(
          (entry) => SrtCue(
            index: entry.key + 1,
            startMs: entry.value.startMs,
            endMs: entry.value.endMs,
            text: entry.value.narration,
          ),
        )
        .toList(growable: false);
    _selectCues();
    srtName = 'Recap script';
    notice = 'Recap script applied — ${cues.length} scenes';
    notifyListeners();
  }

  /// Drops the background track.
  void removeAudio() {
    audioPath = null;
    audioName = null;
    audioSize = 0;
    notifyListeners();
  }

  /// Drops the imported video so the editor returns to its empty state.
  void removeVideo() {
    videoPath = null;
    videoUri = null;
    videoName = null;
    videoSize = 0;
    videoDurationMs = 0;
    videoWidth = 0;
    videoHeight = 0;
    notifyListeners();
  }

  void clearRecapScript() {
    recapScript = null;
    scriptError = null;
    scriptStage = '';
    notifyListeners();
  }

  Future<void> transcribeAudio() async {
    final String? uri = videoUri;
    if (uri == null) {
      error = 'ဗီဒီယို ဖိုင် အရင်ရွေးပါ။';
      notifyListeners();
      return;
    }
    if (busy) return;
    if (activation.paymentStatus != 'approved') {
      error = 'ဤစနစ်ကို payment approved ဖြစ်သူများသာ အသုံးပြုနိုင်ပါသည်။ Admin ကို ဆက်သွယ်ပါ။';
      notifyListeners();
      return;
    }
    final QuotaResult allowed = await quota.consume(
      QuotaFeature.subtitleExtract,
    );
    if (!allowed.allowed) {
      error = 'ယနေ့ စာတန်းထိုး ဆွဲထုတ်ခွင့် ၅ ကြိမ် ပြည့်ပါပြီ။ မနက်ဖန် ပြန်ကြိုးစားပါ။';
      notifyListeners();
      return;
    }
    busy = true;
    error = null;
    notice = null;
    asrProgress = 0.02;
    asrStage = 'အသံထုတ်နေပါသည်...';
    notifyListeners();
    try {
      // Online mode routes 'auto' to the cloud worker; offline always uses
      // Nara ASR on the device.
      final bool cloudAsr =
          asrEngine == 'gemini' ||
          asrEngine == 'groq' ||
          asrEngine == 'cloud' ||
          (asrEngine == 'auto' && systemMode == 'online');
      if (cloudAsr) {
        final String? email = activation.email;
        final String? license = activation.license;
        if (email == null ||
            email.isEmpty ||
            license == null ||
            license.isEmpty) {
          await quota.refund(QuotaFeature.subtitleExtract);
          error = 'Cloud ASR အတွက် အကောင့် လိုင်စင် လိုအပ်ပါသည်။';
          return;
        }
        final Directory work = await Directory.systemTemp.createTemp(
          'nara-asr-',
        );
        try {
          // Extract only: demux the encoded audio track. No decode, no PCM.
          asrStage = 'အသံထုတ်နေပါသည်...';
          asrProgress = 0.08;
          notifyListeners();
          String audioPath;
          String audioMime;
          try {
            final Map<Object?, Object?> fast = await engine.extractAudioStream(
              uri,
              '${work.path}/audio.m4a',
            );
            audioPath = '${fast['path'] ?? ''}';
            audioMime = '${fast['mime'] ?? 'audio/mp4'}';
            if (audioPath.isEmpty) {
              throw StateError('empty audio stream');
            }
          } on Object catch (exception) {
            await quota.refund(QuotaFeature.subtitleExtract);
            error = 'အသံ stream ထုတ်၍ မရပါ — $exception';
            notifyListeners();
            return;
          }
          asrProgress = 0.45;
          asrStage = 'စာသားပြောင်းနေပါသည်...';
          notifyListeners();
          _startAsrTicker();
          final List<AsrSegment> segments = await _asr.transcribe(
            email: email,
            license: license,
            wavPath: audioPath,
            mime: audioMime,
            engine: asrEngine == 'gemini' ? 'gemini' : 'groq',
            geminiKey: geminiKey,
          );
          if (segments.isEmpty) {
            await quota.refund(QuotaFeature.subtitleExtract);
            error = 'ဗီဒီယိုထဲမှာ စကားသံ မတွေ့ပါ။ SRT ဖိုင်ဖြင့် ထည့်ပါ။';
            return;
          }
          cues = segments
              .asMap()
              .entries
              .map(
                (MapEntry<int, AsrSegment> entry) => SrtCue(
                  index: entry.key + 1,
                  startMs: entry.value.startMs,
                  endMs: entry.value.endMs,
                  text: entry.value.text,
                  gender: entry.value.gender,
                ),
              )
              .toList(growable: false);
          srtName = 'Cloud ASR';
          _selectCues();
          asrProgress = 1;
          asrStage = 'စာသားပြောင်းပြီးပါပြီ (100%)';
          _asrTicker?.cancel();
          notice =
              '${cues.length} cues transcribed with '
              '${asrEngine == 'gemini' ? 'Gemini' : 'Cloud ASR'}';
          return;
        } finally {
          try {
            await work.delete(recursive: true);
          } catch (_) {}
        }
      }
      // Nara ASR is the only on-device engine. Cloud engines return earlier.
      if (!naraAsrReady) {
        asrDownloading = true;
        asrStage = 'Downloading Nara ASR';
        notifyListeners();
        final AsrStatus status = await engine.downloadAsrModels();
        naraAsrReady = status.ready;
        asrDownloading = false;
        if (!naraAsrReady) {
          await quota.refund(QuotaFeature.subtitleExtract);
          error = 'Nara ASR မော်ဒယ် ဒေါင်းလုပ် မအောင်မြင်ပါ။ ပြန်ကြိုးစားပါ။';
          return;
        }
      }
      final Directory work = await Directory.systemTemp.createTemp('nara-asr-');
      String source = uri;
      try {
        asrStage = 'အသံထုတ်နေပါသည်...';
        asrProgress = 0.08;
        notifyListeners();
        final Map<Object?, Object?> fast = await engine.extractAudioStream(
          uri,
          '${work.path}/audio.m4a',
        );
        final String path = '${fast['path'] ?? ''}';
        if (path.isNotEmpty) source = path;
      } on Object {
        source = uri;
      }
      asrProgress = 0.4;
      asrStage = 'Nara ASR ဖြင့် စာသားပြောင်းနေပါသည်...';
      notifyListeners();
      _startAsrTicker();
      final List<EmbeddedSubtitle> found = await engine.transcribeVideo(
        source,
        engine: 'nara',
      );
      try {
        await work.delete(recursive: true);
      } catch (_) {}
      if (found.isEmpty) {
        await quota.refund(QuotaFeature.subtitleExtract);
        error = 'Nara ASR က စကားသံ မတွေ့ပါ။ SRT ဖိုင်ဖြင့် ထည့်ပါ။';
        return;
      }
      cues = found
          .asMap()
          .entries
          .map(
            (MapEntry<int, EmbeddedSubtitle> entry) => SrtCue(
              index: entry.key + 1,
              startMs: entry.value.startMs,
              endMs: entry.value.endMs,
              text: entry.value.text,
              gender: entry.value.gender,
            ),
          )
          .toList(growable: false);
      asrProgress = 1;
      asrStage = 'စာသားပြောင်းပြီးပါပြီ (100%)';
      _asrTicker?.cancel();
      srtName = 'Nara ASR';
      _selectCues();
      await _saveAsrSrt('asr-${DateTime.now().millisecondsSinceEpoch}');
      notice = '${cues.length} cues transcribed with Nara ASR';
      return;
    } on Object catch (exception) {
      await quota.refund(QuotaFeature.subtitleExtract);
      error = 'စကားသံ မှ စာတန်းထိုး ထုတ်၍ မရပါ - $exception';
    } finally {
      _asrTicker?.cancel();
      busy = false;
      asrDownloading = false;
      notifyListeners();
    }
  }

  void _startAsrTicker() {
    _asrTicker?.cancel();
    _asrTicker = Timer.periodic(const Duration(milliseconds: 400), (
      Timer timer,
    ) {
      if (asrProgress >= 0.95) {
        timer.cancel();
        return;
      }
      asrProgress = (asrProgress + 0.02).clamp(0.0, 0.95);
      notifyListeners();
    });
  }

  void setAutoScene(bool value) {
    scenesCustomized = false;
    aiSceneStarts = null;
    if (autoScene == value) return;
    autoScene = value;
    _selectCues();
    notifyListeners();
  }

  void setTargetSeconds(double value) {
    targetSeconds = value.clamp(30, 600);
    _selectCues();
    notifyListeners();
  }

  MotionPreset get selectedMotion {
    for (final MotionPreset preset in motionPresets) {
      if (preset.id == selectedMotionId) return preset;
    }
    return motionPresets.first;
  }

  void selectMotion(String id) {
    selectedMotionId = id;
    final MotionPreset preset = selectedMotion;
    motionDurationMs = preset.durationMs;
    motionKeyframes = _scaleMotion(preset.keyframes, motionIntensity);
    motionCustom = false;
    notifyListeners();
  }

  /// Applies a motion preset and text animation chosen in the HTML editor.
  /// When true, the live preview drag/pinch/rotate edits camera motion.
  bool motionTouchMode = false;

  void setMotionTouchMode(bool value) {
    motionTouchMode = value;
    notifyListeners();
  }

  /// Live-view gesture: one finger pans, pinch scales, twist rotates.
  void applyMotionGesture({
    required double scale,
    required double dx,
    required double dy,
    required double rotation,
  }) {
    motionCustom = true;
    selectedMotionId = 'custom';
    motionKeyframes = <MotionKeyframe>[
      const MotionKeyframe(time: 0, scale: 1, dx: 0, dy: 0, rotation: 0),
      MotionKeyframe(
        time: 1,
        scale: scale.clamp(0.6, 2.0),
        dx: dx.clamp(-0.4, 0.4),
        dy: dy.clamp(-0.4, 0.4),
        rotation: rotation.clamp(-180.0, 180.0),
      ),
    ];
    notifyListeners();
  }

  void applyMotionEffect({
    required String presetId,
    required double intensity,
    required int durationMs,
    String animation = '',
    List<MotionKeyframe>? keyframes,
    List<String>? effects,
    double? effectIntensity,
    double? subtitleSize,
  }) {
    final MotionPreset preset = motionPresets.firstWhere(
      (MotionPreset item) => item.id == presetId,
      orElse: () => motionPresets.first,
    );
    motionIntensity = intensity.clamp(0.2, 1.0);
    motionDurationMs = durationMs.clamp(500, 8000);
    if (keyframes != null && keyframes.length >= 2) {
      selectedMotionId = 'custom';
      motionKeyframes = keyframes;
      motionCustom = true;
    } else {
      selectedMotionId = preset.id;
      motionKeyframes = _scaleMotion(preset.keyframes, motionIntensity);
      motionCustom = false;
    }
    if (effects != null) selectedEffectIds = effects.toSet();
    if (effectIntensity != null) {
      this.effectIntensity = effectIntensity.clamp(0.0, 1.0);
    }
    if (subtitleSize != null) {
      this.subtitleSize = subtitleSize.clamp(0.03, 0.10);
    }
    if (animation.isNotEmpty) subtitleAnimation = animation;
    notice =
        'Motion: ${motionCustom ? 'Custom' : preset.name} · '
        '${(motionIntensity * 100).round()}%';
    notifyListeners();
  }

  void setMotionIntensity(double value) {
    motionIntensity = value.clamp(0.0, 1.0);
    if (!motionCustom) {
      motionKeyframes = _scaleMotion(selectedMotion.keyframes, motionIntensity);
    }
    notifyListeners();
  }

  void setMusicVolume(double value) {
    musicVolume = value.clamp(0.0, 1.0);
    notifyListeners();
  }

  void setEffectIntensity(double value) {
    effectIntensity = value.clamp(0.0, 1.0);
    notifyListeners();
  }

  void setMotionDuration(int ms) {
    motionDurationMs = ms.clamp(300, 8000);
    notifyListeners();
  }

  void updateMotionKeyframe(
    int index, {
    double? scale,
    double? dx,
    double? dy,
    double? rotation,
  }) {
    if (index < 0 || index >= motionKeyframes.length) return;
    final MotionKeyframe k = motionKeyframes[index];
    motionKeyframes = List<MotionKeyframe>.of(motionKeyframes)
      ..[index] = MotionKeyframe(
        time: k.time,
        scale: (scale ?? k.scale).clamp(0.5, 2.5),
        dx: (dx ?? k.dx).clamp(-0.5, 0.5),
        dy: (dy ?? k.dy).clamp(-0.5, 0.5),
        rotation: (rotation ?? k.rotation).clamp(-20.0, 20.0),
      );
    motionCustom = true;
    notifyListeners();
  }

  List<MotionKeyframe> _scaleMotion(
    List<MotionKeyframe> base,
    double intensity,
  ) {
    return base
        .map(
          (MotionKeyframe k) => MotionKeyframe(
            time: k.time,
            scale: 1 + (k.scale - 1) * intensity,
            dx: k.dx * intensity,
            dy: k.dy * intensity,
            rotation: k.rotation * intensity,
          ),
        )
        .toList(growable: false);
  }

  void selectPrompt(String id) {
    selectedPromptId = id;
    final RecapPrompt? prompt = selectedPrompt;
    if (prompt != null) {
      selectedEffectIds = prompt.visualEffects
          .where(
            (String effect) =>
                effect != 'layer_explode' &&
                effects.any((RecapEffect e) => e.id == effect && e.available),
          )
          .toSet();
      title = prompt.name;
      targetSeconds = _promptSeconds(prompt.duration);
      _applySubtitleStyle(prompt.subtitleStyle);
      _selectCues();
      notice = 'Prompt applied: ${prompt.name}';
    }
    notifyListeners();
  }

  double _promptSeconds(String duration) {
    final RegExpMatch? match = RegExp(r'(\d+)').firstMatch(duration);
    final int value = int.tryParse(match?.group(1) ?? '') ?? 3;
    final int seconds = duration.toLowerCase().contains('minute')
        ? value * 60
        : value;
    return seconds.clamp(30, 600).toDouble();
  }

  void _applySubtitleStyle(String style) {
    final String value = style.toLowerCase();
    if (value.contains('bold')) {
      subtitleSize = 0.065;
      subtitleMaxLines = 2;
    } else if (value.contains('large')) {
      subtitleSize = 0.072;
      subtitleMaxLines = 2;
    } else if (value.contains('minimal')) {
      subtitleSize = 0.045;
      subtitleMaxLines = 1;
    } else if (value.contains('cinematic')) {
      subtitleSize = 0.055;
      fontId = 'serif';
    } else {
      subtitleSize = 0.052;
    }
  }

  Future<void> previewPrompt(RecapPrompt prompt) async {
    final String? demo = prompt.demoVideo;
    if (demo == null) return;
    try {
      final data = await rootBundle.load('assets/$demo');
      final String dir = await engine.filesDir();
      final File file = File('$dir/exports/demo-${prompt.id}.mp4');
      await file.parent.create(recursive: true);
      await file.writeAsBytes(data.buffer.asUint8List(), flush: true);
      await engine.playVideo(file.path);
    } on Object catch (exception) {
      error = 'Demo ဖွင့်၍ မရပါ - $exception';
      notifyListeners();
    }
  }

  void toggleEffect(String id) {
    if (selectedEffectIds.contains(id)) {
      selectedEffectIds.remove(id);
    } else {
      selectedEffectIds.add(id);
    }
    notifyListeners();
  }

  void setFont(String id) {
    fontId = id;
    notifyListeners();
  }

  void setResolution(String id) {
    resolutionId = id;
    notifyListeners();
  }

  void setTitle(String value) {
    title = value;
    notifyListeners();
  }

  void setWatermark(String value) {
    watermark = value;
    notifyListeners();
  }

  void setMuteOriginal(bool value) {
    muteOriginal = value;
    notifyListeners();
  }

  void setNarration(bool value) {
    narrationEnabled = value;
    notifyListeners();
  }

  void setStreamCopy(bool value) {
    if (streamCopy == value) return;
    streamCopy = value;
    notifyListeners();
  }

  void setSubtitlePosition(String value) {
    subtitlePosition = value;
    notifyListeners();
  }

  void setSubtitleAlign(String value) {
    subtitleAlign = value;
    notifyListeners();
  }

  void setSubtitleSize(double value) {
    subtitleSize = value.clamp(0.03, 0.10);
    notifyListeners();
  }

  void setSubtitleMaxLines(int value) {
    subtitleMaxLines = value.clamp(1, 3);
    notifyListeners();
  }

  void setBackgroundOpacity(double value) {
    backgroundOpacity = value.clamp(0.0, 1.0);
    notifyListeners();
  }

  void setTextColor(int value) {
    textColor = value;
    notifyListeners();
  }

  void setTitleColor(int value) {
    titleColor = value;
    notifyListeners();
  }

  void setTitleSize(double value) {
    titleSize = value.clamp(0.03, 0.10);
    notifyListeners();
  }

  void setOutlineColor(int value) {
    outlineColor = value;
    notifyListeners();
  }

  void setRecordedAudio({
    required String path,
    required String name,
    required int size,
  }) {
    audioPath = path;
    audioName = name;
    audioSize = size;
    notifyListeners();
  }

  void setBackgroundColor(int value) {
    backgroundColor = value;
    notifyListeners();
  }

  void setSubtitleFormat(SubtitleFormat value) {
    subtitleFormat = value;
    notifyListeners();
  }

  void setSubtitleAnimation(String value) {
    subtitleAnimation = value;
    notifyListeners();
  }

  void setLayoutTarget(String value) {
    layoutTarget = value;
    notifyListeners();
  }

  void setTranslateModel(String value) {
    translateModel = value;
    notifyListeners();
  }

  void setTranslateEngine(String value) {
    translateEngine = value;
    notifyListeners();
  }

  void setAsrEngine(String value) {
    asrEngine = value;
    notifyListeners();
  }

  Future<void> downloadSceneModels() async {
    if (sceneModelsDownloading) return;
    sceneModelsDownloading = true;
    sceneModelsProgress = 0;
    sceneModelsStage = 'TransNetV2';
    notifyListeners();
    try {
      final Map<String, bool> ready = await engine.downloadSceneModels();
      sceneTransnetReady = ready['transnet'] ?? false;
      sceneMobilenetReady = ready['mobilenet'] ?? false;
      sceneVadReady = ready['vad'] ?? false;
      notice = sceneModelsReady
          ? 'Auto Scene models ရပါပြီ'
          : 'Auto Scene models တချို့ မရပါ';
    } on Object catch (exception) {
      notice = 'Auto Scene models ဒေါင်းလုပ် မရပါ - $exception';
    } finally {
      sceneModelsDownloading = false;
      notifyListeners();
    }
  }

  void setRenderAsr(bool value) {
    renderAsr = value;
    notifyListeners();
  }

  void setSystemMode(String value) {
    systemMode = value == 'online' ? 'online' : 'offline';
    if (systemMode == 'offline') {
      asrEngine = 'nara';
      translateEngine = 'offline';
    } else {
      asrEngine = 'auto';
      translateEngine = 'auto';
    }
    notifyListeners();
  }

  /// Update the touch layout for `subtitle`, `title` or `watermark`.
  /// `x`/`y` are normalised centres (0..1); `scale` multiplies the font size.
  void setLayout(String element, {double? x, double? y, double? scale}) {
    switch (element) {
      case 'title':
        if (x != null) titleX = x.clamp(0.0, 1.0);
        if (y != null) titleY = y.clamp(0.0, 1.0);
        if (scale != null) titleScale = scale.clamp(0.5, 3.0);
      case 'watermark':
        if (x != null) watermarkX = x.clamp(0.0, 1.0);
        if (y != null) watermarkY = y.clamp(0.0, 1.0);
        if (scale != null) watermarkScale = scale.clamp(0.5, 3.0);
      default:
        if (x != null) subtitleX = x.clamp(0.0, 1.0);
        if (y != null) subtitleY = y.clamp(0.0, 1.0);
        if (scale != null) subtitleScale = scale.clamp(0.5, 3.0);
    }
    notifyListeners();
  }

  void resetLayout(String element) {
    setLayout(element, x: -1, y: -1, scale: 1);
  }

  /// Snapshot of the editable look: undo/redo and drafts both use this.
  ///
  /// File paths, render progress and quota are deliberately excluded so two
  /// snapshots can be compared to decide whether anything actually changed.
  Map<String, Object?> captureEdit() => <String, Object?>{
    'title': title,
    'watermark': watermark,
    'fontId': fontId,
    'resolutionId': resolutionId,
    'subtitlePosition': subtitlePosition,
    'subtitleAlign': subtitleAlign,
    'subtitleSize': subtitleSize,
    'subtitleMaxLines': subtitleMaxLines,
    'subtitleAnimation': subtitleAnimation,
    'subtitleFormat': subtitleFormat.name,
    'backgroundOpacity': backgroundOpacity,
    'textColor': textColor,
    'titleColor': titleColor,
    'titleSize': titleSize,
    'backgroundColor': backgroundColor,
    'outlineColor': outlineColor,
    'subtitleX': subtitleX,
    'subtitleY': subtitleY,
    'subtitleScale': subtitleScale,
    'titleX': titleX,
    'titleY': titleY,
    'titleScale': titleScale,
    'watermarkX': watermarkX,
    'watermarkY': watermarkY,
    'watermarkScale': watermarkScale,
    'layoutTarget': layoutTarget,
    'effectIntensity': effectIntensity,
    'effects': selectedEffectIds.toList()..sort(),
    'promptId': selectedPromptId,
    'narration': narrationEnabled,
    'muteOriginal': muteOriginal,
    'autoScene': autoScene,
    'targetSeconds': targetSeconds,
    'streamCopy': streamCopy,
    'cues': <Map<String, Object?>>[
      for (final SrtCue cue in cues)
        <String, Object?>{
          'index': cue.index,
          'start': cue.startMs,
          'end': cue.endMs,
          'text': cue.text,
          'gender': cue.gender,
        },
    ],
  };

  String get editSignature => jsonEncode(captureEdit());

  void applyEdit(Map<String, Object?> edit) {
    T? value<T>(String key) {
      final Object? raw = edit[key];
      return raw is T ? raw : null;
    }

    double? number(String key) {
      final Object? raw = edit[key];
      return raw is num ? raw.toDouble() : null;
    }

    title = value<String>('title') ?? title;
    watermark = value<String>('watermark') ?? watermark;
    fontId = value<String>('fontId') ?? fontId;
    resolutionId = value<String>('resolutionId') ?? resolutionId;
    subtitlePosition = value<String>('subtitlePosition') ?? subtitlePosition;
    subtitleAlign = value<String>('subtitleAlign') ?? subtitleAlign;
    subtitleSize = number('subtitleSize') ?? subtitleSize;
    subtitleMaxLines = value<int>('subtitleMaxLines') ?? subtitleMaxLines;
    subtitleAnimation = value<String>('subtitleAnimation') ?? subtitleAnimation;
    final String? format = value<String>('subtitleFormat');
    if (format != null) {
      subtitleFormat = SubtitleFormat.values.firstWhere(
        (SubtitleFormat item) => item.name == format,
        orElse: () => subtitleFormat,
      );
    }
    backgroundOpacity = number('backgroundOpacity') ?? backgroundOpacity;
    textColor = value<int>('textColor') ?? textColor;
    titleColor = value<int>('titleColor') ?? titleColor;
    titleSize = number('titleSize') ?? titleSize;
    backgroundColor = value<int>('backgroundColor') ?? backgroundColor;
    outlineColor = value<int>('outlineColor') ?? outlineColor;
    subtitleX = number('subtitleX') ?? subtitleX;
    subtitleY = number('subtitleY') ?? subtitleY;
    subtitleScale = number('subtitleScale') ?? subtitleScale;
    titleX = number('titleX') ?? titleX;
    titleY = number('titleY') ?? titleY;
    titleScale = number('titleScale') ?? titleScale;
    watermarkX = number('watermarkX') ?? watermarkX;
    watermarkY = number('watermarkY') ?? watermarkY;
    watermarkScale = number('watermarkScale') ?? watermarkScale;
    layoutTarget = value<String>('layoutTarget') ?? layoutTarget;
    effectIntensity = number('effectIntensity') ?? effectIntensity;
    final Object? effects = edit['effects'];
    if (effects is List) {
      selectedEffectIds = effects.whereType<String>().toSet();
    }
    if (edit.containsKey('promptId')) {
      selectedPromptId = value<String>('promptId');
    }
    narrationEnabled = value<bool>('narration') ?? narrationEnabled;
    muteOriginal = value<bool>('muteOriginal') ?? muteOriginal;
    autoScene = value<bool>('autoScene') ?? autoScene;
    targetSeconds = number('targetSeconds') ?? targetSeconds;
    streamCopy = value<bool>('streamCopy') ?? streamCopy;
    final Object? rawCues = edit['cues'];
    if (rawCues is List) {
      cues = <SrtCue>[
        for (final Object? raw in rawCues)
          if (raw is Map)
            SrtCue(
              index: (raw['index'] as num?)?.toInt() ?? 0,
              startMs: (raw['start'] as num?)?.toInt() ?? 0,
              endMs: (raw['end'] as num?)?.toInt() ?? 0,
              text: raw['text'] as String? ?? '',
              gender: raw['gender'] as String?,
            ),
      ];
      _selectCues();
    }
    notifyListeners();
  }

  void updateCueText(int index, String text) {
    if (index < 0 || index >= cues.length) return;
    final SrtCue cue = cues[index];
    cues = List<SrtCue>.of(cues)
      ..[index] = SrtCue(
        index: cue.index,
        startMs: cue.startMs,
        endMs: cue.endMs,
        text: text,
        gender: cue.gender,
      );
    _selectCues();
    notifyListeners();
  }

  /// Edit one of the cues that will actually be rendered. The matching cue in
  /// the full SRT list is updated, then the selection is rebuilt so the live
  /// preview and the render both use the new text.
  void updateSelectedCueText(int selectedIndex, String text) {
    if (selectedIndex < 0 || selectedIndex >= selectedCues.length) return;
    final SrtCue target = selectedCues[selectedIndex];
    final int sourceIndex = cues.indexWhere(
      (SrtCue cue) =>
          cue.index == target.index &&
          cue.startMs == target.startMs &&
          cue.endMs == target.endMs,
    );
    if (sourceIndex < 0) return;
    final SrtCue source = cues[sourceIndex];
    cues = List<SrtCue>.of(cues)
      ..[sourceIndex] = SrtCue(
        index: source.index,
        startMs: source.startMs,
        endMs: source.endMs,
        text: text,
        gender: source.gender,
      );
    _selectCues();
    notifyListeners();
  }

  /// Manual male/female override for one cue (null = unknown).
  void setCueGender(int index, String? gender) {
    if (index < 0 || index >= cues.length) return;
    final SrtCue cue = cues[index];
    final String? next = gender == cue.gender ? null : gender;
    cues = List<SrtCue>.of(cues)
      ..[index] = SrtCue(
        index: cue.index,
        startMs: cue.startMs,
        endMs: cue.endMs,
        text: cue.text,
        gender: next,
      );
    _selectCues();
    notifyListeners();
  }

  void updateCueTiming(int index, int startMs, int endMs) {
    if (index < 0 || index >= cues.length) return;
    final SrtCue cue = cues[index];
    final int start = startMs.clamp(0, 1 << 30);
    cues = List<SrtCue>.of(cues)
      ..[index] = SrtCue(
        index: cue.index,
        startMs: start,
        endMs: endMs.clamp(start + 100, 1 << 30),
        text: cue.text,
        gender: cue.gender,
      );
    _selectCues();
    notifyListeners();
  }

  void _selectCues() {
    if (cues.isEmpty) {
      selectedCues = const <SrtCue>[];
      script = '';
      return;
    }
    final List<SrtCue> source =
        (videoDurationMs > 0
                ? cues
                      .where((SrtCue cue) => cue.startMs < videoDurationMs)
                      .map(
                        (SrtCue cue) => cue.endMs <= videoDurationMs
                            ? cue
                            : SrtCue(
                                index: cue.index,
                                startMs: cue.startMs,
                                endMs: videoDurationMs,
                                text: cue.text,
                                gender: cue.gender,
                              ),
                      )
                      .toList(growable: false)
                : cues)
            .where((SrtCue cue) => cue.endMs > cue.startMs + 50)
            .toList(growable: false);
    final List<(int, int)> ranges = _activeRanges;
    // When scenes exist, they decide the cut list: no selection means no cut.
    if (scenes.isNotEmpty && ranges.isEmpty) {
      selectedCues = const <SrtCue>[];
      script = '';
      return;
    }
    final List<SrtCue> pool = ranges.isEmpty
        ? source
        : source
              .where(
                (SrtCue cue) => ranges.any(
                  ((int, int) range) =>
                      cue.startMs >= range.$1 && cue.startMs < range.$2,
                ),
              )
              .toList(growable: false);
    if (pool.isEmpty) {
      selectedCues = const <SrtCue>[];
      script = '';
      return;
    }
    // Auto scene off: keep the full movie, no sampling.
    if (!autoScene) {
      selectedCues = List<SrtCue>.of(pool);
      script = selectedCues.map((SrtCue cue) => cue.text).join('\n');
      return;
    }
    // Scene selection is explicit: keep every cue inside the chosen scenes
    // instead of sampling down to the target length.
    if (ranges.isNotEmpty) {
      selectedCues = List<SrtCue>.of(pool);
      script = selectedCues.map((SrtCue cue) => cue.text).join('\n');
      return;
    }
    final int totalMs = pool.fold<int>(
      0,
      (int sum, SrtCue cue) => sum + (cue.endMs - cue.startMs).clamp(0, 600000),
    );
    final double averageMs = totalMs / pool.length;
    final int desired = averageMs <= 0
        ? pool.length
        : (targetSeconds * 1000 / averageMs).floor().clamp(1, pool.length);
    if (desired >= pool.length) {
      selectedCues = List<SrtCue>.of(pool);
    } else {
      final List<SrtCue> picked = <SrtCue>[];
      final Set<int> seen = <int>{};
      for (var i = 0; i < desired; i++) {
        final int index = desired == 1
            ? 0
            : (i * (pool.length - 1) / (desired - 1)).round();
        if (seen.add(index)) picked.add(pool[index]);
      }
      selectedCues = picked;
    }
    script = selectedCues.map((SrtCue cue) => cue.text).join('\n');
  }

  /// Evenly spread scenes across the movie until the target length is met.
  /// This replaces random sampling: every cut is a real detected scene.
  List<(int, int)> _autoSceneRanges() {
    if (scenes.isEmpty) return const <(int, int)>[];
    final (int, int) window = autoTargetSeconds;
    final int minMs = window.$1 * 1000;
    final int maxMs = window.$2 * 1000;
    final Set<int>? aiPicked = aiSceneStarts;
    if (aiPicked != null && aiPicked.isNotEmpty) {
      final List<(int, int)> chosen = scenes
          .where((RecapScene scene) => aiPicked.contains(scene.startMs))
          .map((RecapScene scene) => (scene.startMs, scene.endMs))
          .toList(growable: false);
      if (chosen.isNotEmpty) {
        return _protectContinuity(chosen, minMs, maxMs);
      }
    }
    final int target = (targetSeconds * 1000).round().clamp(60000, 600000);
    int total = 0;
    for (final RecapScene scene in scenes) {
      total += (scene.endMs - scene.startMs).clamp(1, 600000);
    }
    if (total <= target) {
      return scenes
          .map((RecapScene scene) => (scene.startMs, scene.endMs))
          .toList(growable: false);
    }
    // Spread the picks across the whole movie and stop at the exact target:
    // the last scene is trimmed instead of overshooting.
    final int count = (scenes.length * target / total).ceil().clamp(
      1,
      scenes.length,
    );
    final List<(int, int)> picked = <(int, int)>[];
    int pickedMs = 0;
    for (var i = 0; i < count && pickedMs < target; i++) {
      final int index = count == 1
          ? 0
          : (i * (scenes.length - 1) / (count - 1)).round();
      final RecapScene scene = scenes[index];
      final int start = scene.startMs;
      int end = scene.endMs;
      final int remaining = target - pickedMs;
      if (end - start > remaining) {
        end = start + remaining.clamp(1000, 600000);
      }
      if (end - start < 1000) break;
      picked.add((start, end));
      pickedMs += end - start;
    }
    // Too-short movie: keep every real scene rather than leaving a gap.
    if (picked.isEmpty) {
      return scenes
          .map((RecapScene scene) => (scene.startMs, scene.endMs))
          .toList(growable: false);
    }
    final List<(int, int)> protectedRanges = _protectContinuity(
      picked,
      minMs,
      maxMs,
    );
    return _fitToTarget(protectedRanges, target);
  }

  /// Trims from the end until the ranges add up to the requested target.
  List<(int, int)> _fitToTarget(List<(int, int)> ranges, int targetMs) {
    final List<(int, int)> out = List<(int, int)>.of(ranges);
    int total = out.fold<int>(
      0,
      (int sum, (int, int) span) =>
          sum + (span.$2 - span.$1).clamp(1, 600000),
    );
    while (total > targetMs + 500 && out.isNotEmpty) {
      final (int, int) last = out.last;
      final int length = last.$2 - last.$1;
      final int excess = total - targetMs;
      if (length - excess >= 1000) {
        out[out.length - 1] = (last.$1, last.$2 - excess);
        total -= excess;
      } else {
        total -= length;
        out.removeLast();
      }
    }
    out.sort(((int, int) a, (int, int) b) => a.$1.compareTo(b.$1));
    return out;
  }

  /// Story Continuity Protection.
  ///
  /// A payoff scene ("he finds something inside") stops making sense when the
  /// setup scene ("he walks into the house") is cut. When a kept scene opens
  /// with a continuity cue, keep its predecessor too, even if that pushes the
  /// recap slightly past the target. The window cap still applies.
  List<(int, int)> _protectContinuity(
    List<(int, int)> picked,
    int minMs,
    int maxMs,
  ) {
    final List<(int, int)> kept = List<(int, int)>.of(picked);
    final Set<int> keptStarts = kept.map(((int, int) s) => s.$1).toSet();
    int totalMs = kept.fold<int>(
      0,
      (int sum, (int, int) span) =>
          sum + (span.$2 - span.$1).clamp(1, 600000),
    );

    String sceneText(int startMs, int endMs) {
      final StringBuffer buffer = StringBuffer();
      for (final SrtCue cue in cues) {
        if (cue.startMs >= startMs && cue.startMs < endMs) {
          buffer
            ..write(cue.text.trim())
            ..write(' ');
        }
      }
      return buffer.toString().trim();
    }

    bool needsSetup(String text) {
      if (text.isEmpty) return false;
      final String head = text.length > 28 ? text.substring(0, 28) : text;
      return RegExp(
        r'^(ဒါပေမယ့်|ဒါပေမဲ့|ထို့နောက်|ပြီးတော့|ပြီးနောက်|အဲဒီမှာ|အဲဒီနောက်|'
        r'သူ|သူမ|သူတို့|ဒီအခါ|အဲဒါ|အဲဒီ|but |then |so |and |she |he |they |it )',
        caseSensitive: false,
      ).hasMatch(head);
    }

    for (var i = 0; i < kept.length; i++) {
      final String text = sceneText(kept[i].$1, kept[i].$2);
      if (!needsSetup(text)) continue;
      final int index = scenes.indexWhere(
        (RecapScene scene) => scene.startMs == kept[i].$1,
      );
      if (index <= 0) continue;
      final RecapScene previous = scenes[index - 1];
      if (keptStarts.contains(previous.startMs)) continue;
      final int length = (previous.endMs - previous.startMs).clamp(1, 600000);
      if (totalMs + length > maxMs + 15000) continue;
      kept.add((previous.startMs, previous.endMs));
      keptStarts.add(previous.startMs);
      totalMs += length;
    }
    kept.sort(((int, int) a, (int, int) b) => a.$1.compareTo(b.$1));
    return kept;
  }

  /// Ask the scene-selection prompt (online mode) before local rules run.
  Future<void> _selectScenesWithAi() async {
    if (scenes.length < 2 || cues.isEmpty) return;
    final String? email = activation.email;
    final String? license = activation.license;
    if (email == null ||
        email.isEmpty ||
        license == null ||
        license.isEmpty) {
      return;
    }
    final (int, int) window = autoTargetSeconds;
    final SceneSelectionResult? picked = await _sceneSelection.select(
      email: email,
      license: license,
      scenes: scenesWithText(scenes: scenes, cues: cues),
      movieMs: videoDurationMs,
      minSeconds: window.$1,
      maxSeconds: window.$2,
    );
    if (picked == null) return;
    aiSceneStarts = picked.keep
        .map((int index) => scenes[index].startMs)
        .toSet();
    _selectCues();
    notifyListeners();
  }

  Future<void> detectScenes() async {
    final String? uri = videoUri;
    if (uri == null) {
      error = 'ဗီဒီယို ဖိုင် အရင်ရွေးပါ။';
      notifyListeners();
      return;
    }
    if (detectingScenes) return;
    detectingScenes = true;
    error = null;
    notice = null;
    notifyListeners();
    try {
      final Directory folder = await Directory.systemTemp.createTemp(
        'nara-scenes-',
      );
      final List<RecapScene> found = await engine.detectScenes(
        uri,
        folder.path,
        threshold: sceneThreshold,
        maxScenes: sceneMax,
      );
      scenes = found;
      scenesCustomized = false;
      aiSceneStarts = null;
      _selectCues();
      notice = '${found.length} scenes detected';
    } on Object catch (exception) {
      error = 'Scene ခွဲ၍ မရပါ - $exception';
    } finally {
      detectingScenes = false;
      notifyListeners();
    }
  }

  void toggleScene(int index) {
    scenesCustomized = true;
    if (index < 0 || index >= scenes.length) return;
    final List<RecapScene> next = List<RecapScene>.of(scenes);
    next[index] = next[index].copyWith(selected: !next[index].selected);
    scenes = next;
    _selectCues();
    notifyListeners();
  }

  void deleteScene(int index) {
    scenesCustomized = true;
    if (index < 0 || index >= scenes.length) return;
    final List<RecapScene> next = List<RecapScene>.of(scenes)..removeAt(index);
    scenes = next;
    _selectCues();
    notifyListeners();
  }

  void setAllScenes(bool selected) {
    scenesCustomized = true;
    scenes = scenes
        .map((RecapScene scene) => scene.copyWith(selected: selected))
        .toList(growable: false);
    _selectCues();
    notifyListeners();
  }

  void setSceneThreshold(double value) {
    sceneThreshold = value.clamp(0.12, 0.6);
    notifyListeners();
  }

  void setSceneMax(int value) {
    sceneMax = value.clamp(4, 60);
    notifyListeners();
  }

  /// Trim one scene, keeping it inside its neighbours and the video.
  void updateSceneRange(int index, int startMs, int endMs) {
    scenesCustomized = true;
    if (index < 0 || index >= scenes.length) return;
    final int limit = videoDurationMs > 0
        ? videoDurationMs
        : scenes[index].endMs;
    final int prevEnd = index > 0 ? scenes[index - 1].endMs : 0;
    final int nextStart = index < scenes.length - 1
        ? scenes[index + 1].startMs
        : limit;
    final int maxStart = nextStart - 300;
    if (maxStart < prevEnd) return;
    int start = startMs.clamp(prevEnd, maxStart);
    int end = endMs.clamp(start + 300, nextStart);
    if (start < prevEnd) start = prevEnd;
    if (end > limit) end = limit;
    if (end - start < 300) return;
    final List<RecapScene> next = List<RecapScene>.of(scenes);
    next[index] = next[index].copyWith(startMs: start, endMs: end);
    scenes = next;
    _selectCues();
    notifyListeners();
  }

  /// Split one scene at [atMs] into two selectable scenes.
  void splitScene(int index, int atMs) {
    scenesCustomized = true;
    if (index < 0 || index >= scenes.length) return;
    final RecapScene scene = scenes[index];
    final int at = atMs.clamp(scene.startMs + 300, scene.endMs - 300);
    if (at <= scene.startMs || at >= scene.endMs) return;
    final List<RecapScene> next = List<RecapScene>.of(scenes);
    next[index] = scene.copyWith(endMs: at);
    next.insert(index + 1, scene.copyWith(startMs: at));
    scenes = next;
    _selectCues();
    notifyListeners();
  }

  /// The scene ranges the render and the cue selection both use.
  List<(int, int)> get _activeRanges {
    if (autoScene && scenes.isNotEmpty && !scenesCustomized) {
      return _autoSceneRanges();
    }
    return scenes
        .where((RecapScene scene) => scene.selected)
        .map((RecapScene scene) => (scene.startMs, scene.endMs))
        .toList(growable: false);
  }

  /// The exact spans the renderer will use: cue ranges when subtitles exist,
  /// otherwise the selected scene ranges (a silent scene cut).
  List<RecapRenderSpan> get _renderSpans {
    final List<(int, int)> ranges = _activeRanges;
    // Auto Scene / selected scenes cut whole shots. Cue-only ranges skipped the
    // silence between lines, so a 1 minute target could render as 15 seconds.
    if (ranges.isNotEmpty) {
      final List<RecapRenderSpan> spans = <RecapRenderSpan>[];
      for (final (int, int) range in ranges) {
        final List<SrtCue> inside = cues
            .where(
              (SrtCue cue) =>
                  cue.startMs < range.$2 && cue.endMs > range.$1,
            )
            .toList(growable: false)
          ..sort((SrtCue a, SrtCue b) => a.startMs.compareTo(b.startMs));
        if (inside.isEmpty) {
          spans.add(RecapRenderSpan(range.$1, range.$2, ''));
          continue;
        }
        final int firstStart = inside.first.startMs.clamp(range.$1, range.$2);
        if (firstStart > range.$1) {
          spans.add(RecapRenderSpan(range.$1, firstStart, ''));
        }
        for (var i = 0; i < inside.length; i++) {
          final SrtCue cue = inside[i];
          final int start = cue.startMs.clamp(range.$1, range.$2);
          final int next = i + 1 < inside.length
              ? inside[i + 1].startMs
              : range.$2;
          int end = next;
          if (end < start + 200) end = start + 200;
          if (end > range.$2) end = range.$2;
          spans.add(
            RecapRenderSpan(start, end, cue.text),
          );
        }
      }
      if (spans.isNotEmpty) return spans;
    }
    if (selectedCues.isNotEmpty) {
      return selectedCues
          .map(
            (SrtCue cue) => RecapRenderSpan(cue.startMs, cue.endMs, cue.text),
          )
          .toList(growable: false);
    }
    return const <RecapRenderSpan>[];
  }

  /// Writes the ASR result as an SRT and copies it to zero-recap/srt.
  Future<void> _saveAsrSrt(String stamp) async {
    try {
      final String dir = await engine.filesDir();
      final Directory out = Directory('$dir/exports');
      await out.create(recursive: true);
      final String name = 'zero-recap-$stamp.srt';
      final File file = File('${out.path}/$name');
      await file.writeAsString(encodeSubtitle(cues, SubtitleFormat.srt));
      srtPath = file.path;
      await engine.saveToDownloads(
        path: file.path,
        displayName: name,
        mimeType: 'application/x-subrip',
      );
    } catch (_) {
      // The cues are still usable even if the SRT copy fails.
    }
  }

  /// Render-time ASR auto workflow: extract audio, run Nara ASR, fill the
  /// Myanmar subtitles. Returns false when a stage fails (error is set).
  Future<bool> _runAsrWorkflow(String uri) async {
    final Directory work = await Directory.systemTemp.createTemp('nara-asr-');
    asrInRender = true;
    notifyListeners();
    try {
      asrProgress = 0.02;
      asrStage = 'အသံကို ခွဲထုတ်နေသည်...';
      notifyListeners();
      if (!naraAsrReady) {
        asrDownloading = true;
        asrStage = 'Nara ASR မော်ဒယ် ဒေါင်းလုပ်နေသည်...';
        notifyListeners();
        final AsrStatus status = await engine.downloadAsrModels();
        naraAsrReady = status.ready;
        asrDownloading = false;
        if (!naraAsrReady) {
          error = 'Nara ASR မော်ဒယ် ဒေါင်းလုပ် မအောင်မြင်ပါ။';
          return false;
        }
      }
      String source = uri;
      try {
        final Map<Object?, Object?> fast = await engine.extractAudioStream(
          uri,
          '${work.path}/audio.m4a',
        );
        final String path = '${fast['path'] ?? ''}';
        if (path.isNotEmpty) source = path;
      } on Object {
        source = uri;
      }
      asrProgress = 0.35;
      asrStage = 'Nara ASR စာသားပြောင်းနေသည်...';
      notifyListeners();
      _startAsrTicker();
      final List<EmbeddedSubtitle> found = await engine.transcribeVideo(
        source,
        engine: 'nara',
      );
      _asrTicker?.cancel();
      if (found.isEmpty) {
        error = 'Nara ASR က စကားသံ မတွေ့ပါ။ SRT ဖိုင်ဖြင့် ထည့်ပါ။';
        return false;
      }
      cues = found
          .asMap()
          .entries
          .map(
            (MapEntry<int, EmbeddedSubtitle> entry) => SrtCue(
              index: entry.key + 1,
              startMs: entry.value.startMs,
              endMs: entry.value.endMs,
              text: entry.value.text,
              gender: entry.value.gender,
            ),
          )
          .toList(growable: false);
      srtName = 'Nara ASR';
      _selectCues();
      await _saveAsrSrt('asr-${DateTime.now().millisecondsSinceEpoch}');
      asrProgress = 1;
      asrStage = 'မြန်မာ စာတန်း အဆင်သင့် (${cues.length} ကြောင်း)';
      notice = 'မြန်မာ စာတန်း ${cues.length} ကြောင်း အဆင်သင့်';
      notifyListeners();
      return true;
    } on Object catch (exception) {
      error = 'Nara ASR မအောင်မြင်ပါ - $exception';
      notifyListeners();
      return false;
    } finally {
      asrInRender = false;
      asrDownloading = false;
      _asrTicker?.cancel();
      try {
        await work.delete(recursive: true);
      } catch (_) {}
      notifyListeners();
    }
  }

  Future<void> generate() async {
    if (busy) return;
    final String? uri = videoUri;
    if (uri == null) {
      error = 'ဗီဒီယို ဖိုင် အရင်ရွေးပါ။';
      notifyListeners();
      return;
    }
    // Only transcribe when there is nothing to burn yet: re-running the ASR
    // workflow on every render made long videos much slower.
    if (renderAsr && cues.isEmpty) {
      busy = true;
      error = null;
      notice = null;
      notifyListeners();
      final bool ready = await _runAsrWorkflow(uri);
      busy = false;
      notifyListeners();
      if (!ready) return;
    }
    if (autoScene && scenes.isEmpty && !detectingScenes) {
      await detectScenes();
      if (scenes.isEmpty) {
        error = 'Scene မတွေ့ပါ။ Auto Scene ကို ပိတ်ပြီး ထုတ်ပါ။';
        notifyListeners();
        return;
      }
    }
    if (autoScene && systemMode == 'online' && aiSceneStarts == null) {
      await _selectScenesWithAi();
    }
    final List<RecapRenderSpan> spans = _renderSpans;
    if (narrationEnabled && !studio.hasVoice && selectedCues.isNotEmpty) {
      error =
          'Narration အတွက် TTS အသံ pack တစ်ခု အရင်ရွေးပါ၊ '
          'သို့မဟုတ် Speaker ကို ပိတ်ပြီး ထုတ်ပါ။';
      notifyListeners();
      return;
    }
    if (spans.isEmpty) {
      error = scenes.isEmpty
          ? 'SRT တင်ပြီး Recap အပိုင်းများ ရွေးပါ။'
          : 'Scene တစ်ခုအနည်းဆုံး ရွေးပါ။';
      notifyListeners();
      return;
    }
    if (selectedCues.isNotEmpty && script.trim().isEmpty) {
      error = 'SRT တင်ပြီး Recap အပိုင်းများ ရွေးပါ။';
      notifyListeners();
      return;
    }
    busy = true;
    error = null;
    notice = null;
    output = null;
    srtPath = null;
    jobPath = null;
    renderProgress = 0;
    renderStage = 'Preparing';
    notifyListeners();
    try {
      final QuotaResult allowed = await quota.consume(
        QuotaFeature.recap,
        dedupeKey: '${videoName ?? ''}:${srtName ?? ''}:${script.hashCode}',
      );
      if (!allowed.allowed) throw const QuotaExceededException();

      final String dir = await engine.filesDir();
      final Directory exports = Directory('$dir/exports');
      await exports.create(recursive: true);
      final int stamp = DateTime.now().millisecondsSinceEpoch;
      final int totalMs = spans.fold<int>(
        0,
        (int sum, RecapRenderSpan span) =>
            sum + (span.endMs - span.startMs).clamp(1, 600000),
      );

      // Narration needs a script, and the stream muxer cannot mix it in, so a
      // narrated export always takes the transcode path.
      final bool wantNarration = narrationEnabled && selectedCues.isNotEmpty;
      final bool copy = streamCopy && !wantNarration && audioPath == null;
      var fallbackNotice = '';
      if (streamCopy && !copy) {
        fallbackNotice =
            'Nara အသံ ပါလို့ Stream Copy မသုံးဘဲ re-encode နဲ့ ထုတ်ထားပါသည်။';
      }
      String? narrationPath;
      var narrationMs = 0;
      if (wantNarration) {
        renderStage = 'Narration';
        renderProgress = 0.05;
        notifyListeners();
        final NaraVoice? maleVoice = studio.maleVoice;
        final NaraVoice? femaleVoice = studio.femaleVoice;
        final int maleCount = selectedCues
            .where((SrtCue cue) => cue.gender == 'male')
            .length;
        final int femaleCount = selectedCues
            .where((SrtCue cue) => cue.gender == 'female')
            .length;
        final bool genderVoices =
            maleVoice != null &&
            femaleVoice != null &&
            maleVoice.id != femaleVoice.id &&
            maleCount > 0 &&
            femaleCount > 0;
        if (genderVoices) {
          final String fallback = maleCount >= femaleCount ? 'male' : 'female';
          final List<TimelineCue> maleTimeline = <TimelineCue>[];
          final List<TimelineCue> femaleTimeline = <TimelineCue>[];
          var cursor = 0;
          for (final SrtCue cue in selectedCues) {
            final bool male =
                cue.gender == 'male' ||
                (cue.gender != 'female' && fallback == 'male');
            final List<PlannedChunk> planned = await studio.planTextForVoice(
              male ? maleVoice : femaleVoice,
              cue.text,
            );
            if (planned.isNotEmpty) {
              (male ? maleTimeline : femaleTimeline).add(
                TimelineCue(
                  startMs: cursor,
                  chunks: planned
                      .map(
                        (PlannedChunk chunk) => EncodedChunk(
                          tokens: chunk.tokens,
                          styleIndex: chunk.styleIndex,
                        ),
                      )
                      .toList(growable: false),
                ),
              );
            }
            cursor += (cue.endMs - cue.startMs).clamp(1, 600000);
          }
          final String? originalDir = studio.voice == null
              ? null
              : await studio.voiceDirectory(studio.voice!);
          RenderBothResult? maleAudio;
          RenderBothResult? femaleAudio;
          try {
            if (maleTimeline.isNotEmpty) {
              await engine.loadVoice(await studio.voiceDirectory(maleVoice));
              maleAudio = await engine.renderTimelineBoth(
                cues: maleTimeline,
                wavPath: '$dir/exports/recap-$stamp-male.wav',
                mp3Path: '$dir/exports/recap-$stamp-male.mp3',
              );
            }
            if (femaleTimeline.isNotEmpty) {
              await engine.loadVoice(await studio.voiceDirectory(femaleVoice));
              femaleAudio = await engine.renderTimelineBoth(
                cues: femaleTimeline,
                wavPath: '$dir/exports/recap-$stamp-female.wav',
                mp3Path: '$dir/exports/recap-$stamp-female.mp3',
              );
            }
          } finally {
            if (originalDir != null) await engine.loadVoice(originalDir);
          }
          if (maleAudio != null && femaleAudio != null) {
            final RenderBothResult mixed = await engine.mixWavs(
              wavA: maleAudio.wavPath,
              wavB: femaleAudio.wavPath,
              wavPath: '$dir/exports/recap-$stamp-narration.wav',
              mp3Path: '$dir/exports/recap-$stamp-narration.mp3',
            );
            narrationPath = mixed.wavPath;
            narrationMs = (mixed.seconds * 1000).round();
          } else {
            final RenderBothResult? single = maleAudio ?? femaleAudio;
            if (single != null) {
              narrationPath = single.wavPath;
              narrationMs = (single.seconds * 1000).round();
            }
          }
        } else {
          final List<TimelineCue> timeline = <TimelineCue>[];
          var cursor = 0;
          for (final SrtCue cue in selectedCues) {
            final List<PlannedChunk> planned = studio.planText(cue.text);
            if (planned.isNotEmpty) {
              timeline.add(
                TimelineCue(
                  startMs: cursor,
                  chunks: planned
                      .map(
                        (PlannedChunk chunk) => EncodedChunk(
                          tokens: chunk.tokens,
                          styleIndex: chunk.styleIndex,
                        ),
                      )
                      .toList(growable: false),
                ),
              );
            }
            cursor += (cue.endMs - cue.startMs).clamp(1, 600000);
          }
          if (timeline.isNotEmpty) {
            final RenderBothResult narration = await engine.renderTimelineBoth(
              cues: timeline,
              wavPath: '$dir/exports/recap-$stamp-narration.wav',
              mp3Path: '$dir/exports/recap-$stamp-narration.mp3',
            );
            narrationPath = narration.wavPath;
            narrationMs = (narration.seconds * 1000).round();
          }
        }
      }

      if (wantNarration && (narrationPath == null || narrationMs <= 0)) {
        throw StateError(
          'Nara အသံ မထုတ်နိုင်ပါ — TTS voice pack ကို ပြန်စစ်ပါ။',
        );
      }
      if (narrationEnabled && selectedCues.isEmpty) {
        fallbackNotice =
            'Nara အသံအတွက် စာသား (SRT) လိုပါတယ် — မူရင်းအသံနဲ့ ထုတ်ထားပါတယ်။';
      }
      renderStage = copy ? 'Stream copy' : 'Rendering';
      renderProgress = 0.15;
      notifyListeners();
      final RecapResolution size = effectiveResolution;
      final RecapResolution fallback720 = recapResolutions.first.resolve(
        videoWidth,
        videoHeight,
      );
      Object? lastError;
      if (copy) {
        // NDK muxer: encoded samples are copied, nothing is decoded.
        try {
          output = await engine.streamCopyRecap(
            videoUri: uri,
            outputPath: '$dir/exports/recap-$stamp-copy.mp4',
            segments: spans
                .map(
                  (RecapRenderSpan span) => RecapSegmentInput(
                    startMs: span.startMs,
                    endMs: span.endMs,
                    text: span.text,
                  ),
                )
                .toList(growable: false),
            sourceWidth: videoWidth,
            sourceHeight: videoHeight,
          );
          fallbackNotice = 'Stream copy · re-encode မလို';
        } on Object catch (copyError) {
          lastError = copyError;
          streamCopyFailed = true;
          streamCopy = false;
          renderStage = 'Fallback re-encode';
          notifyListeners();
          output = await _renderRecap(
            uri: uri,
            outputPath: '$dir/exports/recap-$stamp.mp4',
            spans: spans,
            width: size.width,
            height: size.height,
            narrationPath: null,
            narrationMs: 0,
            effects: const <String>[],
            animation: 'none',
          );
          fallbackNotice = 'Stream copy မရလို့ re-encode နဲ့ ထုတ်ထားပါသည်။';
        }
      } else {
        try {
          output = await _renderRecap(
            uri: uri,
            outputPath: '$dir/exports/recap-$stamp.mp4',
            spans: spans,
            width: size.width,
            height: size.height,
            narrationPath: narrationPath,
            narrationMs: narrationMs,
            effects: selectedEffectIds.toList(growable: false),
          );
        } on Object catch (first) {
          lastError = first;
          // An audio failure fails again at 720p, so skip straight to the
          // no-narration pass instead of spending a second full encode.
          final bool audioFailure = '$first'.toLowerCase().contains('audio');
          if (!audioFailure) {
            renderStage = 'Fallback 720p';
            notifyListeners();
            try {
              output = await _renderRecap(
                uri: uri,
                outputPath: '$dir/exports/recap-$stamp-720p.mp4',
                spans: spans,
                width: fallback720.width,
                height: fallback720.height,
                narrationPath: narrationPath,
                narrationMs: narrationMs,
                effects: const <String>[],
                animation: 'none',
              );
              fallbackNotice = '720p + static subtitles ဖြင့် ထုတ်ထားပါသည်။';
            } on Object catch (second) {
              lastError = second;
            }
          }
          if (output == null) {
            renderStage = 'Fallback video + subtitles';
            notifyListeners();
            try {
              output = await _renderRecap(
                uri: uri,
                outputPath: '$dir/exports/recap-$stamp-720p-novoice.mp4',
                spans: spans,
                width: fallback720.width,
                height: fallback720.height,
                narrationPath: null,
                narrationMs: 0,
                effects: const <String>[],
                animation: 'none',
              );
              narrationPath = null;
              narrationMs = 0;
              fallbackNotice =
                  '⚠️ Nara အသံ မပါဘဲ 720p + စာတန်းထိုးဖြင့် ထုတ်ထားပါသည်။';
            } on Object catch (third) {
              throw StateError('$lastError / $third');
            }
          }
        }
      }
      // The muxer output can be longer than the requested spans when a cut
      // starts on an earlier keyframe, so time the SRT against the file.
      srtPath = _writeRecapSubtitle(
        dir: dir,
        stamp: stamp,
        seconds: output!.durationMs / 1000,
      );
      jobPath = _writeJob(
        dir: dir,
        stamp: stamp,
        uri: uri,
        totalMs: totalMs,
        narrationMs: narrationMs,
        narrationPath: narrationPath,
      );
      renderProgress = 1;
      renderStage = 'Done';
      notice =
          'Recap အဆင်သင့် · ${(output!.durationMs / 1000).toStringAsFixed(1)}s · ${spans.length} clips'
          '${fallbackNotice.isEmpty ? '' : ' · $fallbackNotice'}';
    } on QuotaExceededException {
      error = 'အခမဲ့ အသုံးပြုခွင့် ကုန်ပါပြီ။ Admin ကို ဆက်သွယ်ပါ။';
    } on Object catch (exception) {
      final String text = '$exception';
      String logPath = '';
      try {
        final String dir = await engine.filesDir();
        final File log = File(
          '$dir/exports/recap-error-${DateTime.now().millisecondsSinceEpoch}.log',
        );
        log.parent.createSync(recursive: true);
        log.writeAsStringSync(
          'version=$kAppVersion\n'
          'video=${videoName ?? ''}\n'
          'videoUri=${videoUri ?? ''}\n'
          'cues=${selectedCues.length}\n'
          'narration=$narrationEnabled\n'
          'animation=$subtitleAnimation\n'
          'effects=${selectedEffectIds.join(',')}\n'
          'error=$text\n',
          flush: true,
        );
        logPath = log.path;
      } on Object {
        // Best-effort diagnostics; never mask the render error.
      }
      renderLogPath = logPath.isEmpty ? null : logPath;
      error = text.contains('trackTypes')
          ? 'Recap render error (v$kAppVersion): Media3 sequence error.\n$text'
          : 'Recap ထုတ်၍ မရပါ (v$kAppVersion) - $text'
                '${logPath.isEmpty ? '' : '\nLog: $logPath'}';
    } finally {
      busy = false;
      renderStage = '';
      notifyListeners();
    }
  }

  /// One tap: original-language ASR → original SRT → Myanmar translation → TTS.
  Future<void> runAutoPipeline() async {
    if (autoRunning || busy || translating) return;
    if (videoUri == null) {
      error = 'ဗီဒီယို ဖိုင် အရင်ရွေးပါ။';
      notifyListeners();
      return;
    }
    if (narrationEnabled && !studio.hasVoice) {
      error = 'Narration အတွက် TTS အသံ pack တစ်ခု အရင်ရွေးပါ။';
      notifyListeners();
      return;
    }
    autoRunning = true;
    error = null;
    notice = null;
    autoStage = '1/5 Extract → Nara ASR';
    notifyListeners();
    try {
      await transcribeAudio();
      if (cues.isEmpty || error != null) return;
      autoStage = '2/5 မူရင်း SRT သိမ်း';
      notifyListeners();
      originalSrtPath = await _writeCuesSrt(cues, 'original');
      final bool paid = activation.isPaymentApproved || activation.isAdmin;
      if (paid && systemMode == 'online') {
        autoStage = '3/5 Auto Script (recap SRT)';
        notifyListeners();
        await generateRecapScript();
        if (recapScript != null) {
          applyRecapScript();
        }
      }
      autoStage = '4/5 မြန်မာဘာသာပြန်';
      notifyListeners();
      await translateCues();
      if (translating || error != null) return;
      autoStage = '5/5 မြန်မာ TTS နဲ့ render';
      notifyListeners();
      await generate();
    } finally {
      autoRunning = false;
      autoStage = '';
      notifyListeners();
    }
  }

  Future<String?> _writeCuesSrt(List<SrtCue> cues, String tag) async {
    try {
      final String dir = await engine.filesDir();
      final int stamp = DateTime.now().millisecondsSinceEpoch;
      final File file = File('$dir/exports/recap-$stamp-$tag.srt');
      await file.parent.create(recursive: true);
      final StringBuffer buffer = StringBuffer();
      for (int index = 0; index < cues.length; index++) {
        final SrtCue cue = cues[index];
        buffer.writeln('${index + 1}');
        buffer.writeln('${_srtClock(cue.startMs)} --> ${_srtClock(cue.endMs)}');
        buffer.writeln(cue.text);
        buffer.writeln();
      }
      await file.writeAsString(buffer.toString());
      return file.path;
    } catch (_) {
      return null;
    }
  }

  String _srtClock(int ms) {
    final int safe = ms.clamp(0, 1 << 30);
    final int hours = safe ~/ 3600000;
    final int minutes = (safe ~/ 60000) % 60;
    final int seconds = (safe ~/ 1000) % 60;
    final int millis = safe % 1000;
    return '${hours.toString().padLeft(2, '0')}:'
        '${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')},'
        '${millis.toString().padLeft(3, '0')}';
  }

  Future<void> cancelRender() async {
    await engine.cancelRecap();
    notice = 'Recap ရပ်လိုက်ပါပြီ';
    notifyListeners();
  }

  Future<RecapRenderResult> _renderRecap({
    required String uri,
    required String outputPath,
    required List<RecapRenderSpan> spans,
    required int width,
    required int height,
    required String? narrationPath,
    required int narrationMs,
    required List<String> effects,
    String? animation,
    List<MotionKeyframe>? motion,
  }) {
    return engine.renderRecap(
      videoUri: uri,
      outputPath: outputPath,
      segments: spans
          .map(
            (RecapRenderSpan span) => RecapSegmentInput(
              startMs: span.startMs,
              endMs: span.endMs,
              text: span.text,
            ),
          )
          .toList(growable: false),
      width: width,
      height: height,
      title: title,
      watermark: watermark,
      narrationPath: narrationPath,
      narrationMs: narrationMs,
      musicPath: audioPath,
      musicVolume: musicVolume,
      muteOriginal: muteOriginal,
      fontAsset: font.asset,
      subtitlePosition: subtitlePosition,
      subtitleAlign: subtitleAlign,
      subtitleSize: subtitleSize,
      subtitleMaxLines: subtitleMaxLines,
      backgroundOpacity: backgroundOpacity,
      textColor: textColor,
      titleColor: titleColor,
      titleSize: titleSize,
      backgroundColor: backgroundColor,
      outlineColor: outlineColor,
      sourceWidth: videoWidth,
      sourceHeight: videoHeight,
      sourceHasAudio: videoHasAudio,
      subtitleAnimation: animation ?? subtitleAnimation,
      subtitleX: subtitleX,
      subtitleY: subtitleY,
      subtitleScale: subtitleScale,
      titleX: titleX,
      titleY: titleY,
      titleScale: titleScale,
      watermarkX: watermarkX,
      watermarkY: watermarkY,
      watermarkScale: watermarkScale,
      motionKeyframes: (motion ?? motionKeyframes)
          .map((MotionKeyframe k) => k.toMap())
          .toList(growable: false),
      motionDurationMs: motionDurationMs,
      effectIntensity: effectIntensity,
      effects: effects,
      overlays: overlayProvider?.call() ?? const <Map<String, Object?>>[],
    );
  }

  String _writeRecapSubtitle({
    required String dir,
    required int stamp,
    required double seconds,
  }) {
    final int totalChars = selectedCues.fold<int>(
      1,
      (int sum, SrtCue cue) => sum + cue.text.length,
    );
    final int totalMs = (seconds * 1000).round().clamp(1, 1 << 30);
    final List<SrtCue> timed = <SrtCue>[];
    var index = 1;
    var cursor = 0;
    for (final SrtCue cue in selectedCues) {
      final int duration = (totalMs * cue.text.length / totalChars)
          .round()
          .clamp(1, totalMs);
      final int end = (cursor + duration).clamp(cursor + 1, totalMs);
      timed.add(
        SrtCue(index: index++, startMs: cursor, endMs: end, text: cue.text),
      );
      cursor = end;
    }
    final File file = File(
      '$dir/exports/recap-$stamp.${subtitleFormat.extension}',
    );
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(encodeSubtitle(timed, subtitleFormat, title: title));
    return file.path;
  }

  String _writeJob({
    required String dir,
    required int stamp,
    required String uri,
    required int totalMs,
    required int narrationMs,
    required String? narrationPath,
  }) {
    final RecapResolution size = effectiveResolution;
    final Map<String, Object?> job = <String, Object?>{
      'version': '2.0',
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'video': videoName,
      'videoUri': uri,
      'durationMs': totalMs,
      'width': size.width,
      'height': size.height,
      'voice': studio.voice?.id,
      'prompt': selectedPromptId,
      'effects': selectedEffectIds.toList(growable: false),
      'narration': narrationPath != null,
      'narrationMs': narrationMs,
      'subtitleFormat': subtitleFormat.name,
      'segments': selectedCues
          .map(
            (SrtCue cue) => <String, Object?>{
              'startMs': cue.startMs,
              'endMs': cue.endMs,
              'text': cue.text,
            },
          )
          .toList(growable: false),
    };
    final File file = File('$dir/exports/recap-$stamp.json');
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(job));
    return file.path;
  }

  Future<void> playOutput() async {
    final RecapRenderResult? result = output;
    if (result != null) await engine.playVideo(result.path);
  }

  Future<void> shareOutput() async {
    final RecapRenderResult? result = output;
    if (result != null) await engine.shareFile(result.path);
  }

  Future<List<String>> saveOutput() async {
    final RecapRenderResult? result = output;
    if (result == null) throw StateError('No recap to save');
    final int stamp = DateTime.now().millisecondsSinceEpoch;
    final List<String> saved = <String>[];
    final List<String> failed = <String>[];

    Future<void> saveOne(String? path, String name, String mime) async {
      if (path == null || path.isEmpty) return;
      try {
        saved.add(
          await engine.saveToDownloads(
            path: path,
            displayName: name,
            mimeType: mime,
          ),
        );
      } on Object {
        failed.add(name);
      }
    }

    await saveOne(result.path, 'zero-recap-$stamp.mp4', 'video/mp4');
    final String? srt = srtPath;
    await saveOne(
      srt,
      'zero-recap-$stamp.${subtitleFormat.extension}',
      subtitleFormat.mimeType,
    );
    final String? original = originalSrtPath;
    await saveOne(original, 'zero-recap-$stamp-original.srt', 'application/x-subrip');
    final String? job = jobPath;
    await saveOne(job, 'zero-recap-$stamp.json', 'application/json');

    if (failed.isNotEmpty) {
      notice = saved.isEmpty
          ? 'Downloads သိမ်း၍ မရပါ (${failed.length} ဖိုင်)'
          : '${saved.length} ဖိုင် သိမ်းပြီး · ${failed.length} ဖိုင် မရပါ';
      notifyListeners();
    }
    return saved;
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}

/// One cut in the rendered video: a cue range, or a scene with no subtitle.
class RecapRenderSpan {
  const RecapRenderSpan(this.startMs, this.endMs, this.text);

  final int startMs;
  final int endMs;
  final String text;
}
