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
  final List<SrtCue> cues = <SrtCue>[];
  for (final String block in normalized.split(RegExp(r'\n{2,}'))) {
    final List<String> lines = block
        .split('\n')
        .map((String line) => line.trim())
        .where((String line) => line.isNotEmpty)
        .toList();
    if (lines.length < 2) continue;
    var start = 0;
    var index = cues.length + 1;
    if (RegExp(r'^\d+$').hasMatch(lines[0])) {
      index = int.parse(lines[0]);
      start = 1;
    }
    if (start >= lines.length || !lines[start].contains('-->')) continue;
    final List<String> times =
        lines[start].split('-->').map((String s) => s.trim()).toList();
    if (times.length != 2) continue;
    final int startMs = _parseTime(times[0]);
    final int endMs = _parseTime(times[1]);
    final String text = lines.sublist(start + 1).join(' ').trim();
    if (text.isEmpty) continue;
    cues.add(SrtCue(
      index: index,
      startMs: startMs,
      endMs: endMs,
      text: text,
    ));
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
