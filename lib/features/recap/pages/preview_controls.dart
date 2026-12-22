import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import 'package:nara_tts/app/palette.dart';
import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/core/settings/app_strings.dart';
import 'package:nara_tts/app/pixel_ui.dart';

/// Formats a playback position as `m:ss`.
String formatPreviewTime(Duration value) {
  final int minutes = value.inMinutes;
  final int seconds = value.inSeconds % 60;
  return '$minutes:${seconds.toString().padLeft(2, '0')}';
}

/// Hides the playback controls after [delay] while the video keeps playing.
class ControlsAutoHide {
  ControlsAutoHide({
    required this.onChanged,
    required this.isPlaying,
    required this.keepVisible,
    this.delay = const Duration(seconds: 3),
  });

  final VoidCallback onChanged;
  final bool Function() isPlaying;
  final bool Function() keepVisible;
  final Duration delay;

  Timer? _timer;
  bool _visible = true;

  bool get visible => _visible;

  /// Shows the controls and restarts the idle timer.
  void restart() {
    _timer?.cancel();
    if (!_visible) {
      _visible = true;
      onChanged();
    }
    _timer = Timer(delay, () {
      if (keepVisible() || !isPlaying()) return;
      _visible = false;
      onChanged();
    });
  }

  void toggle() {
    if (_visible) {
      _timer?.cancel();
      _visible = false;
      onChanged();
    } else {
      restart();
    }
  }

  void dispose() => _timer?.cancel();
}

/// Title row above the live preview.
class PreviewHeader extends StatelessWidget {
  const PreviewHeader({
    super.key,
    required this.title,
    required this.isPlaying,
    required this.onTogglePlay,
    required this.onEditSubtitles,
    this.motionTouch,
    this.onMotionTouchChanged,
    this.showEditSubtitles = true,
    this.muted = false,
    this.onToggleMute,
  });

  final String? title;
  final bool isPlaying;
  final VoidCallback? onTogglePlay;
  final VoidCallback onEditSubtitles;
  final bool? motionTouch;
  final ValueChanged<bool>? onMotionTouchChanged;
  final bool showEditSubtitles;
  final bool muted;
  final VoidCallback? onToggleMute;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return Row(
      children: <Widget>[
        Icon(Icons.live_tv_rounded, size: 18, color: p.gold),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                title ?? l.liveEditing,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: l.isMyanmar ? kMyanmarFont : null,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                l.previewAutoFit,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 10.5, color: p.muted),
              ),
            ],
          ),
        ),
        if (onToggleMute != null)
          IconButton(
            onPressed: onToggleMute,
            tooltip: muted ? l.soundOff : l.soundOn,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 30, height: 30),
            visualDensity: VisualDensity.compact,
            icon: Icon(
              muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
              size: 18,
              color: muted ? p.muted : p.teal,
            ),
          ),
        IconButton(
          onPressed: onTogglePlay,
          tooltip: 'Play / pause',
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 30, height: 30),
          visualDensity: VisualDensity.compact,
          icon: PixelIcon(
            isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
            size: 20,
            color: p.teal,
          ),
        ),
        if (onMotionTouchChanged != null) ...<Widget>[
          Flexible(
            child: Text(
              l.liveViewTouch,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: p.muted),
            ),
          ),
          Switch(
            value: motionTouch ?? false,
            onChanged: onMotionTouchChanged,
            activeTrackColor: p.teal,
          ),
        ],
        if (showEditSubtitles) ...<Widget>[
          const SizedBox(width: 6),
          IconButton(
            onPressed: onEditSubtitles,
            tooltip: l.subtitleEditor,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 32, height: 32),
            visualDensity: VisualDensity.compact,
            icon: PixelIcon(Icons.tune_rounded, size: 18, color: p.teal),
          ),
        ],
      ],
    );
  }
}

/// Layout target picker and reset action below the preview.
class PreviewLayoutBar extends StatelessWidget {
  const PreviewLayoutBar({
    super.key,
    required this.target,
    required this.onTargetChanged,
    required this.onReset,
  });

  final String target;
  final ValueChanged<String> onTargetChanged;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Icon(Icons.open_with_rounded, size: 16, color: p.teal),
            const SizedBox(width: 6),
            Text(
              '${l.layoutTarget}:',
              style: TextStyle(fontSize: 11, color: p.muted),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: target,
                  isDense: true,
                  isExpanded: true,
                  items: <DropdownMenuItem<String>>[
                    DropdownMenuItem<String>(
                      value: 'subtitle',
                      child: Text(l.layoutSubtitle),
                    ),
                    DropdownMenuItem<String>(
                      value: 'title',
                      child: Text(l.layoutTitle),
                    ),
                    DropdownMenuItem<String>(
                      value: 'watermark',
                      child: Text(l.layoutWatermark),
                    ),
                    DropdownMenuItem<String>(
                      value: 'template',
                      child: Text(l.layoutTextCover),
                    ),
                    DropdownMenuItem<String>(
                      value: 'logo',
                      child: Text(l.layoutLogo),
                    ),
                  ],
                  onChanged: (String? value) {
                    if (value != null) onTargetChanged(value);
                  },
                ),
              ),
            ),
            TextButton(
              onPressed: onReset,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 30),
                textStyle: const TextStyle(fontSize: 11),
              ),
              child: Text(l.resetLayout),
            ),
          ],
        ),
        Text(l.touchHint, style: TextStyle(fontSize: 10.5, color: p.muted)),
      ],
    );
  }
}

/// Play/pause, seek, restart, subtitle and fullscreen controls over the video.
class PreviewControls extends StatelessWidget {
  const PreviewControls({
    super.key,
    required this.visible,
    required this.controller,
    required this.isPlaying,
    required this.position,
    required this.duration,
    required this.playedColor,
    required this.onTogglePlay,
    required this.onRestart,
    required this.onEditSubtitles,
    required this.onOpenFull,
  });

  final bool visible;
  final VideoPlayerController controller;
  final bool isPlaying;
  final Duration position;
  final Duration duration;
  final Color playedColor;
  final VoidCallback onTogglePlay;
  final VoidCallback onRestart;
  final VoidCallback onEditSubtitles;
  final VoidCallback onOpenFull;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: const Duration(milliseconds: 180),
        child: IgnorePointer(
          ignoring: !visible,
          child: Container(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  Colors.transparent,
                  Colors.black.withValues(alpha: 0.62),
                ],
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                VideoProgressIndicator(
                  controller,
                  allowScrubbing: true,
                  colors: VideoProgressColors(
                    playedColor: playedColor,
                    bufferedColor: Colors.white.withValues(alpha: 0.3),
                    backgroundColor: Colors.white.withValues(alpha: 0.12),
                  ),
                ),
                Row(
                  children: <Widget>[
                    _miniIcon(
                      isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      onTogglePlay,
                    ),
                    Text(
                      '${formatPreviewTime(position)} / '
                      '${formatPreviewTime(duration)}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                      ),
                    ),
                    const Spacer(),
                    _miniIcon(Icons.replay_rounded, onRestart),
                    _miniIcon(Icons.subtitles_outlined, onEditSubtitles),
                    _miniIcon(Icons.fullscreen_rounded, onOpenFull),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _miniIcon(IconData icon, VoidCallback onTap) {
    return IconButton(
      onPressed: onTap,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 30, height: 30),
      visualDensity: VisualDensity.compact,
      icon: PixelIcon(icon, size: 18, color: Colors.white),
    );
  }
}
