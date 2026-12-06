/// The `voice.json` that ships beside each Nara Mini v1 ONNX pair.
///
/// `vocab` maps model characters to token ids, `centers` are the token counts
/// each style vector was trained for, and `styles` are the voice embeddings.
/// Text is tokenised in Dart; the native side only needs `styles`.
library;

import 'dart:convert';

class NaraVoiceMetadata {
  const NaraVoiceMetadata({
    required this.voice,
    required this.sampleRate,
    required this.centers,
    required this.styles,
    required this.vocab,
  });

  final String voice;
  final int sampleRate;
  final List<int> centers;
  final List<List<double>> styles;
  final Map<String, int> vocab;

  /// A style vector whose bucket centre is closest to [tokenCount].
  int styleIndexFor(int tokenCount) {
    var best = 0;
    var bestDelta = double.infinity;
    for (var i = 0; i < centers.length; i++) {
      final double delta = (centers[i] - tokenCount).abs().toDouble();
      if (delta < bestDelta) {
        bestDelta = delta;
        best = i;
      }
    }
    return best;
  }

  factory NaraVoiceMetadata.fromJsonString(String raw) {
    final Map<String, dynamic> json =
        jsonDecode(raw) as Map<String, dynamic>;
    return NaraVoiceMetadata(
      voice: (json['voice'] as String?) ?? 'nara',
      sampleRate: (json['sample_rate'] as num?)?.toInt() ?? 24000,
      centers: (json['centers'] as List<dynamic>)
          .map((dynamic e) => (e as num).toInt())
          .toList(growable: false),
      styles: (json['styles'] as List<dynamic>)
          .map((dynamic row) => (row as List<dynamic>)
              .map((dynamic e) => (e as num).toDouble())
              .toList(growable: false))
          .toList(growable: false),
      vocab: (json['vocab'] as Map<String, dynamic>).map(
        (String key, dynamic value) =>
            MapEntry<String, int>(key, (value as num).toInt()),
      ),
    );
  }
}
