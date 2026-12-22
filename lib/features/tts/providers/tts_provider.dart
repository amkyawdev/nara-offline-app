/// App state: which voice is loaded, what is being spoken, and the model
/// download queue.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'package:nara_tts/core/platform/nara_method_channel.dart';
import 'package:nara_tts/core/platform/platform_bridge.dart';
import 'package:nara_tts/core/storage/voice_store.dart';
import 'package:nara_tts/features/tts/models/history_entry.dart';
import 'package:nara_tts/core/utils/srt_parser.dart';
import 'package:nara_tts/features/tts/services/nara_frontend.dart';
import 'package:nara_tts/shared/models/voice_metadata.dart';
import 'package:nara_tts/shared/models/voices.dart';

class StudioController extends ChangeNotifier {
  StudioController({NaraEngine? engine}) : engine = engine ?? NaraEngine();

  final NaraEngine engine;
  late final VoiceStore store = VoiceStore(engine);
  final PlatformBridge _bridge = const PlatformBridge();

  StreamSubscription<EngineEvent>? _subscription;
  NaraFrontend? _frontend;
  NaraTextPlanner? _planner;

  bool initialising = true;
  String? error;
  String? notice;
  String? warnings;

  List<InstalledVoice> installed = <InstalledVoice>[];
  NaraVoice? voice;
  NaraVoiceMetadata? metadata;
  List<PlannedChunk> planned = <PlannedChunk>[];
  List<SrtCue> srtCues = <SrtCue>[];
  List<PlannedSrtCue> srtPlanned = <PlannedSrtCue>[];

  bool get hasSrt => srtCues.isNotEmpty;

  String text = '';
  double speed = 1.0;

  /// Speed slider bounds shared by the Studio UI.
  static const double minSpeed = 0.6;
  static const double maxSpeed = 1.6;
  static const int speedDivisions = 20;

  /// Treat each imported/typed line as its own sentence.
  bool splitLines = false;
  String? importedName;
  String? lastPublicPath;

  bool speaking = false;
  bool preparing = false;
  bool rendering = false;
  int chunkIndex = 0;
  int chunkTotal = 0;
  String? lastExportPath;
  String? lastMp3Path;

  String? downloadingVoiceId;
  double downloadProgress = 0;
  int downloadBytesReceived = 0;
  int downloadBytesTotal = 0;
  double downloadSpeed = 0;
  int downloadEtaSeconds = 0;
  bool _cancelDownload = false;
  int _lastProgressBytes = 0;
  int _lastProgressAt = 0;
  final Set<String> _verifiedVoices = <String>{};

  final List<HistoryEntry> history = <HistoryEntry>[];

  bool get hasVoice => voice != null && metadata != null;

  NaraVoice? get maleVoice {
    for (final InstalledVoice item in installed) {
      if (item.voice.gender == NaraVoiceGender.male) return item.voice;
    }
    return null;
  }

  NaraVoice? get femaleVoice {
    for (final InstalledVoice item in installed) {
      if (item.voice.gender == NaraVoiceGender.female) return item.voice;
    }
    return null;
  }

  Future<String> voiceDirectory(NaraVoice target) => store.directoryFor(target);

  /// Plans [text] with another installed voice (used for male/female narration).
  Future<List<PlannedChunk>> planTextForVoice(
    NaraVoice target,
    String text,
  ) async {
    final NaraFrontend? frontend = _frontend;
    if (frontend == null) return const <PlannedChunk>[];
    final String dir = await store.directoryFor(target);
    final File file = File('$dir/voice.json');
    if (!await file.exists()) return const <PlannedChunk>[];
    final NaraVoiceMetadata parsed = NaraVoiceMetadata.fromJsonString(
      await file.readAsString(),
    );
    return NaraTextPlanner(metadata: parsed, frontend: frontend).plan(text);
  }

  bool get busy => speaking || preparing || rendering;
  bool get canSpeak => hasVoice && text.trim().isNotEmpty && !busy;

  /// Compact diagnostics for support: voice id, token count, style and the
  /// first chunk's phoneme string.
  String get debugInfo {
    final PlannedChunk? first = planned.isEmpty ? null : planned.first;
    return <String>[
      'voice=${voice?.id ?? 'none'}',
      'chunks=${planned.length}',
      'srt=${srtCues.length}',
      'cue0=${srtCues.isEmpty ? '' : '${srtCues.first.startMs}ms ${srtCues.first.text}'}',
      'tokens=${first?.tokenCount ?? 0}',
      'style=${first?.styleIndex ?? -1}',
      'phonemes=${first?.phonemes ?? ''}',
    ].join('\n');
  }

  Future<void> initialise() async {
    try {
      _subscription ??= engine.events.listen(_onEngineEvent);
      final String lexicon = await rootBundle.loadString(
        'assets/data/lexicon_exceptions.tsv',
      );
      final String mined = await rootBundle.loadString(
        'assets/data/mined_rules.tsv',
      );
      final String cmudict = await rootBundle.loadString(
        'assets/data/english_cmudict.tsv',
      );
      _frontend = NaraFrontend(
        lexiconTsv: lexicon,
        minedTsv: mined,
        cmudictTsv: cmudict,
      );
      installed = await store.installed();
      if (installed.isNotEmpty) {
        final String? savedVoiceId = await _bridge.selectedVoiceId();
        NaraVoice target = installed.first.voice;
        if (savedVoiceId != null) {
          for (final InstalledVoice item in installed) {
            if (item.voice.id == savedVoiceId) {
              target = item.voice;
              break;
            }
          }
        }
        await selectVoice(target);
      }
    } on Object catch (exception) {
      error = 'အက်ပ် စတင်၍ မရပါ - $exception';
    } finally {
      initialising = false;
      notifyListeners();
    }
  }

  void _onEngineEvent(EngineEvent event) {
    switch (event.type) {
      case 'state':
        switch (event.state) {
          case 'preparing':
            preparing = true;
            speaking = false;
          case 'speaking':
            preparing = false;
            speaking = true;
          case 'done':
          case 'stopped':
            preparing = false;
            speaking = false;
          case 'error':
            preparing = false;
            speaking = false;
            notice = event.message ?? 'အသံထွက် မအောင်မြင်ပါ';
        }
      case 'progress':
        chunkIndex = event.index ?? chunkIndex;
        chunkTotal = event.total ?? chunkTotal;
    }
    notifyListeners();
  }

  void setText(String value) {
    text = value;
    srtCues = value.contains('-->') ? _parseSrtCues(value) : <SrtCue>[];
    _replan();
    notifyListeners();
  }

  /// Plans text with the current voice for another feature (Voice Clone or
  /// Recap) without touching the studio editor state.
  List<PlannedChunk> planText(String value) {
    final NaraTextPlanner? planner = _planner;
    if (planner == null) return const <PlannedChunk>[];
    try {
      return planner.plan(value);
    } on Object {
      return const <PlannedChunk>[];
    }
  }

  void setSpeed(double value) {
    speed = value;
    notifyListeners();
  }

  void _replan() {
    if (_planner == null) {
      planned = <PlannedChunk>[];
      srtPlanned = <PlannedSrtCue>[];
      warnings = null;
      return;
    }
    if (srtCues.isNotEmpty) {
      final List<PlannedSrtCue> next = <PlannedSrtCue>[];
      final List<PlannedChunk> flat = <PlannedChunk>[];
      try {
        for (final SrtCue cue in srtCues) {
          final List<PlannedChunk> chunks = _planner!.plan(cue.text);
          if (chunks.isEmpty) continue;
          next.add(
            PlannedSrtCue(
              startMs: cue.startMs,
              endMs: cue.endMs,
              text: cue.text,
              chunks: chunks,
            ),
          );
          flat.addAll(chunks);
        }
        srtPlanned = next;
        planned = flat;
        warnings = null;
      } on Object catch (exception) {
        srtPlanned = <PlannedSrtCue>[];
        planned = <PlannedChunk>[];
        warnings = null;
        error = 'SRT စာသား ခွဲခြမ်း၍ မရပါ - $exception';
      }
      return;
    }
    srtPlanned = <PlannedSrtCue>[];
    final String prepared = _preparedText();
    if (prepared.trim().isEmpty) {
      planned = <PlannedChunk>[];
      warnings = null;
      return;
    }
    try {
      // Match synthesize.py: do not shorten the first chunk. The 24-character
      // shortcut changes the style vector and makes the voice differ from the
      // model.
      planned = _planner!.plan(prepared);
      final List<String> rejected = _frontend!.rejectedSyllables(prepared);
      warnings = rejected
          .take(6)
          .map((String s) => s.isEmpty ? '?' : s)
          .join(' · ');
      if (warnings != null && warnings!.isEmpty) warnings = null;
    } on Object catch (exception) {
      planned = <PlannedChunk>[];
      warnings = null;
      error = 'စာသား ခွဲခြမ်း၍ မရပါ - $exception';
    }
  }

  String _preparedText() {
    if (!splitLines) return text;
    return text
        .split('\n')
        .map((String line) {
          final String trimmed = line.trim();
          if (trimmed.isEmpty) return '';
          return _ensureSentenceEnd(trimmed);
        })
        .join('\n');
  }

  String _ensureSentenceEnd(String value) {
    if (value.isEmpty) return value;
    if (RegExp(r'[။.!?…]$').hasMatch(value)) return value;
    return '$value။';
  }

  void setSplitLines(bool value) {
    if (splitLines == value) return;
    splitLines = value;
    _replan();
    notifyListeners();
  }

  /// Pick a .srt or .txt file and load it into the editor.
  Future<void> importTextFile() async {
    if (busy) return;
    final PickedTextFile? file = await _bridge.pickTextFile();
    if (file == null) return;
    final String lower = file.name.toLowerCase();
    final bool isSrt = lower.endsWith('.srt') || file.content.contains('-->');
    final String normalized = _normalizeText(file.content);
    text = normalized;
    importedName = file.name;
    srtCues = isSrt ? _parseSrtCues(normalized) : <SrtCue>[];
    splitLines = false;
    _replan();
    notice = 'ဖိုင် တင်ပြီး — ${file.name}';
    notifyListeners();
  }

  String _normalizeText(String raw) => raw
      .replaceFirst('\uFEFF', '')
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .trim();

  /// Parse SRT cues with the shared line-scanner (tolerates files that omit
  /// the blank line between cues).
  List<SrtCue> _parseSrtCues(String raw) => parseSrtCues(raw);

  Future<void> selectVoice(NaraVoice next) async {
    final String dir = await store.directoryFor(next);
    final File metadataFile = File('$dir/voice.json');
    if (!await metadataFile.exists()) {
      notice = 'အသံဖိုင် မတွေ့ပါ။ ပြန်လည် ဒေါင်းလုပ်ပါ။';
      notifyListeners();
      return;
    }
    preparing = true;
    notifyListeners();
    try {
      if (!_verifiedVoices.contains(next.id)) {
        final bool valid = await store.verify(next);
        if (!valid) {
          await store.delete(next);
          installed = await store.installed();
          notice =
              '${next.name} အသံဖိုင် မမှန်ပါ။ ဖျက်ပြီး ပြန် download လုပ်ပါ။';
          return;
        }
        _verifiedVoices.add(next.id);
      }
      final NaraVoiceMetadata parsed = NaraVoiceMetadata.fromJsonString(
        await metadataFile.readAsString(),
      );
      await engine.loadVoice(dir);
      metadata = parsed;
      voice = next;
      await _bridge.saveSelectedVoiceId(next.id);
      _planner = NaraTextPlanner(metadata: parsed, frontend: _frontend!);
      _replan();
    } on Object catch (exception) {
      notice = 'အသံ ဖွင့်၍ မရပါ - $exception';
    } finally {
      preparing = false;
      notifyListeners();
    }
  }

  /// Select a voice, speak a short sample and keep the voice active.
  Future<void> previewVoice(NaraVoice next) async {
    if (busy) return;
    await selectVoice(next);
    if (voice?.id != next.id) return;
    setText('မင်္ဂလာပါ။ ကျွန်တော်က ${next.myanmarName} ဖြစ်ပါတယ်။');
    await play();
  }

  Future<void> play() async {
    if (!canSpeak) return;
    if (srtPlanned.isNotEmpty) {
      final List<TimelineCue> timeline = _timelineCues();
      if (timeline.isEmpty) {
        notice = 'ဖတ်ပြရန် SRT စာသား မတွေ့ပါ';
        notifyListeners();
        return;
      }
      chunkIndex = 0;
      chunkTotal = timeline.length;
      preparing = true;
      notifyListeners();
      try {
        await engine.speakTimeline(timeline);
        final String historyText = srtPlanned
            .map((PlannedSrtCue cue) => cue.text)
            .join(' ');
        if (!history.any((HistoryEntry e) => e.text == historyText)) {
          history.insert(
            0,
            HistoryEntry(text: historyText, at: DateTime.now()),
          );
          if (history.length > 8) history.removeLast();
        }
      } on Object catch (exception) {
        preparing = false;
        notice = 'အသံထွက်၍ မရပါ - $exception';
      }
      notifyListeners();
      return;
    }
    final List<EncodedChunk> chunks = planned
        .map(
          (PlannedChunk chunk) =>
              EncodedChunk(tokens: chunk.tokens, styleIndex: chunk.styleIndex),
        )
        .toList();
    if (chunks.isEmpty) {
      notice = 'ဖတ်ပြရန် စာသား မတွေ့ပါ';
      notifyListeners();
      return;
    }
    chunkIndex = 0;
    chunkTotal = chunks.length;
    preparing = true;
    notifyListeners();
    try {
      await engine.speak(chunks, speed: speed);
      if (!history.any((HistoryEntry e) => e.text == text.trim())) {
        history.insert(0, HistoryEntry(text: text.trim(), at: DateTime.now()));
        if (history.length > 8) history.removeLast();
      }
    } on Object catch (exception) {
      preparing = false;
      notice = 'အသံထွက်၍ မရပါ - $exception';
    }
    notifyListeners();
  }

  List<TimelineCue> _timelineCues() => srtPlanned
      .map(
        (PlannedSrtCue cue) => TimelineCue(
          startMs: cue.startMs,
          chunks: cue.chunks
              .map(
                (PlannedChunk chunk) => EncodedChunk(
                  tokens: chunk.tokens,
                  styleIndex: chunk.styleIndex,
                ),
              )
              .toList(),
        ),
      )
      .toList();

  Future<void> stop() async {
    try {
      await engine.stop();
    } on Object catch (_) {
      // Stopping a finished utterance is not an error.
    }
    speaking = false;
    preparing = false;
    notifyListeners();
  }

  /// Render at the model's natural speed (1.00x), copy to Downloads and share.
  Future<void> exportAudio() async {
    if (!hasVoice || text.trim().isEmpty || rendering) return;
    rendering = true;
    notifyListeners();
    try {
      final List<EncodedChunk> chunks = planned
          .map(
            (PlannedChunk chunk) => EncodedChunk(
              tokens: chunk.tokens,
              styleIndex: chunk.styleIndex,
            ),
          )
          .toList();
      final String dir = await engine.filesDir();
      final DateTime now = DateTime.now();
      final String stamp =
          '${now.year}${_two(now.month)}${_two(now.day)}'
          '-${_two(now.hour)}${_two(now.minute)}${_two(now.second)}';
      final String voiceSlug = _slug(voice?.name ?? 'voice');
      final String voiceLabel = voice?.name ?? '—';
      final RenderResult result = await engine.renderWav(
        chunks: chunks,
        path: '$dir/exports/nara-$voiceSlug-$stamp.wav',
        speed: 1.0,
      );
      lastExportPath = result.path;
      lastMp3Path = null;
      String publicPath = result.path;
      try {
        publicPath = await engine.saveToDownloads(
          path: result.path,
          displayName: result.path.split('/').last,
          mimeType: 'audio/wav',
        );
      } on Object catch (exception) {
        publicPath = '${result.path} (Downloads သိမ်းမရ - $exception)';
      }
      lastPublicPath = publicPath;
      notice =
          'WAV ဖိုင် သိမ်းပြီး ($voiceLabel) — $publicPath '
          '(${result.seconds.toStringAsFixed(1)} စက္ကန့်)';
      await engine.shareFile(result.path);
    } on Object catch (exception) {
      notice = 'အသံဖိုင် သိမ်း၍ မရပါ - $exception';
    } finally {
      rendering = false;
      notifyListeners();
    }
  }

  /// Render at the model's natural speed (1.00x) to a 128 kbps MP3, copy it to
  /// Downloads and open the share sheet.
  Future<void> exportMp3() async {
    if (!hasVoice || text.trim().isEmpty || rendering) return;
    rendering = true;
    notifyListeners();
    try {
      final List<EncodedChunk> chunks = planned
          .map(
            (PlannedChunk chunk) => EncodedChunk(
              tokens: chunk.tokens,
              styleIndex: chunk.styleIndex,
            ),
          )
          .toList();
      final String dir = await engine.filesDir();
      final DateTime now = DateTime.now();
      final String stamp =
          '${now.year}${_two(now.month)}${_two(now.day)}'
          '-${_two(now.hour)}${_two(now.minute)}${_two(now.second)}';
      final String voiceSlug = _slug(voice?.name ?? 'voice');
      final String voiceLabel = voice?.name ?? '—';
      final RenderResult result = await engine.renderMp3(
        chunks: chunks,
        path: '$dir/exports/nara-$voiceSlug-$stamp.mp3',
        speed: 1.0,
      );
      lastExportPath = result.path;
      lastMp3Path = null;
      String publicPath = result.path;
      try {
        publicPath = await engine.saveToDownloads(
          path: result.path,
          displayName: result.path.split('/').last,
          mimeType: 'audio/mpeg',
        );
      } on Object catch (exception) {
        publicPath = '${result.path} (Downloads သိမ်းမရ - $exception)';
      }
      lastPublicPath = publicPath;
      notice =
          'MP3 (128 kbps) ဖိုင် သိမ်းပြီး ($voiceLabel) — $publicPath '
          '(${result.seconds.toStringAsFixed(1)} စက္ကန့်)';
      await engine.shareFile(result.path);
    } on Object catch (exception) {
      notice = 'MP3 ဖိုင် သိမ်း၍ မရပါ - $exception';
    } finally {
      rendering = false;
      notifyListeners();
    }
  }

  /// Render the original PCM once to a lossless WAV and an MP3 from the same
  /// FloatArray, so the two files can be compared directly.
  Future<void> exportBoth() async {
    if (!hasVoice || text.trim().isEmpty || rendering) return;
    rendering = true;
    notifyListeners();
    try {
      final String dir = await engine.filesDir();
      final DateTime now = DateTime.now();
      final String stamp =
          '${now.year}${_two(now.month)}${_two(now.day)}'
          '-${_two(now.hour)}${_two(now.minute)}${_two(now.second)}';
      final String voiceSlug = _slug(voice?.name ?? 'voice');
      final String voiceLabel = voice?.name ?? '—';
      final RenderBothResult result;
      if (srtPlanned.isNotEmpty) {
        result = await engine.renderTimelineBoth(
          cues: _timelineCues(),
          wavPath: '$dir/exports/nara-$voiceSlug-$stamp.wav',
          mp3Path: '$dir/exports/nara-$voiceSlug-$stamp.mp3',
        );
      } else {
        final List<EncodedChunk> chunks = planned
            .map(
              (PlannedChunk chunk) => EncodedChunk(
                tokens: chunk.tokens,
                styleIndex: chunk.styleIndex,
              ),
            )
            .toList();
        result = await engine.renderBoth(
          chunks: chunks,
          wavPath: '$dir/exports/nara-$voiceSlug-$stamp.wav',
          mp3Path: '$dir/exports/nara-$voiceSlug-$stamp.mp3',
          speed: 1.0,
        );
      }
      lastExportPath = result.wavPath;
      lastMp3Path = result.mp3Path;
      // Each file is saved on its own: a WAV failure must not block the MP3.
      final String? wavSaved = await _saveOne(result.wavPath, 'audio/wav');
      final String? mp3Saved = await _saveOne(result.mp3Path, 'audio/mpeg');
      final bool wavOk = wavSaved != null;
      final bool mp3Ok = mp3Saved != null;
      final String wavPublic = wavSaved ?? 'မသိမ်းရသေးပါ';
      final String mp3Public = mp3Saved ?? 'မသိမ်းရသေးပါ';
      if (!wavOk || !mp3Ok) {
        try {
          await engine.shareFile(result.wavPath);
        } on Object catch (_) {
          // The player/download buttons remain available.
        }
      }
      lastPublicPath = 'WAV: $wavPublic\nMP3: $mp3Public';
      notice = wavOk && mp3Ok
          ? 'WAV + MP3 သိမ်းပြီး ($voiceLabel) — '
                '${result.seconds.toStringAsFixed(1)} စက္ကန့်'
          : 'တစ်ဖိုင် သိမ်းမရပါ · Share sheet ဖွင့်ထားသည်';
    } on Object catch (exception) {
      notice = 'WAV + MP3 သိမ်း၍ မရပါ - $exception';
    } finally {
      rendering = false;
      notifyListeners();
    }
  }

  /// Re-save the last generated files without consuming quota or re-rendering.
  Future<void> saveExisting() async {
    final String? wav = lastExportPath;
    final String? mp3 = lastMp3Path;
    if (wav == null && mp3 == null) {
      notice = 'သိမ်းရန် ဖိုင် မရှိသေးပါ။ အရင် ထုတ်ပါ။';
      notifyListeners();
      return;
    }
    final List<String> saved = <String>[];
    final List<String> failed = <String>[];
    if (wav != null) {
      final bool isWav = wav.toLowerCase().endsWith('.wav');
      final String? path = await _saveOne(
        wav,
        isWav ? 'audio/wav' : 'audio/mpeg',
      );
      (path == null ? failed : saved).add(path ?? wav);
    }
    if (mp3 != null) {
      final String? path = await _saveOne(mp3, 'audio/mpeg');
      (path == null ? failed : saved).add(path ?? mp3);
    }
    if (saved.isNotEmpty) lastPublicPath = saved.join('\n');
    notice = failed.isEmpty
        ? 'ဖိုင်များ Downloads သို့ သိမ်းပြီး'
        : saved.isEmpty
        ? 'Downloads သိမ်း၍ မရပါ · Share မှ သိမ်းပါ'
        : 'တစ်ဖိုင် သိမ်းပြီး · တစ်ဖိုင် မရပါ';
    notifyListeners();
  }

  /// Saves one file and returns its public path, or null on failure.
  Future<String?> _saveOne(String path, String mimeType) async {
    try {
      return await engine.saveToDownloads(
        path: path,
        displayName: path.split('/').last,
        mimeType: mimeType,
      );
    } on Object {
      return null;
    }
  }

  Future<void> shareLast() async {
    final String? path = lastExportPath;
    if (path != null) await engine.shareFile(path);
  }

  Future<void> downloadVoice(NaraVoice next) async {
    if (downloadingVoiceId != null) return;
    downloadingVoiceId = next.id;
    downloadProgress = 0;
    downloadBytesReceived = 0;
    downloadBytesTotal = NaraVoice.downloadBytes;
    downloadSpeed = 0;
    downloadEtaSeconds = 0;
    _lastProgressBytes = 0;
    _lastProgressAt = 0;
    _cancelDownload = false;
    notice = null;
    notifyListeners();
    try {
      await store.download(
        next,
        onProgress: (VoiceDownloadProgress progress) {
          downloadProgress = progress.fraction.clamp(0, 1);
          downloadBytesReceived = progress.receivedBytes;
          if (progress.totalBytes > 0) downloadBytesTotal = progress.totalBytes;
          final int now = DateTime.now().millisecondsSinceEpoch;
          if (_lastProgressAt > 0) {
            final int dt = now - _lastProgressAt;
            if (dt >= 250) {
              final double instant =
                  (progress.receivedBytes - _lastProgressBytes) * 1000 / dt;
              downloadSpeed = downloadSpeed == 0
                  ? instant
                  : downloadSpeed * 0.7 + instant * 0.3;
              _lastProgressBytes = progress.receivedBytes;
              _lastProgressAt = now;
              final int remaining = downloadBytesTotal - progress.receivedBytes;
              downloadEtaSeconds = downloadSpeed > 1
                  ? (remaining / downloadSpeed).round()
                  : 0;
            }
          } else {
            _lastProgressBytes = progress.receivedBytes;
            _lastProgressAt = now;
          }
          notifyListeners();
        },
        isCancelled: () => _cancelDownload,
      );
      installed = await store.installed();
      _verifiedVoices.add(next.id);
      await selectVoice(next);
    } on Object catch (exception) {
      notice = 'ဒေါင်းလုပ် မအောင်မြင်ပါ - $exception';
    } finally {
      downloadingVoiceId = null;
      downloadProgress = 0;
      downloadSpeed = 0;
      downloadEtaSeconds = 0;
      notifyListeners();
    }
  }

  void cancelDownload() {
    _cancelDownload = true;
    notifyListeners();
  }

  Future<void> deleteVoice(NaraVoice target) async {
    try {
      await store.delete(target);
      _verifiedVoices.remove(target.id);
      installed = await store.installed();
      if (voice?.id == target.id) {
        voice = null;
        metadata = null;
        _planner = null;
        planned = <PlannedChunk>[];
      }
      notice = '${target.name} အသံကို ဖျက်ပြီးပါပြီ';
    } on Object catch (exception) {
      notice = 'ဖျက်၍ မရပါ - $exception';
    }
    notifyListeners();
  }

  void clearText() {
    text = '';
    importedName = null;
    srtCues = <SrtCue>[];
    srtPlanned = <PlannedSrtCue>[];
    planned = <PlannedChunk>[];
    warnings = null;
    notifyListeners();
  }

  void useSample(String sample) {
    importedName = null;
    srtCues = <SrtCue>[];
    srtPlanned = <PlannedSrtCue>[];
    setText(sample);
  }

  void consumeNotice() {
    notice = null;
    error = null;
  }

  String _two(int value) => value.toString().padLeft(2, '0');

  String _slug(String value) {
    final String slug = value.toLowerCase().replaceAll(
      RegExp(r'[^a-z0-9]+'),
      '-',
    );
    return slug.replaceAll(RegExp(r'^-+|-+$'), '');
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
