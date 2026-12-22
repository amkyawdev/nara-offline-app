import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/palette.dart';
import 'package:nara_tts/app/ui.dart';
import 'package:nara_tts/features/tts/services/nara_frontend.dart';
import 'package:nara_tts/features/recap/models/recap_scene.dart';
import 'package:nara_tts/features/recap/providers/recap_controller.dart';

/// CapCut-style timeline: video, subtitle and audio tracks with a playhead.
class RecapTimeline extends StatelessWidget {
  const RecapTimeline({
    super.key,
    required this.controller,
    this.compact = false,
  });

  final RecapController controller;

  /// Hides the card header so the strip can sit directly under the preview.
  final bool compact;

  int get _duration {
    if (controller.videoDurationMs > 0) return controller.videoDurationMs;
    int end = 0;
    for (final SrtCue cue in controller.cues) {
      if (cue.endMs > end) end = cue.endMs;
    }
    for (final RecapScene scene in controller.scenes) {
      if (scene.endMs > end) end = scene.endMs;
    }
    return end > 0 ? end : 1000;
  }

  String _time(int ms) {
    final int total = (ms / 1000).round();
    final int minutes = total ~/ 60;
    final int seconds = total % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  void _seek(double fraction) {
    final int duration = _duration;
    controller.setCurrentPosition(
      (fraction.clamp(0.0, 1.0) * duration).round(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final int duration = _duration;
    final int position = controller.currentPositionMs.clamp(0, duration);
    final double fraction = (position / duration).clamp(0.0, 1.0);
    return NaraCard(
      padding: EdgeInsets.fromLTRB(8, compact ? 6 : 5, 8, compact ? 6 : 8),
      child: Column(
        children: <Widget>[
          if (compact)
            Row(
              children: <Widget>[
                Text(
                  '${_time(position)} / ${_time(duration)}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                  ),
                ),
                const Spacer(),
                Text('1 clip', style: TextStyle(fontSize: 11, color: p.muted)),
              ],
            )
          else
            Row(
              children: <Widget>[
                NaraSvg('timeline', size: 14, color: p.teal),
                const SizedBox(width: 5),
                Text(
                  'Timeline',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: p.ink,
                  ),
                ),
                const Spacer(),
                Text(
                  '${_time(position)} / ${_time(duration)}',
                  style: TextStyle(fontSize: 9.5, color: p.muted),
                ),
                const SizedBox(width: 4),
                InkWell(
                  onTap: () => controller.setCurrentPosition(0),
                  borderRadius: BorderRadius.circular(6),
                  child: Padding(
                    padding: const EdgeInsets.all(3),
                    child: NaraSvg('play', size: 14, color: p.muted),
                  ),
                ),
              ],
            ),
          const SizedBox(height: 3),
          SizedBox(
            height: 98,
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints box) {
                final double w = box.maxWidth;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (TapDownDetails d) =>
                      _seek(d.localPosition.dx / w),
                  onHorizontalDragUpdate: (DragUpdateDetails d) =>
                      _seek(d.localPosition.dx / w),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: <Widget>[
                      _videoTrack(p, w, duration),
                      _subtitleTrack(p, w, duration),
                      _audioTrack(p, w),
                      Positioned(
                        left: (fraction * w) - 1,
                        top: 8,
                        bottom: 0,
                        child: Container(
                          width: 2,
                          decoration: BoxDecoration(
                            color: p.teal,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      Positioned(
                        left: (fraction * w) - 4,
                        top: 5,
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: p.teal,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _videoTrack(NaraPalette p, double w, int duration) {
    return Positioned(
      top: 8,
      left: 0,
      right: 0,
      height: 24,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Stack(
          children: <Widget>[
            Positioned.fill(
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: <Color>[
                      p.tealDeep.withValues(alpha: 0.85),
                      p.teal.withValues(alpha: 0.55),
                    ],
                  ),
                ),
              ),
            ),
            for (final RecapScene scene in controller.scenes)
              if (scene.selected)
                Positioned(
                  left: (scene.startMs / duration).clamp(0.0, 1.0) * w,
                  width:
                      ((scene.endMs - scene.startMs) / duration).clamp(
                        0.0,
                        1.0,
                      ) *
                      w,
                  top: 0,
                  bottom: 0,
                  child: Container(
                    decoration: BoxDecoration(
                      color: p.gold.withValues(alpha: 0.32),
                      border: Border(
                        right: BorderSide(
                          color: Colors.white.withValues(alpha: 0.35),
                        ),
                      ),
                    ),
                  ),
                ),
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  children: <Widget>[
                    NaraSvg('movie', size: 12, color: Colors.white),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        controller.videoName ?? 'Video',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 8.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _subtitleTrack(NaraPalette p, double w, int duration) {
    return Positioned(
      top: 36,
      left: 0,
      right: 0,
      height: 20,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(5),
        child: Stack(
          children: <Widget>[
            Positioned.fill(child: Container(color: p.cream)),
            for (final SrtCue cue in controller.cues)
              Positioned(
                left: (cue.startMs / duration).clamp(0.0, 1.0) * w,
                width:
                    (((cue.endMs - cue.startMs) / duration).clamp(0.0, 1.0) * w)
                        .clamp(2.0, w),
                top: 2,
                bottom: 2,
                child: GestureDetector(
                  onTap: () => controller.setCurrentPosition(cue.startMs),
                  child: Container(
                    decoration: BoxDecoration(
                      color: controller.currentCue?.startMs == cue.startMs
                          ? p.gold
                          : p.teal.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _audioTrack(NaraPalette p, double w) {
    final bool hasAudio = controller.audioName != null;
    return Positioned(
      top: 60,
      left: 0,
      right: 0,
      height: 20,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: hasAudio ? p.goldSoft.withValues(alpha: 0.7) : p.cream,
          borderRadius: BorderRadius.circular(5),
          border: Border.all(
            color: hasAudio
                ? p.gold.withValues(alpha: 0.4)
                : p.muted.withValues(alpha: 0.18),
            width: 1,
          ),
        ),
        child: Row(
          children: <Widget>[
            NaraSvg('audio', size: 11, color: hasAudio ? p.teal : p.muted),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                controller.audioName ?? 'Audio',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 8,
                  fontWeight: FontWeight.w600,
                  color: hasAudio ? p.tealDeep : p.muted,
                ),
              ),
            ),
            if (hasAudio)
              Text(
                '${(controller.musicVolume * 100).round()}%',
                style: TextStyle(fontSize: 7.5, color: p.tealDeep),
              ),
          ],
        ),
      ),
    );
  }
}
