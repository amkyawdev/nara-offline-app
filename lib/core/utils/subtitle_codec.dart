/// Encode SRT cues to SRT, WebVTT or ASS sidecar files.
///
/// tx3g is a binary MP4 timed-text track; the app reads it from videos, but a
/// standalone .tx3g file is not a portable text format, so it is not exported.
library;

import 'package:nara_tts/core/utils/srt_parser.dart';
import 'package:nara_tts/features/tts/services/nara_frontend.dart';

enum SubtitleFormat { srt, ass, vtt }

extension SubtitleFormatInfo on SubtitleFormat {
  String get extension => switch (this) {
        SubtitleFormat.srt => 'srt',
        SubtitleFormat.ass => 'ass',
        SubtitleFormat.vtt => 'vtt',
      };

  String get mimeType => switch (this) {
        SubtitleFormat.srt => 'application/x-subrip',
        SubtitleFormat.ass => 'text/x-ssa',
        SubtitleFormat.vtt => 'text/vtt',
      };
}

String encodeSubtitle(
  List<SrtCue> cues,
  SubtitleFormat format, {
  String title = 'Zero Recap',
}) {
  return switch (format) {
    SubtitleFormat.srt => _encodeSrt(cues),
    SubtitleFormat.vtt => _encodeVtt(cues),
    SubtitleFormat.ass => _encodeAss(cues, title),
  };
}

String _encodeSrt(List<SrtCue> cues) {
  final StringBuffer buffer = StringBuffer();
  for (var i = 0; i < cues.length; i++) {
    final SrtCue cue = cues[i];
    buffer
      ..writeln(i + 1)
      ..writeln('${formatSrtTime(cue.startMs)} --> ${formatSrtTime(cue.endMs)}')
      ..writeln(cue.text)
      ..writeln();
  }
  return buffer.toString();
}

String _encodeVtt(List<SrtCue> cues) {
  final StringBuffer buffer = StringBuffer('WEBVTT\n\n');
  for (var i = 0; i < cues.length; i++) {
    final SrtCue cue = cues[i];
    buffer
      ..writeln('${formatSrtTime(cue.startMs).replaceAll(',', '.')} --> '
          '${formatSrtTime(cue.endMs).replaceAll(',', '.')}')
      ..writeln(cue.text)
      ..writeln();
  }
  return buffer.toString();
}

String _encodeAss(List<SrtCue> cues, String title) {
  final StringBuffer buffer = StringBuffer()
    ..writeln('[Script Info]')
    ..writeln('Title: $title')
    ..writeln('ScriptType: v4.00+')
    ..writeln('PlayResX: 1080')
    ..writeln('PlayResY: 1920')
    ..writeln('WrapStyle: 0')
    ..writeln()
    ..writeln('[V4+ Styles]')
    ..writeln('Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, '
        'OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, '
        'ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, '
        'Alignment, MarginL, MarginR, MarginV, Encoding')
    ..writeln('Style: Default,Noto Sans Myanmar,56,&H00FFFFFF,&H000000FF,'
        '&H00000000,&H8C000000,1,0,0,0,100,100,0,0,1,3,0,2,60,60,90,1')
    ..writeln()
    ..writeln('[Events]')
    ..writeln('Format: Layer, Start, End, Style, Name, MarginL, MarginR, '
        'MarginV, Effect, Text');
  for (final SrtCue cue in cues) {
    buffer.writeln(
      'Dialogue: 0,${_assTime(cue.startMs)},${_assTime(cue.endMs)},'
      'Default,,0,0,0,,${cue.text.replaceAll('\n', r'\N')}',
    );
  }
  return buffer.toString();
}

String _assTime(int ms) {
  final int hours = ms ~/ 3600000;
  final int minutes = (ms % 3600000) ~/ 60000;
  final int seconds = (ms % 60000) ~/ 1000;
  final int centis = (ms % 1000) ~/ 10;
  String two(int v) => v.toString().padLeft(2, '0');
  return '$hours:${two(minutes)}:${two(seconds)}.${two(centis)}';
}
