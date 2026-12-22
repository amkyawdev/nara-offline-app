import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import 'package:nara_tts/app/palette.dart';
import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/core/settings/app_strings.dart';
import 'package:nara_tts/app/pixel_ui.dart';

/// In-app video player for the source clip, a prompt demo or a rendered recap.
///
/// Returns the playback position when it closes so the editor can resume from
/// the same frame.
class VideoPreviewPage extends StatefulWidget {
  const VideoPreviewPage({
    super.key,
    required this.title,
    this.filePath,
    this.contentUri,
    this.assetPath,
    this.initialPositionMs = 0,
  }) : assert(
         filePath != null || contentUri != null || assetPath != null,
         'A file, content URI or asset path is required',
       );

  final String title;
  final String? filePath;
  final String? contentUri;
  final String? assetPath;
  final int initialPositionMs;

  @override
  State<VideoPreviewPage> createState() => _VideoPreviewPageState();
}

class _VideoPreviewPageState extends State<VideoPreviewPage> {
  VideoPlayerController? _controller;
  String? _error;
  Timer? _hideTimer;
  bool _controlsVisible = true;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    final VideoPlayerController controller;
    if (widget.filePath != null) {
      controller = VideoPlayerController.file(File(widget.filePath!));
    } else if (widget.contentUri != null) {
      controller = VideoPlayerController.contentUri(
        Uri.parse(widget.contentUri!),
      );
    } else {
      controller = VideoPlayerController.asset(widget.assetPath!);
    }
    try {
      await controller.initialize();
      if (widget.initialPositionMs > 0) {
        await controller.seekTo(
          Duration(milliseconds: widget.initialPositionMs),
        );
      }
      controller.addListener(_tick);
      await controller.play();
      if (!mounted) {
        controller.dispose();
        return;
      }
      setState(() => _controller = controller);
      _restartHide();
    } on Object catch (exception) {
      controller.dispose();
      if (mounted) setState(() => _error = '$exception');
    }
  }

  void _tick() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _controller?.removeListener(_tick);
    _controller?.dispose();
    super.dispose();
  }

  void _restartHide() {
    _hideTimer?.cancel();
    if (!_controlsVisible && mounted) {
      setState(() => _controlsVisible = true);
    }
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (!mounted) return;
      if (_controller?.value.isPlaying ?? false) {
        setState(() => _controlsVisible = false);
      }
    });
  }

  void _toggleControls() {
    if (_controlsVisible) {
      _hideTimer?.cancel();
      setState(() => _controlsVisible = false);
    } else {
      _restartHide();
    }
  }

  void _togglePlay() {
    final VideoPlayerController? controller = _controller;
    if (controller == null) return;
    if (controller.value.isPlaying) {
      controller.pause();
    } else {
      controller.play();
    }
    _restartHide();
    setState(() {});
  }

  void _close() {
    Navigator.of(context).pop(_controller?.value.position.inMilliseconds ?? 0);
  }

  String _time(Duration value) {
    final int minutes = value.inMinutes;
    final int seconds = value.inSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    final VideoPlayerController? controller = _controller;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop) _close();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              if (_error != null)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontFamily: kMyanmarFont,
                        height: 1.6,
                      ),
                    ),
                  ),
                )
              else if (controller == null || !controller.value.isInitialized)
                const Center(child: CircularProgressIndicator())
              else
                Center(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _toggleControls,
                    child: AspectRatio(
                      aspectRatio: controller.value.aspectRatio,
                      child: VideoPlayer(controller),
                    ),
                  ),
                ),
              Positioned(
                left: 4,
                top: 4,
                child: AnimatedOpacity(
                  opacity: _controlsVisible ? 1 : 0,
                  duration: const Duration(milliseconds: 180),
                  child: IgnorePointer(
                    ignoring: !_controlsVisible,
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: IconButton(
                        onPressed: _close,
                        tooltip: l.close,
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.black54,
                          foregroundColor: Colors.white,
                        ),
                        icon: const PixelIcon(Icons.close_rounded, size: 22),
                      ),
                    ),
                  ),
                ),
              ),
              if (controller != null && controller.value.isInitialized)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: AnimatedOpacity(
                    opacity: _controlsVisible ? 1 : 0,
                    duration: const Duration(milliseconds: 180),
                    child: IgnorePointer(
                      ignoring: !_controlsVisible,
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: <Color>[
                              Colors.transparent,
                              Colors.black.withValues(alpha: 0.72),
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
                                playedColor: p.gold,
                                bufferedColor: Colors.white.withValues(
                                  alpha: 0.3,
                                ),
                                backgroundColor: Colors.white.withValues(
                                  alpha: 0.15,
                                ),
                              ),
                            ),
                            Row(
                              children: <Widget>[
                                SizedBox(
                                  width: 48,
                                  height: 48,
                                  child: IconButton(
                                    onPressed: _togglePlay,
                                    icon: PixelIcon(
                                      controller.value.isPlaying
                                          ? Icons.pause_rounded
                                          : Icons.play_arrow_rounded,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${_time(controller.value.position)} / '
                                  '${_time(controller.value.duration)}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                  ),
                                ),
                                const Spacer(),
                                PopupMenuButton<double>(
                                  tooltip: l.playbackSpeed,
                                  onSelected: (double speed) {
                                    controller.setPlaybackSpeed(speed);
                                    _restartHide();
                                  },
                                  itemBuilder: (BuildContext context) =>
                                      const <PopupMenuEntry<double>>[
                                        PopupMenuItem<double>(
                                          value: 0.5,
                                          child: Text('0.5x'),
                                        ),
                                        PopupMenuItem<double>(
                                          value: 0.75,
                                          child: Text('0.75x'),
                                        ),
                                        PopupMenuItem<double>(
                                          value: 1,
                                          child: Text('1x'),
                                        ),
                                        PopupMenuItem<double>(
                                          value: 1.25,
                                          child: Text('1.25x'),
                                        ),
                                        PopupMenuItem<double>(
                                          value: 1.5,
                                          child: Text('1.5x'),
                                        ),
                                        PopupMenuItem<double>(
                                          value: 2,
                                          child: Text('2x'),
                                        ),
                                      ],
                                  child: SizedBox(
                                    width: 48,
                                    height: 48,
                                    child: Icon(
                                      Icons.speed_rounded,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                                SizedBox(
                                  width: 48,
                                  height: 48,
                                  child: IconButton(
                                    onPressed: () {
                                      controller.seekTo(Duration.zero);
                                      controller.play();
                                      _restartHide();
                                    },
                                    icon: const PixelIcon(
                                      Icons.replay_rounded,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
