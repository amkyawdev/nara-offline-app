class RecapScene {
  RecapScene({
    required this.startMs,
    required this.endMs,
    required this.score,
    required this.thumbPath,
    this.selected = true,
  });

  final int startMs;
  final int endMs;
  final double score;
  final String thumbPath;
  bool selected;

  int get durationMs => endMs - startMs;

  String get clock {
    String format(int ms) {
      final int total = ms ~/ 1000;
      return '${(total ~/ 60).toString().padLeft(2, '0')}:'
          '${(total % 60).toString().padLeft(2, '0')}';
    }

    return '${format(startMs)} – ${format(endMs)}';
  }

  RecapScene copyWith({bool? selected, int? startMs, int? endMs, String? thumbPath}) =>
      RecapScene(
        startMs: startMs ?? this.startMs,
        endMs: endMs ?? this.endMs,
        score: score,
        thumbPath: thumbPath ?? this.thumbPath,
        selected: selected ?? this.selected,
      );

  factory RecapScene.fromMap(Map<Object?, Object?> map) => RecapScene(
        startMs: (map['startMs'] as num?)?.toInt() ?? 0,
        endMs: (map['endMs'] as num?)?.toInt() ?? 0,
        score: (map['score'] as num?)?.toDouble() ?? 0,
        thumbPath: '${map['thumbPath'] ?? ''}',
      );

  Map<String, Object?> toMap() => <String, Object?>{
        'startMs': startMs,
        'endMs': endMs,
        'score': score,
        'thumbPath': thumbPath,
        'selected': selected,
      };
}
