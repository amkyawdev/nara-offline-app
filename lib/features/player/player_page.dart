import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/palette.dart';
import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/core/platform/nara_method_channel.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/core/settings/app_strings.dart';
import 'package:nara_tts/features/player/audio_controls.dart';

/// Plays a rendered WAV/MP3 file: play, pause, seek, replay and share.
class PlayerPage extends StatefulWidget {
  const PlayerPage({super.key, required this.path, this.title});

  final String path;
  final String? title;

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> {
  final NaraEngine _engine = NaraEngine();

  PlaybackState? _state;
  Timer? _poll;
  double? _dragMs;
  bool _busy = true;
  String? _error;

  int get _positionMs => (_dragMs ?? (_state?.positionMs ?? 0).toDouble()).round();

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final L10n l = context.l10n;
    try {
      final PlaybackState state = await _engine.playFile(widget.path);
      if (!mounted) return;
      setState(() {
        _state = state;
        _error = null;
      });
      _pollPosition();
    } on Object catch (exception) {
      if (!mounted) return;
      setState(() => _error = '${l.openError} - $exception');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _pollPosition() {
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(milliseconds: 300), (_) async {
      if (_dragMs != null) return;
      try {
        final PlaybackState next = await _engine.playerState();
        if (!mounted) return;
        setState(() => _state = next);
      } on Object catch (_) {
        // A closed player reports nothing; the controls stay where they were.
      }
    });
  }

  Future<void> _toggle() async {
    final L10n l = context.l10n;
    final PlaybackState? current = _state;
    if (current == null) return;
    setState(() => _busy = true);
    try {
      final PlaybackState next = current.playing
          ? await _engine.pauseFile()
          : await _engine.resumeFile();
      if (!mounted) return;
      setState(() => _state = next);
    } on Object catch (exception) {
      if (!mounted) return;
      setState(() => _error = '${l.openError} - $exception');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _seek(int positionMs) async {
    try {
      final PlaybackState next = await _engine.seekFile(positionMs);
      if (!mounted) return;
      setState(() => _state = next);
    } on Object catch (_) {
      // Seeking past the end simply keeps the last position.
    }
  }

  Future<void> _restart() async {
    setState(() => _busy = true);
    await _seek(0);
    if (!mounted) {
      return;
    }
    final PlaybackState? current = _state;
    if (current != null && !current.playing) {
      final PlaybackState next = await _engine.resumeFile();
      if (!mounted) return;
      setState(() => _state = next);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _share() async {
    final L10n l = context.l10n;
    try {
      await _engine.shareFile(widget.path);
    } on Object catch (exception) {
      if (!mounted) return;
      setState(() => _error = '${l.shareError} - $exception');
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    unawaited(_engine.stopFile());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: p.teal,
        foregroundColor: p.onTeal,
        title: Text(
          widget.title ?? l.playerTitle,
          style: kBurmeseBody.copyWith(color: p.onTeal),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 28, 22, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Text(
                    _error!,
                    style: kBurmeseBody.copyWith(color: p.gold),
                  ),
                ),
              if (_state == null && _busy)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 40),
                  child: Center(
                    child: CircularProgressIndicator(color: p.gold),
                  ),
                )
              else
                AudioControls(
                  state: _state,
                  busy: _busy,
                  positionMs: _positionMs,
                  onToggle: _toggle,
                  onSeekStart: () => setState(() => _dragMs = _positionMs.toDouble()),
                  onSeek: (int value) => setState(() => _dragMs = value.toDouble()),
                  onSeekEnd: (int value) {
                    setState(() => _dragMs = null);
                    _seek(value);
                  },
                  onRestart: _restart,
                  onShare: _share,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
