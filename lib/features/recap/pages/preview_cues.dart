import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import 'package:nara_tts/features/tts/services/nara_frontend.dart';

/// Index of the cue covering [positionMs], or -1.
int activeCueIndex(List<SrtCue> cues, int positionMs) {
  for (var i = 0; i < cues.length; i++) {
    final SrtCue cue = cues[i];
    if (positionMs >= cue.startMs && positionMs <= cue.endMs) return i;
  }
  return -1;
}

/// Subtitle text at [positionMs], falling back to the first line of the script.
String previewTextAt({
  required List<SrtCue> cues,
  required int positionMs,
  required String fallbackText,
}) {
  final int index = activeCueIndex(cues, positionMs);
  if (index >= 0) return cues[index].text;
  return fallbackText;
}

/// Reveals [text] one character at a time for the typewriter animation.
class PreviewTypewriter {
  PreviewTypewriter({required this.onTick});

  final VoidCallback onTick;
  Timer? _timer;
  String _text = '';
  int _visibleChars = 0;

  int get visibleChars => _visibleChars;

  void reset(String text, {required bool animate}) {
    _timer?.cancel();
    _text = text;
    _visibleChars = text.length;
    if (!animate) return;
    _visibleChars = 0;
    _timer = Timer.periodic(const Duration(milliseconds: 28), (Timer timer) {
      if (_visibleChars >= _text.length) {
        timer.cancel();
        return;
      }
      _visibleChars++;
      onTick();
    });
  }

  void dispose() => _timer?.cancel();
}

/// Text shown for the current playhead: active cue, then the fallback.
String previewDisplayText({
  required String activeText,
  required String fallbackText,
  required List<SrtCue> cues,
  required int positionMs,
}) {
  if (activeText.trim().isNotEmpty) return activeText;
  if (fallbackText.trim().isNotEmpty) return fallbackText;
  return previewTextAt(cues: cues, positionMs: positionMs, fallbackText: '');
}

/// Result of a player tick: the text to show and whether play state changed.
class PreviewTickResult {
  const PreviewTickResult({
    required this.text,
    required this.playing,
    required this.playingChanged,
  });

  final String text;
  final bool playing;
  final bool playingChanged;
}

/// Reads the player position and resolves the cue text for it.
PreviewTickResult? resolvePreviewTick({
  required VideoPlayerController? controller,
  required List<SrtCue> cues,
  required String fallbackText,
  required String activeText,
  required bool lastPlaying,
  ValueChanged<int>? onPosition,
}) {
  if (controller == null || !controller.value.isInitialized) return null;
  final int position = controller.value.position.inMilliseconds;
  onPosition?.call(position);
  final bool playing = controller.value.isPlaying;
  return PreviewTickResult(
    text: previewTextAt(
      cues: cues,
      positionMs: position,
      fallbackText: fallbackText,
    ),
    playing: playing,
    playingChanged: playing != lastPlaying,
  );
}
