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

  String text = '';
  double speed = 1.0;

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

  String? downloadingVoiceId;
  double downloadProgress = 0;
  bool _cancelDownload = false;
  final Set<String> _verifiedVoices = <String>{};

  final List<String> history = <String>[];

  bool get hasVoice => voice != null && metadata != null;
  bool get busy => speaking || preparing || rendering;
  bool get canSpeak => hasVoice && text.trim().isNotEmpty && !busy;

  /// Compact diagnostics for support: voice id, token count, style and the
  /// first chunk's phoneme string.
  String get debugInfo {
    final PlannedChunk? first = planned.isEmpty ? null : planned.first;
    return <String>[
      'voice=${voice?.id ?? 'none'}',
      'chunks=${planned.length}',
      'tokens=${first?.tokenCount ?? 0}',
      'style=${first?.styleIndex ?? -1}',
      'phonemes=${first?.phonemes ?? ''}',
    ].join('\n');
  }

  Future<void> initialise() async {
    try {
      _subscription ??= engine.events.listen(_onEngineEvent);
      final String lexicon =
          await rootBundle.loadString('assets/data/lexicon_exceptions.tsv');
      final String mined =
          await rootBundle.loadString('assets/data/mined_rules.tsv');
      _frontend = NaraFrontend(lexiconTsv: lexicon, minedTsv: mined);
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
    _replan();
    notifyListeners();
  }

  void setSpeed(double value) {
    speed = value;
    notifyListeners();
  }

  void _replan() {
    final String prepared = _preparedText();
    if (_planner == null || prepared.trim().isEmpty) {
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
    return text.split('\n').map((String line) {
      final String trimmed = line.trim();
      if (trimmed.isEmpty) return '';
      return _ensureSentenceEnd(trimmed);
    }).join('\n');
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
    text = isSrt ? _parseSrt(file.content) : _normalizeText(file.content);
    importedName = file.name;
    splitLines = isSrt;
    _replan();
    notice = 'ဖိုင် တင်ပြီး — ${file.name}';
    notifyListeners();
  }

  String _normalizeText(String raw) => raw
      .replaceFirst('\uFEFF', '')
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .trim();

  /// Keep only the dialogue lines of an SRT file, one cue per line.
  String _parseSrt(String raw) {
    final String normalized = _normalizeText(raw);
    final List<String> cues = <String>[];
    for (final String block in normalized.split(RegExp(r'\n{2,}'))) {
      final List<String> lines = block
          .split('\n')
          .map((String line) => line.trim())
          .where((String line) => line.isNotEmpty)
          .toList();
      if (lines.isEmpty) continue;
      var start = 0;
      if (RegExp(r'^\d+$').hasMatch(lines[0])) start = 1;
      if (start < lines.length && lines[start].contains('-->')) start += 1;
      final String cue = lines.sublist(start).join(' ').trim();
      if (cue.isNotEmpty) cues.add(cue);
    }
    return cues.join('\n');
  }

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
          notice = '${next.name} အသံဖိုင် မမှန်ပါ။ ဖျက်ပြီး ပြန် download လုပ်ပါ။';
          return;
        }
        _verifiedVoices.add(next.id);
      }
      final NaraVoiceMetadata parsed =
          NaraVoiceMetadata.fromJsonString(await metadataFile.readAsString());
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
    final List<EncodedChunk> chunks = planned
        .map((PlannedChunk chunk) => EncodedChunk(
              tokens: chunk.tokens,
              styleIndex: chunk.styleIndex,
            ))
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
      if (!history.contains(text.trim())) {
        history.insert(0, text.trim());
        if (history.length > 8) history.removeLast();
      }
    } on Object catch (exception) {
      preparing = false;
      notice = 'အသံထွက်၍ မရပါ - $exception';
    }
    notifyListeners();
  }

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
          .map((PlannedChunk chunk) => EncodedChunk(
                tokens: chunk.tokens,
                styleIndex: chunk.styleIndex,
              ))
          .toList();
      final String dir = await engine.filesDir();
      final DateTime now = DateTime.now();
      final String stamp = '${now.year}${_two(now.month)}${_two(now.day)}'
          '-${_two(now.hour)}${_two(now.minute)}${_two(now.second)}';
      final String voiceSlug = _slug(voice?.name ?? 'voice');
      final String voiceLabel = voice?.name ?? '—';
      final RenderResult result = await engine.renderWav(
        chunks: chunks,
        path: '$dir/exports/nara-$voiceSlug-$stamp.wav',
        speed: 1.0,
      );
      lastExportPath = result.path;
      String publicPath = result.path;
      try {
        publicPath = await engine.saveToDownloads(
          path: result.path,
          displayName: result.path.split('/').last,
          mimeType: 'audio/wav',
        );
      } on Object catch (_) {
        // Keep the app-private path; sharing still works.
      }
      lastPublicPath = publicPath;
      notice = 'WAV ဖိုင် သိမ်းပြီး ($voiceLabel) — $publicPath '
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
          .map((PlannedChunk chunk) => EncodedChunk(
                tokens: chunk.tokens,
                styleIndex: chunk.styleIndex,
              ))
          .toList();
      final String dir = await engine.filesDir();
      final DateTime now = DateTime.now();
      final String stamp = '${now.year}${_two(now.month)}${_two(now.day)}'
          '-${_two(now.hour)}${_two(now.minute)}${_two(now.second)}';
      final String voiceSlug = _slug(voice?.name ?? 'voice');
      final String voiceLabel = voice?.name ?? '—';
      final RenderResult result = await engine.renderMp3(
        chunks: chunks,
        path: '$dir/exports/nara-$voiceSlug-$stamp.mp3',
        speed: 1.0,
      );
      lastExportPath = result.path;
      String publicPath = result.path;
      try {
        publicPath = await engine.saveToDownloads(
          path: result.path,
          displayName: result.path.split('/').last,
          mimeType: 'audio/mpeg',
        );
      } on Object catch (_) {
        // Keep the app-private path; sharing still works.
      }
      lastPublicPath = publicPath;
      notice = 'MP3 (128 kbps) ဖိုင် သိမ်းပြီး ($voiceLabel) — $publicPath '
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
      final List<EncodedChunk> chunks = planned
          .map((PlannedChunk chunk) => EncodedChunk(
                tokens: chunk.tokens,
                styleIndex: chunk.styleIndex,
              ))
          .toList();
      final String dir = await engine.filesDir();
      final DateTime now = DateTime.now();
      final String stamp = '${now.year}${_two(now.month)}${_two(now.day)}'
          '-${_two(now.hour)}${_two(now.minute)}${_two(now.second)}';
      final String voiceSlug = _slug(voice?.name ?? 'voice');
      final String voiceLabel = voice?.name ?? '—';
      final RenderBothResult result = await engine.renderBoth(
        chunks: chunks,
        wavPath: '$dir/exports/nara-$voiceSlug-$stamp.wav',
        mp3Path: '$dir/exports/nara-$voiceSlug-$stamp.mp3',
        speed: 1.0,
      );
      lastExportPath = result.wavPath;
      String wavPublic = result.wavPath;
      String mp3Public = result.mp3Path;
      try {
        wavPublic = await engine.saveToDownloads(
          path: result.wavPath,
          displayName: result.wavPath.split('/').last,
          mimeType: 'audio/wav',
        );
        mp3Public = await engine.saveToDownloads(
          path: result.mp3Path,
          displayName: result.mp3Path.split('/').last,
          mimeType: 'audio/mpeg',
        );
      } on Object catch (_) {
        // Keep the app-private paths; the files still exist.
      }
      lastPublicPath = 'WAV: $wavPublic\nMP3: $mp3Public';
      notice = 'WAV + MP3 သိမ်းပြီး ($voiceLabel) — '
          '${result.seconds.toStringAsFixed(1)} စက္ကန့်';
    } on Object catch (exception) {
      notice = 'WAV + MP3 သိမ်း၍ မရပါ - $exception';
    } finally {
      rendering = false;
      notifyListeners();
    }
  }

  Future<void> downloadVoice(NaraVoice next) async {
    if (downloadingVoiceId != null) return;
    downloadingVoiceId = next.id;
    downloadProgress = 0;
    _cancelDownload = false;
    notice = null;
    notifyListeners();
    try {
      await store.download(
        next,
        onProgress: (VoiceDownloadProgress progress) {
          downloadProgress = progress.fraction.clamp(0, 1);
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
    planned = <PlannedChunk>[];
    warnings = null;
    notifyListeners();
  }

  void useSample(String sample) {
    importedName = null;
    setText(sample);
  }

  void consumeNotice() {
    notice = null;
    error = null;
  }

  String _two(int value) => value.toString().padLeft(2, '0');

  String _slug(String value) {
    final String slug = value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-');
    return slug.replaceAll(RegExp(r'^-+|-+$'), '');
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
