/// Shared SRT parsing for the TTS editor and the offline Recap page.
library;

import 'package:nara_tts/features/tts/services/nara_frontend.dart';

String normalizeSrtText(String raw) => raw
    .replaceFirst('\uFEFF', '')
    .replaceAll('\r\n', '\n')
    .replaceAll('\r', '\n')
    .trim();

List<SrtCue> parseSrtCues(String raw) {
  final String normalized = normalizeSrtText(raw);
  if (normalized.isEmpty) return const <SrtCue>[];
  final List<String> lines = normalized.split('\n');
  final List<int> timing = <int>[];
  for (var i = 0; i < lines.length; i++) {
    if (lines[i].contains('-->')) timing.add(i);
  }
  if (timing.isEmpty) return const <SrtCue>[];
  final List<SrtCue> cues = <SrtCue>[];
  for (var t = 0; t < timing.length; t++) {
    final int line = timing[t];
    final int next = t + 1 < timing.length ? timing[t + 1] : lines.length;
    final List<String> times =
        lines[line].split('-->').map((String s) => s.trim()).toList();
    if (times.length != 2) continue;
    final int startMs = _parseTime(times[0]);
    final int endMs = _parseTime(times[1]);
    final List<String> textLines = <String>[];
    for (var i = line + 1; i < next; i++) {
      final String value = lines[i].trim();
      if (value.isEmpty) continue;
      // Drop the next cue's numeric index line when a file omits blank lines.
      if (t + 1 < timing.length &&
          i == next - 1 &&
          RegExp(r'^\d+$').hasMatch(value)) {
        continue;
      }
      textLines.add(value);
    }
    final String text = textLines.join(' ').trim();
    if (text.isEmpty) continue;
    int index = cues.length + 1;
    if (line > 0) {
      final String previous = lines[line - 1].trim();
      if (RegExp(r'^\d+$').hasMatch(previous)) {
        index = int.parse(previous);
      }
    }
    cues.add(SrtCue(
      index: index,
      startMs: startMs,
      endMs: endMs,
      text: text,
    ));
  }
  return cues;
}

/// Parse an imported subtitle file. A real SRT (even when the file is named
/// .txt) keeps its timestamps; a plain .txt gets one cue per line, three
/// seconds each, so the live view and render still work.
List<SrtCue> parseSubtitleFile(String raw) {
  final List<SrtCue> srt = parseSrtCues(raw);
  if (srt.isNotEmpty) return srt;
  final List<String> lines = normalizeSrtText(raw)
      .split('\n')
      .map((String line) => line.trim())
      .where((String line) => line.isNotEmpty)
      .toList();
  final List<SrtCue> cues = <SrtCue>[];
  var cursor = 0;
  for (var i = 0; i < lines.length; i++) {
    const int duration = 3000;
    cues.add(SrtCue(
      index: i + 1,
      startMs: cursor,
      endMs: cursor + duration,
      text: lines[i],
    ));
    cursor += duration;
  }
  return cues;
}

int _parseTime(String value) {
  final RegExpMatch? match =
      RegExp(r'(\d+):(\d+):(\d+)[,.](\d+)').firstMatch(value);
  if (match == null) return 0;
  final int h = int.parse(match.group(1)!);
  final int m = int.parse(match.group(2)!);
  final int s = int.parse(match.group(3)!);
  final int ms = int.parse(match.group(4)!.padRight(3, '0').substring(0, 3));
  return ((h * 60 + m) * 60 + s) * 1000 + ms;
}

String formatSrtTime(int milliseconds) {
  final int ms = milliseconds.clamp(0, 359999999);
  final int h = ms ~/ 3600000;
  final int m = (ms % 3600000) ~/ 60000;
  final int s = (ms % 60000) ~/ 1000;
  final int milli = ms % 1000;
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(h)}:${two(m)}:${two(s)},${milli.toString().padLeft(3, '0')}';
}
