/// Lightweight CPU / RAM sampler used by the live progress monitor.
///
/// Reads `/proc/stat` and `/proc/meminfo` on Android/Linux and falls back to
/// app RSS from `dart:io` elsewhere. Every read is defensive: a missing or
/// unreadable file leaves the previous sample in place instead of throwing.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

@immutable
class SystemSample {
  const SystemSample({
    this.cpu = 0,
    this.appRss = 0,
    this.totalRam = 0,
    this.at = 0,
  });

  /// 0..1 across all cores.
  final double cpu;

  /// Resident set size of this process, in bytes.
  final int appRss;

  /// Total device RAM in bytes (0 when unknown).
  final int totalRam;

  /// Milliseconds since epoch of the sample.
  final int at;

  double get ramFraction =>
      totalRam <= 0 ? 0 : (appRss / totalRam).clamp(0.0, 1.0);

  String get ramLabel {
    if (appRss <= 0) return '—';
    final String used = _mb(appRss);
    return totalRam > 0 ? '$used / ${_mb(totalRam)}' : used;
  }

  static String _mb(int bytes) =>
      '${(bytes / (1024 * 1024)).toStringAsFixed(0)} MB';
}

class SystemMonitor extends ChangeNotifier {
  SystemMonitor({this.interval = const Duration(milliseconds: 900)});

  final Duration interval;

  SystemSample sample = const SystemSample();
  Timer? _timer;
  bool _reading = false;
  int _lastTotalTicks = 0;
  int _lastIdleTicks = 0;

  void start() {
    if (_timer != null) return;
    _tick();
    _timer = Timer.periodic(interval, (_) => _tick());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _tick() async {
    if (_reading) return;
    _reading = true;
    try {
      final double cpu = await _readCpu();
      final int total = await _readTotalRam();
      final int rss = ProcessInfo.currentRss;
      sample = SystemSample(
        cpu: cpu,
        appRss: rss,
        totalRam: total,
        at: DateTime.now().millisecondsSinceEpoch,
      );
      notifyListeners();
    } catch (_) {
      // Keep the previous sample when /proc is unavailable.
    } finally {
      _reading = false;
    }
  }

  Future<double> _readCpu() async {
    if (kIsWeb || Platform.isWindows || Platform.isMacOS) {
      return sample.cpu;
    }
    try {
      final String text = await File('/proc/stat').readAsString();
      final String line = text.split('\n').firstWhere(
        (String item) => item.startsWith('cpu '),
        orElse: () => '',
      );
      if (line.isEmpty) return sample.cpu;
      final List<int> parts = line
          .split(RegExp(r'\s+'))
          .skip(1)
          .map(int.tryParse)
          .whereType<int>()
          .toList(growable: false);
      if (parts.length < 4) return sample.cpu;
      final int idle = parts[3] + (parts.length > 4 ? parts[4] : 0);
      final int total = parts.fold<int>(0, (int sum, int value) => sum + value);
      final int dTotal = total - _lastTotalTicks;
      final int dIdle = idle - _lastIdleTicks;
      _lastTotalTicks = total;
      _lastIdleTicks = idle;
      if (dTotal <= 0) return sample.cpu;
      return ((dTotal - dIdle) / dTotal).clamp(0.0, 1.0);
    } catch (_) {
      return sample.cpu;
    }
  }

  Future<int> _readTotalRam() async {
    if (kIsWeb) return 0;
    try {
      final String text = await File('/proc/meminfo').readAsString();
      for (final String line in text.split('\n')) {
        if (!line.startsWith('MemTotal:')) continue;
        final List<String> parts = line.split(RegExp(r'\s+'));
        final int kb = int.tryParse(parts.length > 1 ? parts[1] : '') ?? 0;
        return kb * 1024;
      }
    } catch (_) {
      // Fall through.
    }
    return 0;
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}
