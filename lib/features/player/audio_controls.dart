import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/core/platform/nara_method_channel.dart';

/// Transport controls for a rendered WAV/MP3 file.
class AudioControls extends StatelessWidget {
  const AudioControls({
    super.key,
    required this.state,
    required this.busy,
    required this.positionMs,
    required this.onToggle,
    required this.onSeekStart,
    required this.onSeek,
    required this.onSeekEnd,
    required this.onRestart,
    required this.onShare,
  });

  final PlaybackState? state;
  final bool busy;

  /// Where the slider is drawn: the live position, or the thumb while dragging.
  final int positionMs;

  final VoidCallback onToggle;
  final VoidCallback onSeekStart;
  final ValueChanged<int> onSeek;
  final ValueChanged<int> onSeekEnd;
  final VoidCallback onRestart;
  final VoidCallback onShare;

  static String clock(int ms) {
    final int total = (ms / 1000).round();
    final String minutes = (total ~/ 60).toString();
    final String seconds = (total % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final int duration = state?.durationMs ?? 0;
    final bool playing = state?.playing ?? false;
    final bool finished = state?.finished ?? false;
    final double max = duration > 0 ? duration.toDouble() : 1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Slider(
          value: positionMs.clamp(0, max.toInt()).toDouble(),
          max: max,
          onChangeStart: duration == 0 ? null : (_) => onSeekStart(),
          onChanged: duration == 0 ? null : (double value) => onSeek(value.round()),
          onChangeEnd:
              duration == 0 ? null : (double value) => onSeekEnd(value.round()),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: <Widget>[
              Text(clock(positionMs), style: kLabelSmall),
              const Spacer(),
              Text(clock(duration), style: kLabelSmall),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            IconButton(
              onPressed: duration == 0 || busy ? null : onRestart,
              icon: const Icon(Icons.replay),
              tooltip: 'ပြန်ဖွင့်',
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 68,
              height: 68,
              child: FilledButton(
                onPressed: duration == 0 || busy ? null : onToggle,
                style: FilledButton.styleFrom(
                  shape: const CircleBorder(),
                  padding: EdgeInsets.zero,
                  backgroundColor: kTeal,
                ),
                child: busy
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: kCream,
                        ),
                      )
                    : Icon(
                        playing
                            ? Icons.pause
                            : finished
                                ? Icons.replay
                                : Icons.play_arrow,
                        size: 34,
                        color: kCream,
                      ),
              ),
            ),
            const SizedBox(width: 12),
            IconButton(
              onPressed: duration == 0 || busy ? null : onShare,
              icon: const Icon(Icons.ios_share),
              tooltip: 'မျှဝေ',
            ),
          ],
        ),
        if (state != null && state!.path != null)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Text(
              state!.path!.split('/').last,
              textAlign: TextAlign.center,
              style: kLabelSmall.copyWith(color: kMuted),
            ),
          ),
      ],
    );
  }
}
