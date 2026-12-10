import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import 'package:nara_tts/app/palette.dart';
import 'package:nara_tts/app/theme.dart';

/// In-app video player for the source clip, a prompt demo or a rendered recap.
class VideoPreviewPage extends StatefulWidget {
  const VideoPreviewPage({
    super.key,
    required this.title,
    this.filePath,
    this.contentUri,
    this.assetPath,
  }) : assert(
          filePath != null || contentUri != null || assetPath != null,
          'A file, content URI or asset path is required',
        );

  final String title;
  final String? filePath;
  final String? contentUri;
  final String? assetPath;

  @override
  State<VideoPreviewPage> createState() => _VideoPreviewPageState();
}

class _VideoPreviewPageState extends State<VideoPreviewPage> {
  VideoPlayerController? _controller;
  String? _error;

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
      controller.addListener(_tick);
      await controller.play();
      if (!mounted) {
        controller.dispose();
        return;
      }
      setState(() => _controller = controller);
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
    _controller?.removeListener(_tick);
    _controller?.dispose();
    super.dispose();
  }

  String _time(Duration value) {
    final int minutes = value.inMinutes;
    final int seconds = value.inSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final VideoPlayerController? controller = _controller;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: p.tealDeep,
        foregroundColor: p.onTeal,
        title: Text(
          widget.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 16),
        ),
      ),
      body: Center(
        child: _error != null
            ? Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: p.onTeal,
                    fontFamily: kMyanmarFont,
                    height: 1.6,
                  ),
                ),
              )
            : controller == null || !controller.value.isInitialized
                ? const CircularProgressIndicator()
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      AspectRatio(
                        aspectRatio: controller.value.aspectRatio,
                        child: VideoPlayer(controller),
                      ),
                      const SizedBox(height: 12),
                      VideoProgressIndicator(
                        controller,
                        allowScrubbing: true,
                        colors: VideoProgressColors(
                          playedColor: p.gold,
                          bufferedColor: p.onTeal.withValues(alpha: 0.3),
                          backgroundColor: p.onTeal.withValues(alpha: 0.15),
                        ),
                      ),
                      Row(
                        children: <Widget>[
                          IconButton(
                            onPressed: () {
                              if (controller.value.isPlaying) {
                                controller.pause();
                              } else {
                                controller.play();
                              }
                            },
                            icon: Icon(
                              controller.value.isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              color: p.onTeal,
                            ),
                          ),
                          Text(
                            '${_time(controller.value.position)} / '
                            '${_time(controller.value.duration)}',
                            style: TextStyle(color: p.onTeal, fontSize: 12),
                          ),
                          const Spacer(),
                          IconButton(
                            onPressed: () {
                              controller.seekTo(Duration.zero);
                              controller.play();
                            },
                            icon: Icon(Icons.replay_rounded, color: p.onTeal),
                          ),
                        ],
                      ),
                    ],
                  ),
      ),
    );
  }
}
