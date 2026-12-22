/// Live processing monitor: typed stage text, CPU, RAM and progress speed.
library;

import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/palette.dart';
import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/core/settings/app_strings.dart';
import 'package:nara_tts/core/system/system_monitor.dart';

class ProgressMonitor extends StatefulWidget {
  const ProgressMonitor({
    super.key,
    required this.progress,
    required this.stage,
    this.myanmar = false,
  });

  final double progress;
  final String stage;
  final bool myanmar;

  @override
  State<ProgressMonitor> createState() => _ProgressMonitorState();
}

class _ProgressMonitorState extends State<ProgressMonitor>
    with TickerProviderStateMixin {
  final SystemMonitor _monitor = SystemMonitor();

  late final AnimationController _type = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..forward();
  late final AnimationController _blink = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  late final Animation<double> _cursor = Tween<double>(
    begin: 0.1,
    end: 1,
  ).animate(_blink);

  double _speed = 0;
  double _lastProgress = 0;
  int _lastAt = 0;

  @override
  void initState() {
    super.initState();
    _lastProgress = widget.progress;
    _lastAt = DateTime.now().millisecondsSinceEpoch;
    _monitor.start();
    _restartTyping();
  }

  @override
  void didUpdateWidget(covariant ProgressMonitor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stage != widget.stage) _restartTyping();
    _trackSpeed();
  }

  void _restartTyping() {
    final int ms = (widget.stage.length * 32).clamp(300, 1400);
    _type.duration = Duration(milliseconds: ms);
    _type.forward(from: 0);
  }

  /// Percentage points per second, smoothed so the number does not flicker.
  void _trackSpeed() {
    final int now = DateTime.now().millisecondsSinceEpoch;
    final double seconds = (now - _lastAt) / 1000;
    if (seconds < 0.2) return;
    final double delta = widget.progress - _lastProgress;
    if (delta >= 0) {
      final double instant = delta * 100 / seconds;
      _speed = _speed <= 0 ? instant : _speed * 0.55 + instant * 0.45;
    }
    _lastProgress = widget.progress;
    _lastAt = now;
  }

  @override
  void dispose() {
    _monitor.dispose();
    _type.dispose();
    _blink.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    final String stage = widget.stage.trim().isEmpty
        ? l.monitorWaiting
        : widget.stage.trim();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
      decoration: BoxDecoration(
        color: p.cream,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.ink.withValues(alpha: 0.08)),
      ),
      child: ListenableBuilder(
        listenable: _monitor,
        builder: (BuildContext context, Widget? _) {
          final SystemSample sample = _monitor.sample;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  FadeTransition(
                    opacity: _cursor,
                    child: Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: p.teal,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      l.monitorTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: widget.myanmar ? kMyanmarFont : null,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.2,
                        color: p.muted,
                      ),
                    ),
                  ),
                  Text(
                    '${(widget.progress * 100).toStringAsFixed(0)}%',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: p.teal,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              // Animated script: characters are revealed progressively.
              AnimatedBuilder(
                animation: _type,
                builder: (BuildContext context, Widget? _) {
                  final int chars = (stage.length * _type.value).round().clamp(
                    0,
                    stage.length,
                  );
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          stage.substring(0, chars),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: widget.myanmar ? kMyanmarFont : null,
                            fontSize: 12,
                            height: 1.35,
                            fontWeight: FontWeight.w700,
                            color: p.ink,
                          ),
                        ),
                      ),
                      FadeTransition(
                        opacity: _cursor,
                        child: Text(
                          '▌',
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.3,
                            color: p.teal,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 6),
              _Meter(value: widget.progress, color: p.teal, height: 5),
              const SizedBox(height: 8),
              _Metric(
                label: l.monitorCpu,
                value: '${(sample.cpu * 100).toStringAsFixed(0)}%',
                fraction: sample.cpu,
                color: p.gold,
              ),
              const SizedBox(height: 5),
              _Metric(
                label: l.monitorRam,
                value: sample.ramLabel,
                fraction: sample.ramFraction,
                color: p.teal,
              ),
              const SizedBox(height: 5),
              _Metric(
                label: l.monitorSpeed,
                value: '${_speed.toStringAsFixed(1)} %/s',
                fraction: (_speed / 20).clamp(0.0, 1.0),
                color: p.gold,
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.label,
    required this.value,
    required this.fraction,
    required this.color,
  });

  final String label;
  final String value;
  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    return Row(
      children: <Widget>[
        SizedBox(
          width: 44,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: p.muted,
            ),
          ),
        ),
        SizedBox(
          width: 96,
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: p.ink,
            ),
          ),
        ),
        Expanded(
          child: _Meter(
            value: fraction.clamp(0.0, 1.0),
            color: color,
            height: 4,
          ),
        ),
      ],
    );
  }
}

class _Meter extends StatelessWidget {
  const _Meter({
    required this.value,
    required this.color,
    required this.height,
  });

  final double value;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final double fraction = value.clamp(0.0, 1.0);
    return SizedBox(
      height: height,
      width: double.infinity,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints box) {
          return ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: Stack(
              children: <Widget>[
                Positioned.fill(
                  child: ColoredBox(color: p.ink.withValues(alpha: 0.10)),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: SizedBox(
                    width: box.maxWidth * fraction,
                    height: height,
                    child: ColoredBox(color: color),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
