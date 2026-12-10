import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import 'package:nara_tts/app/palette.dart';
import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/core/settings/app_strings.dart';
import 'package:nara_tts/features/tts/services/nara_frontend.dart';

/// Inline live editor for the recap.
///
/// The source clip plays inside a box that keeps its original aspect ratio
/// (16:9 landscape or 9:16 portrait), auto-fitted to the available width. The
/// subtitle style and one of five text animations are drawn on top while the
/// user edits. Playback controls hide themselves and reappear on tap.
class RecapLivePreview extends StatefulWidget {
  const RecapLivePreview({
    super.key,
    this.videoPath,
    this.contentUri,
    required this.sourceWidth,
    required this.sourceHeight,
    required this.cues,
    required this.fallbackText,
    required this.title,
    required this.watermark,
    required this.subtitlePosition,
    required this.subtitleAlign,
    required this.subtitleSize,
    required this.subtitleMaxLines,
    required this.textColor,
    required this.backgroundColor,
    required this.backgroundOpacity,
    required this.fontFamily,
    required this.animation,
    required this.onEditSubtitles,
    required this.onOpenFull,
  });

  final String? videoPath;
  final String? contentUri;
  final int sourceWidth;
  final int sourceHeight;
  final List<SrtCue> cues;
  final String fallbackText;
  final String title;
  final String watermark;
  final String subtitlePosition;
  final String subtitleAlign;
  final double subtitleSize;
  final int subtitleMaxLines;
  final int textColor;
  final int backgroundColor;
  final double backgroundOpacity;
  final String fontFamily;
  final String animation;
  final VoidCallback onEditSubtitles;
  final VoidCallback onOpenFull;

  @override
  State<RecapLivePreview> createState() => _RecapLivePreviewState();
}

class _RecapLivePreviewState extends State<RecapLivePreview>
    with TickerProviderStateMixin {
  VideoPlayerController? _controller;
  String? _error;
  bool _controlsVisible = true;
  bool _lastPlaying = false;
  Timer? _hideTimer;
  Timer? _typeTimer;
  late final AnimationController _intro;
  late final AnimationController _wave;
  String _activeText = '';
  int _visibleChars = 0;

  @override
  void initState() {
    super.initState();
    _intro = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    )..forward();
    _wave = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat();
    _activeText = widget.fallbackText;
    _visibleChars = _activeText.length;
    _open();
  }

  @override
  void didUpdateWidget(covariant RecapLivePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoPath != widget.videoPath ||
        oldWidget.contentUri != widget.contentUri) {
      _open();
      return;
    }
    if (oldWidget.animation != widget.animation) {
      _startTypewriter(_activeText);
      _intro.forward(from: 0);
    }
    if (oldWidget.cues != widget.cues ||
        oldWidget.fallbackText != widget.fallbackText) {
      _tick();
    }
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _typeTimer?.cancel();
    _controller?.removeListener(_tick);
    _controller?.dispose();
    _intro.dispose();
    _wave.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    final List<VideoPlayerController> candidates = <VideoPlayerController>[];
    final String? path = widget.videoPath;
    if (path != null && path.isNotEmpty) {
      candidates.add(VideoPlayerController.file(File(path)));
    }
    final String? uri = widget.contentUri;
    if (uri != null && uri.isNotEmpty) {
      final Uri parsed = Uri.parse(uri);
      // A file:// URI is already covered by the local file controller.
      if (candidates.isEmpty || parsed.scheme != 'file') {
        candidates.add(VideoPlayerController.contentUri(parsed));
      }
    }
    if (candidates.isEmpty) return;
    Object? last;
    for (final VideoPlayerController next in candidates) {
      try {
        await next.initialize();
        next.setLooping(true);
        next.addListener(_tick);
        await next.play();
        if (!mounted) {
          next.dispose();
          return;
        }
        final VideoPlayerController? old = _controller;
        old?.removeListener(_tick);
        old?.dispose();
        setState(() {
          _controller = next;
          _error = null;
        });
        _restartHide();
        _tick();
        return;
      } on Object catch (exception) {
        last = exception;
        next.dispose();
      }
    }
    if (mounted) setState(() => _error = '${last ?? 'video error'}');
  }

  double get _aspect {
    final VideoPlayerController? c = _controller;
    if (c != null && c.value.isInitialized && c.value.aspectRatio > 0) {
      return c.value.aspectRatio;
    }
    if (widget.sourceWidth > 0 && widget.sourceHeight > 0) {
      return widget.sourceWidth / widget.sourceHeight;
    }
    return 16 / 9;
  }

  void _tick() {
    final VideoPlayerController? c = _controller;
    if (c == null || !c.value.isInitialized) return;
    final int position = c.value.position.inMilliseconds;
    int active = -1;
    for (var i = 0; i < widget.cues.length; i++) {
      final SrtCue cue = widget.cues[i];
      if (position >= cue.startMs && position <= cue.endMs) {
        active = i;
        break;
      }
    }
    final String text =
        active >= 0 ? widget.cues[active].text : widget.fallbackText;
    final bool playing = c.value.isPlaying;
    if (text != _activeText) {
      _activeText = text;
      _startTypewriter(text);
      _intro.forward(from: 0);
      if (mounted) setState(() {});
    } else if (playing != _lastPlaying) {
      _lastPlaying = playing;
      if (mounted) setState(() {});
    }
  }

  void _startTypewriter(String text) {
    _typeTimer?.cancel();
    _visibleChars = text.length;
    if (widget.animation != 'typewriter') return;
    _visibleChars = 0;
    _typeTimer = Timer.periodic(const Duration(milliseconds: 28), (Timer timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_visibleChars >= text.length) {
        timer.cancel();
        return;
      }
      setState(() => _visibleChars++);
    });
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

  String _time(Duration value) {
    final int minutes = value.inMinutes;
    final int seconds = value.inSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    final bool hasVideo = (widget.videoPath?.isNotEmpty ?? false) ||
        (widget.contentUri?.isNotEmpty ?? false);
    if (!hasVideo) {
      return Container(
        height: 150,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          l.livePreview,
          style: TextStyle(
            fontFamily: l.isMyanmar ? kMyanmarFont : null,
            fontSize: 12,
            color: p.muted,
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Icon(Icons.live_tv_rounded, size: 18, color: p.gold),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                l.liveEditing,
                style: TextStyle(
                  fontFamily: l.isMyanmar ? kMyanmarFont : null,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              l.previewAutoFit,
              style: TextStyle(fontSize: 10.5, color: p.muted),
            ),
            const SizedBox(width: 6),
            IconButton(
              onPressed: widget.onEditSubtitles,
              tooltip: l.subtitleEditor,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 32, height: 32),
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.tune_rounded, size: 18, color: p.teal),
            ),
          ],
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final double maxHeight =
                MediaQuery.sizeOf(context).height * 0.42;
            double width = constraints.maxWidth;
            double height = width / _aspect;
            if (height > maxHeight) {
              height = maxHeight;
              width = height * _aspect;
            }
            return Center(
              child: SizedBox(
                width: width,
                height: height,
                child: _player(p, l, width, height),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _player(NaraPalette p, L10n l, double width, double height) {
    final VideoPlayerController? c = _controller;
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: ColoredBox(
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            if (_error != null)
              Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontFamily: l.isMyanmar ? kMyanmarFont : null,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextButton.icon(
                        onPressed: widget.onOpenFull,
                        icon: const Icon(Icons.open_in_new_rounded, size: 16),
                        label: Text(l.watchVideo),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                          textStyle: const TextStyle(fontSize: 11.5),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else if (c == null || !c.value.isInitialized)
              const Center(child: CircularProgressIndicator())
            else
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _toggleControls,
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    Center(
                      child: AspectRatio(
                        aspectRatio: c.value.aspectRatio,
                        child: VideoPlayer(c),
                      ),
                    ),
                    IgnorePointer(child: _overlay(p, l, width, height)),
                    _controls(p, l),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _overlay(NaraPalette p, L10n l, double width, double height) {
    final String text = _activeText;
    final int visible = widget.animation == 'typewriter'
        ? _visibleChars.clamp(0, text.length)
        : text.length;
    final String shown = visible >= text.length
        ? text
        : text.substring(0, visible);
    final double fontSize = (width * widget.subtitleSize).clamp(10.0, 54.0);
    return Stack(
      children: <Widget>[
        if (widget.title.trim().isNotEmpty)
          Positioned(
            left: width * 0.06,
            right: width * 0.06,
            top: height * 0.05,
            child: Text(
              widget.title,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: widget.fontFamily,
                fontSize: (width * 0.045).clamp(11.0, 34.0),
                fontWeight: FontWeight.w800,
                color: Colors.white,
                shadows: const <Shadow>[
                  Shadow(offset: Offset(1, 1), blurRadius: 3, color: Colors.black),
                ],
              ),
            ),
          ),
        if (widget.watermark.trim().isNotEmpty)
          Positioned(
            right: width * 0.05,
            top: height * 0.04,
            child: Text(
              widget.watermark,
              style: TextStyle(
                fontFamily: widget.fontFamily,
                fontSize: (width * 0.026).clamp(8.0, 16.0),
                fontWeight: FontWeight.w600,
                color: Colors.white.withValues(alpha: 0.9),
                shadows: const <Shadow>[
                  Shadow(offset: Offset(1, 1), blurRadius: 2, color: Colors.black),
                ],
              ),
            ),
          ),
        Positioned.fill(child: _animatedSubtitle(p, shown, fontSize)),
      ],
    );
  }

  Widget _animatedSubtitle(NaraPalette p, String text, double fontSize) {
    final Widget content = _subtitleBox(p, text, fontSize);
    final Alignment alignment = switch (widget.subtitlePosition) {
      'top' => switch (widget.subtitleAlign) {
          'left' => Alignment.topLeft,
          'right' => Alignment.topRight,
          _ => Alignment.topCenter,
        },
      'middle' => switch (widget.subtitleAlign) {
          'left' => Alignment.centerLeft,
          'right' => Alignment.centerRight,
          _ => Alignment.center,
        },
      _ => switch (widget.subtitleAlign) {
          'left' => Alignment.bottomLeft,
          'right' => Alignment.bottomRight,
          _ => Alignment.bottomCenter,
        },
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      child: Align(
        alignment: alignment,
        child: AnimatedBuilder(
          animation: Listenable.merge(<Listenable>[_intro, _wave]),
          builder: (BuildContext context, Widget? child) {
            final double t = Curves.easeOut.transform(_intro.value);
            Widget animated = child!;
            switch (widget.animation) {
              case 'slide_up':
                animated = Transform.translate(
                  offset: Offset(0, (1 - t) * 26),
                  child: Opacity(opacity: t, child: animated),
                );
              case 'pop':
                animated = Transform.scale(
                  scale: 0.75 +
                      0.25 * Curves.elasticOut.transform(_intro.value),
                  child: Opacity(opacity: t, child: animated),
                );
              case 'wave':
                final double dy = math.sin(_wave.value * 2 * math.pi) * 3.0;
                animated = Transform.translate(
                  offset: Offset(0, dy),
                  child: animated,
                );
              case 'typewriter':
                break;
              default:
                animated = Opacity(opacity: t, child: animated);
            }
            return animated;
          },
          child: content,
        ),
      ),
    );
  }

  Widget _subtitleBox(NaraPalette p, String text, double fontSize) {
    final Color foreground = Color(widget.textColor);
    final Color background = Color(widget.backgroundColor);
    final int alpha = (widget.backgroundColor >> 24) & 0xFF;
    final double opacity = widget.backgroundOpacity.clamp(0.0, 1.0);
    final bool hasBackground = alpha > 0 && opacity > 0;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: fontSize * 0.35,
        vertical: fontSize * 0.18,
      ),
      decoration: hasBackground
          ? BoxDecoration(
              color: background.withValues(alpha: (alpha / 255) * opacity),
              borderRadius: BorderRadius.circular(fontSize * 0.22),
            )
          : null,
      child: Text(
        text,
        textAlign: switch (widget.subtitleAlign) {
          'left' => TextAlign.left,
          'right' => TextAlign.right,
          _ => TextAlign.center,
        },
        maxLines: widget.subtitleMaxLines,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: widget.fontFamily,
          fontSize: fontSize,
          height: 1.22,
          fontWeight: FontWeight.w700,
          color: foreground,
          shadows: const <Shadow>[
            Shadow(offset: Offset(1.2, 1.2), blurRadius: 2, color: Colors.black),
          ],
        ),
      ),
    );
  }

  Widget _controls(NaraPalette p, L10n l) {
    final VideoPlayerController? c = _controller;
    if (c == null) return const SizedBox.shrink();
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: AnimatedOpacity(
        opacity: _controlsVisible ? 1 : 0,
        duration: const Duration(milliseconds: 180),
        child: IgnorePointer(
          ignoring: !_controlsVisible,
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
                  c,
                  allowScrubbing: true,
                  colors: VideoProgressColors(
                    playedColor: p.gold,
                    bufferedColor: Colors.white.withValues(alpha: 0.3),
                    backgroundColor: Colors.white.withValues(alpha: 0.12),
                  ),
                ),
                Row(
                  children: <Widget>[
                    _miniIcon(
                      c.value.isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      () {
                        if (c.value.isPlaying) {
                          c.pause();
                        } else {
                          c.play();
                        }
                        _restartHide();
                      },
                    ),
                    Text(
                      '${_time(c.value.position)} / ${_time(c.value.duration)}',
                      style: const TextStyle(color: Colors.white, fontSize: 10.5),
                    ),
                    const Spacer(),
                    _miniIcon(Icons.replay_rounded, () {
                      c.seekTo(Duration.zero);
                      c.play();
                      _restartHide();
                    }),
                    _miniIcon(Icons.subtitles_outlined, widget.onEditSubtitles),
                    _miniIcon(Icons.fullscreen_rounded, widget.onOpenFull),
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
      icon: Icon(icon, size: 18, color: Colors.white),
    );
  }
}
