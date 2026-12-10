/// Voice Clone state: OpenVoice models, enrolled profiles and rendering.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:record/record.dart';

import 'package:nara_tts/core/platform/nara_method_channel.dart';
import 'package:nara_tts/core/platform/platform_bridge.dart';
import 'package:nara_tts/core/quota/quota_service.dart';
import 'package:nara_tts/features/tts/providers/tts_provider.dart';
import 'package:nara_tts/features/tts/services/nara_frontend.dart';

class CloneController extends ChangeNotifier {
  CloneController({
    required this.studio,
    required this.quota,
    NaraEngine? engine,
    PlatformBridge? bridge,
  })  : engine = engine ?? NaraEngine(),
        _bridge = bridge ?? const PlatformBridge();

  final StudioController studio;
  final QuotaService quota;
  final NaraEngine engine;
  final PlatformBridge _bridge;

  StreamSubscription<EngineEvent>? _subscription;

  bool loading = true;
  bool busy = false;
  bool downloading = false;
  bool modelsReady = false;
  double downloadProgress = 0;
  String? downloadFile;
  int downloadBytesDone = 0;
  int downloadBytesTotal = 0;
  double downloadSpeed = 0;
  int downloadEtaSeconds = 0;
  int _lastBytes = 0;
  int _lastAt = 0;
  String? error;
  String? notice;

  List<CloneProfileInfo> profiles = const <CloneProfileInfo>[];
  String? selectedProfileId;
  String? referencePath;
  String? referenceName;
  List<double>? _destTone;
  final Map<String, List<double>> _sourceTones = <String, List<double>>{};
  RenderResult? output;
  AudioRecorder? _recorder;
  Timer? _recordTimer;
  bool recording = false;
  int recordSeconds = 0;

  bool get canEnroll => modelsReady && referencePath != null && !busy;
  bool get canGenerate =>
      modelsReady &&
      selectedProfileId != null &&
      _destTone != null &&
      studio.hasVoice &&
      !busy;

  Future<void> init() async {
    _subscription ??= engine.events.listen(_onEvent);
    await refresh();
  }

  void _onEvent(EngineEvent event) {
    if (event.type == 'cloneDownload') {
      downloading = true;
      downloadFile = event.file;
      final int total = event.bytesTotal ?? 0;
      final int done = event.done ?? 0;
      downloadBytesDone = done;
      if (total > 0) downloadBytesTotal = total;
      downloadProgress = total > 0 ? (done / total).clamp(0.0, 1.0) : 0;
      final int now = DateTime.now().millisecondsSinceEpoch;
      if (_lastAt > 0 && now - _lastAt >= 250) {
        final double instant = (done - _lastBytes) * 1000 / (now - _lastAt);
        downloadSpeed =
            downloadSpeed == 0 ? instant : downloadSpeed * 0.7 + instant * 0.3;
        _lastBytes = done;
        _lastAt = now;
        final int remaining = downloadBytesTotal - done;
        downloadEtaSeconds =
            downloadSpeed > 1 ? (remaining / downloadSpeed).round() : 0;
      } else if (_lastAt == 0) {
        _lastBytes = done;
        _lastAt = now;
      }
      notifyListeners();
    }
  }

  Future<void> refresh() async {
    try {
      final CloneStatus status = await engine.cloneStatus();
      modelsReady = status.modelsReady;
      profiles = await engine.cloneProfiles();
      if (selectedProfileId == null && profiles.isNotEmpty) {
        selectedProfileId = profiles.first.id;
      }
      if (selectedProfileId != null && _destTone == null) {
        await _loadProfileTone(selectedProfileId!);
      }
      error = null;
    } on Object catch (exception) {
      error = 'Clone အခြေအနေ ဖတ်၍ မရပါ - $exception';
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> downloadModels() async {
    if (downloading) return;
    downloading = true;
    downloadProgress = 0;
    downloadBytesDone = 0;
    downloadBytesTotal = 0;
    downloadSpeed = 0;
    downloadEtaSeconds = 0;
    _lastBytes = 0;
    _lastAt = 0;
    error = null;
    notice = null;
    notifyListeners();
    try {
      await engine.downloadCloneModels();
      await refresh();
      notice = modelsReady ? 'Clone မော်ဒယ်များ အဆင်သင့်' : null;
    } on Object catch (exception) {
      error = 'Clone မော်ဒယ် ဒေါင်းလုပ် မရပါ - $exception';
    } finally {
      downloading = false;
      notifyListeners();
    }
  }

  Future<void> startRecording() async {
    if (recording || busy) return;
    _recorder ??= AudioRecorder();
    if (!await _recorder!.hasPermission()) {
      error = 'မိုက်ခရိုဖုန် ခွင့်ပြုချက် လိုအပ်ပါသည်။';
      notifyListeners();
      return;
    }
    try {
      final String dir = await engine.filesDir();
      final Directory refs = Directory('$dir/clone_refs');
      await refs.create(recursive: true);
      final String path =
          '${refs.path}/record-${DateTime.now().millisecondsSinceEpoch}.wav';
      await _recorder!.start(
        const RecordConfig(
          encoder: AudioEncoder.wav,
          sampleRate: 24000,
          numChannels: 1,
          bitRate: 256000,
        ),
        path: path,
      );
      recording = true;
      recordSeconds = 0;
      error = null;
      notice = null;
      _recordTimer?.cancel();
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (Timer timer) {
        recordSeconds++;
        if (recordSeconds >= 30) {
          stopRecording();
        } else {
          notifyListeners();
        }
      });
      notifyListeners();
    } on Object catch (exception) {
      recording = false;
      error = 'အသံ ဖမ်းယူ၍ မရပါ - $exception';
      notifyListeners();
    }
  }

  Future<void> stopRecording() async {
    if (!recording) return;
    _recordTimer?.cancel();
    _recordTimer = null;
    recording = false;
    try {
      final String? path = await _recorder?.stop();
      if (path != null && path.isNotEmpty) {
        referencePath = path;
        referenceName = 'Recorded reference (${recordSeconds}s)';
        notice = 'Reference အသံ ဖမ်းယူပြီးပါပြီ (${recordSeconds}s)';
      }
    } on Object catch (exception) {
      error = 'အသံ သိမ်း၍ မရပါ - $exception';
    }
    notifyListeners();
  }

  Future<void> pickReference() async {
    final PickedWavFile? file = await _bridge.pickWavFile();
    if (file == null) return;
    referencePath = file.path;
    referenceName = file.name;
    error = null;
    notifyListeners();
  }

  Future<void> enroll({required String name}) async {
    final String? path = referencePath;
    if (path == null) {
      error = 'Reference WAV ရွေးပါ။';
      notifyListeners();
      return;
    }
    if (!modelsReady) {
      error = 'Clone မော်ဒယ်များ အရင်ဒေါင်းလုပ်ပါ။';
      notifyListeners();
      return;
    }
    busy = true;
    error = null;
    notice = null;
    notifyListeners();
    try {
      final CloneProfileInfo profile = await engine.enrollClone(
        path: path,
        name: name.trim().isEmpty ? 'My voice' : name.trim(),
      );
      _destTone = await engine.enrollTone(path);
      selectedProfileId = profile.id;
      await refresh();
      notice = 'အသံ မှတ်သားပြီး — ${profile.name}';
    } on Object catch (exception) {
      error = 'အသံ မှတ်သား၍ မရပါ - $exception';
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> selectProfile(String id) async {
    if (busy) return;
    selectedProfileId = id;
    _destTone = null;
    notifyListeners();
    await _loadProfileTone(id);
    notifyListeners();
  }

  Future<void> _loadProfileTone(String id) async {
    for (final CloneProfileInfo profile in profiles) {
      if (profile.id != id) continue;
      final String? reference = profile.reference;
      if (reference == null || reference.isEmpty) return;
      try {
        _destTone = await engine.enrollTone(reference);
      } on Object catch (exception) {
        error = 'Profile အသံ ဖတ်၍ မရပါ - $exception';
      }
      return;
    }
  }

  Future<void> deleteProfile(String id) async {
    try {
      await engine.deleteClone(id);
      if (selectedProfileId == id) {
        selectedProfileId = null;
        _destTone = null;
      }
      await refresh();
      notice = 'Profile ဖျက်ပြီး';
    } on Object catch (exception) {
      error = 'Profile ဖျက်၍ မရပါ - $exception';
    }
    notifyListeners();
  }

  Future<void> generate(String text) async {
    final String trimmed = text.trim();
    if (trimmed.isEmpty) {
      error = 'စာသား ထည့်ပါ။';
      notifyListeners();
      return;
    }
    if (!studio.hasVoice) {
      error = 'TTS အသံတစ်ခု အရင်ရွေးပါ။';
      notifyListeners();
      return;
    }
    final String? profileId = selectedProfileId;
    final List<double>? destTone = _destTone;
    if (profileId == null || destTone == null) {
      error = 'Reference အသံကို အရင်မှတ်သားပါ။';
      notifyListeners();
      return;
    }
    if (!modelsReady) {
      error = 'Clone မော်ဒယ်များ အရင်ဒေါင်းလုပ်ပါ။';
      notifyListeners();
      return;
    }
    busy = true;
    error = null;
    notice = null;
    output = null;
    notifyListeners();
    try {
      final List<PlannedChunk> planned = studio.planText(trimmed);
      if (planned.isEmpty) throw StateError('စာသားကို အသံအဖြစ် ခွဲ၍ မရပါ');
      final QuotaResult allowed = await quota.consume(
        QuotaFeature.clone,
        dedupeKey: '$profileId:${trimmed.hashCode}',
      );
      if (!allowed.allowed) throw const QuotaExceededException();
      final List<double> srcTone = await _sourceTone();
      final String dir = await engine.filesDir();
      final String path =
          '$dir/exports/clone-${DateTime.now().millisecondsSinceEpoch}.wav';
      output = await engine.renderCloneWav(
        chunks: planned
            .map((PlannedChunk c) => EncodedChunk(
                  tokens: c.tokens,
                  styleIndex: c.styleIndex,
                ))
            .toList(growable: false),
        srcTone: srcTone,
        destTone: destTone,
        path: path,
        speed: 1.0,
      );
      await engine.playFile(output!.path);
      notice = 'ပုံတူအသံ အဆင်သင့် · ${output!.seconds.toStringAsFixed(1)}s';
    } on QuotaExceededException {
      error = 'အခမဲ့ အသုံးပြုခွင့် ကုန်ပါပြီ။ Admin ကို ဆက်သွယ်ပါ။';
    } on Object catch (exception) {
      error = 'ပုံတူအသံ ထုတ်၍ မရပါ - $exception';
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<List<double>> _sourceTone() async {
    final String? voiceId = studio.voice?.id;
    if (voiceId == null) throw StateError('TTS အသံ ရွေးမထားပါ');
    final List<double>? cached = _sourceTones[voiceId];
    if (cached != null) return cached;
    final List<PlannedChunk> planned =
        studio.planText('မင်္ဂလာပါ။ ဒီအသံက နားထောင်ကောင်းပါတယ်။');
    if (planned.isEmpty) throw StateError('Calibration စာသား မရပါ');
    final String dir = await engine.filesDir();
    final String path = '$dir/clone_refs/calibration-$voiceId.wav';
    await engine.renderWav(
      chunks: planned
          .map((PlannedChunk c) => EncodedChunk(
                tokens: c.tokens,
                styleIndex: c.styleIndex,
              ))
          .toList(growable: false),
      path: path,
      speed: 1.0,
    );
    final List<double> tone = await engine.enrollTone(path);
    _sourceTones[voiceId] = tone;
    return tone;
  }

  Future<void> playOutput() async {
    final RenderResult? result = output;
    if (result != null) await engine.playFile(result.path);
  }

  Future<String> saveOutput() async {
    final RenderResult? result = output;
    if (result == null) throw StateError('No cloned audio to save');
    return engine.saveToDownloads(
      path: result.path,
      displayName: 'zero-recap-clone-${DateTime.now().millisecondsSinceEpoch}.wav',
      mimeType: 'audio/wav',
    );
  }

  @override
  void dispose() {
    _recordTimer?.cancel();
    _recorder?.dispose();
    _subscription?.cancel();
    super.dispose();
  }
}
