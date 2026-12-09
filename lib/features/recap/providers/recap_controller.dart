/// Offline Recap state: local video + SRT -> narrated audio recap + SRT.
library;

import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:nara_tts/core/platform/nara_method_channel.dart';
import 'package:nara_tts/core/platform/platform_bridge.dart';
import 'package:nara_tts/core/quota/quota_service.dart';
import 'package:nara_tts/core/utils/srt_parser.dart';
import 'package:nara_tts/features/tts/providers/tts_provider.dart';
import 'package:nara_tts/features/tts/services/nara_frontend.dart';

class RecapController extends ChangeNotifier {
  RecapController({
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

  bool loading = true;
  bool busy = false;
  String? error;
  String? notice;

  String? videoName;
  int videoSize = 0;
  String? srtName;
  List<SrtCue> cues = const <SrtCue>[];
  List<SrtCue> selectedCues = const <SrtCue>[];
  String script = '';
  double targetSeconds = 45;

  RenderBothResult? output;
  String? srtPath;

  int get selectedCount => selectedCues.length;

  Future<void> init() async {
    loading = false;
    notifyListeners();
  }

  Future<void> pickVideo() async {
    final PickedVideoFile? file = await _bridge.pickVideoFile();
    if (file == null) return;
    videoName = file.name;
    videoSize = file.size;
    error = null;
    notifyListeners();
  }

  Future<void> importSrt() async {
    final PickedTextFile? file = await _bridge.pickTextFile();
    if (file == null) return;
    final List<SrtCue> parsed = parseSrtCues(file.content);
    if (parsed.isEmpty) {
      error = 'SRT ဖိုင်ထဲမှာ စာတန်းထိုး မတွေ့ပါ။';
      notifyListeners();
      return;
    }
    srtName = file.name;
    cues = parsed;
    error = null;
    _selectCues();
    notifyListeners();
  }

  void setTargetSeconds(double value) {
    targetSeconds = value.clamp(10, 180);
    _selectCues();
    notifyListeners();
  }

  void _selectCues() {
    if (cues.isEmpty) {
      selectedCues = const <SrtCue>[];
      script = '';
      return;
    }
    final int totalMs = cues.fold<int>(
      0,
      (int sum, SrtCue cue) => sum + (cue.endMs - cue.startMs).clamp(0, 600000),
    );
    final double averageMs = totalMs / cues.length;
    final int desired = averageMs <= 0
        ? cues.length
        : (targetSeconds * 1000 / averageMs).floor().clamp(1, cues.length);
    if (desired >= cues.length) {
      selectedCues = List<SrtCue>.of(cues);
    } else {
      final List<SrtCue> picked = <SrtCue>[];
      final Set<int> seen = <int>{};
      for (var i = 0; i < desired; i++) {
        final int index = desired == 1
            ? 0
            : (i * (cues.length - 1) / (desired - 1)).round();
        if (seen.add(index)) picked.add(cues[index]);
      }
      selectedCues = picked;
    }
    script = selectedCues.map((SrtCue cue) => cue.text).join('\n');
  }

  Future<void> generate() async {
    if (busy) return;
    if (!studio.hasVoice) {
      error = 'TTS အသံတစ်ခု အရင်ရွေးပါ။';
      notifyListeners();
      return;
    }
    if (selectedCues.isEmpty || script.trim().isEmpty) {
      error = 'SRT တင်ပြီး Recap အပိုင်းများ ရွေးပါ။';
      notifyListeners();
      return;
    }
    busy = true;
    error = null;
    notice = null;
    output = null;
    srtPath = null;
    notifyListeners();
    try {
      final List<PlannedChunk> planned = studio.planText(script);
      if (planned.isEmpty) throw StateError('Recap စာသားကို ခွဲ၍ မရပါ');
      final QuotaResult allowed = await quota.consume(
        QuotaFeature.recap,
        dedupeKey: '${videoName ?? ''}:${srtName ?? ''}:${script.hashCode}',
      );
      if (!allowed.allowed) throw const QuotaExceededException();
      final String dir = await engine.filesDir();
      final int stamp = DateTime.now().millisecondsSinceEpoch;
      final String wavPath = '$dir/exports/recap-$stamp.wav';
      final String mp3Path = '$dir/exports/recap-$stamp.mp3';
      output = await engine.renderBoth(
        chunks: planned
            .map((PlannedChunk c) => EncodedChunk(
                  tokens: c.tokens,
                  styleIndex: c.styleIndex,
                ))
            .toList(growable: false),
        wavPath: wavPath,
        mp3Path: mp3Path,
        speed: 1.0,
      );
      srtPath = _writeRecapSrt(
        dir: dir,
        stamp: stamp,
        seconds: output!.seconds,
      );
      await engine.playFile(output!.wavPath);
      notice =
          'Recap အဆင်သင့် · ${output!.seconds.toStringAsFixed(1)}s · ${selectedCues.length} cues';
    } on QuotaExceededException {
      error = 'အခမဲ့ အသုံးပြုခွင့် ကုန်ပါပြီ။ Admin ကို ဆက်သွယ်ပါ။';
    } on Object catch (exception) {
      error = 'Recap ထုတ်၍ မရပါ - $exception';
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  String _writeRecapSrt({
    required String dir,
    required int stamp,
    required double seconds,
  }) {
    final int totalChars = selectedCues.fold<int>(
      1,
      (int sum, SrtCue cue) => sum + cue.text.length,
    );
    final int totalMs = (seconds * 1000).round().clamp(1, 1 << 30);
    final StringBuffer buffer = StringBuffer();
    var cursor = 0;
    for (var i = 0; i < selectedCues.length; i++) {
      final SrtCue cue = selectedCues[i];
      final int duration =
          (totalMs * cue.text.length / totalChars).round().clamp(1, totalMs);
      final int end = (cursor + duration).clamp(cursor + 1, totalMs);
      buffer
        ..writeln(i + 1)
        ..writeln(
            '${formatSrtTime(cursor)} --> ${formatSrtTime(end)}')
        ..writeln(cue.text)
        ..writeln();
      cursor = end;
    }
    final File file = File('$dir/exports/recap-$stamp.srt');
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(buffer.toString());
    return file.path;
  }

  Future<void> playOutput() async {
    final RenderBothResult? result = output;
    if (result != null) await engine.playFile(result.wavPath);
  }

  Future<List<String>> saveOutput() async {
    final RenderBothResult? result = output;
    if (result == null) throw StateError('No recap to save');
    final int stamp = DateTime.now().millisecondsSinceEpoch;
    final List<String> saved = <String>[];
    saved.add(await engine.saveToDownloads(
      path: result.wavPath,
      displayName: 'zero-recap-$stamp.wav',
      mimeType: 'audio/wav',
    ));
    saved.add(await engine.saveToDownloads(
      path: result.mp3Path,
      displayName: 'zero-recap-$stamp.mp3',
      mimeType: 'audio/mpeg',
    ));
    final String? srt = srtPath;
    if (srt != null) {
      saved.add(await engine.saveToDownloads(
        path: srt,
        displayName: 'zero-recap-$stamp.srt',
        mimeType: 'application/x-subrip',
      ));
    }
    return saved;
  }
}
