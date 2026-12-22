/// Asks the Nara worker's scene-selection prompt which shots to keep.
///
/// The worker owns the model keys; the app only sends numbered scenes with
/// their transcript lines. Any failure returns null so the local continuity
/// rules stay in charge.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:nara_tts/features/auth/services/activation_api.dart';
import 'package:nara_tts/features/recap/models/recap_scene.dart';
import 'package:nara_tts/features/tts/services/nara_frontend.dart';

class SceneSelectionScene {
  const SceneSelectionScene({
    required this.startMs,
    required this.endMs,
    required this.text,
  });

  final int startMs;
  final int endMs;
  final String text;

  Map<String, Object?> toMap() => <String, Object?>{
    'startMs': startMs,
    'endMs': endMs,
    'text': text,
  };
}

class SceneSelectionResult {
  const SceneSelectionResult({
    required this.keep,
    required this.reason,
    required this.engine,
    required this.model,
  });

  /// Indices into the scene list sent to the worker.
  final List<int> keep;
  final String reason;
  final String engine;
  final String model;
}

class SceneSelectionService {
  SceneSelectionService({String? baseUrl})
    : _baseUrl = (baseUrl ?? ActivationApi.defaultBaseUrl).replaceAll(
        RegExp(r'/+$'),
        '',
      );

  final String _baseUrl;

  Future<SceneSelectionResult?> select({
    required String email,
    required String license,
    required List<SceneSelectionScene> scenes,
    required int movieMs,
    required int minSeconds,
    required int maxSeconds,
  }) async {
    if (scenes.length < 2) return null;
    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final HttpClientRequest request = await client.postUrl(
        Uri.parse('$_baseUrl/api/recap-script'),
      );
      request.headers.contentType = ContentType.json;
      request.write(
        jsonEncode(<String, Object?>{
          'mode': 'select',
          'email': email,
          'license': license,
          'movieMs': movieMs,
          'minSeconds': minSeconds,
          'maxSeconds': maxSeconds,
          'scenes': scenes
              .map((SceneSelectionScene scene) => scene.toMap())
              .toList(growable: false),
        }),
      );
      final HttpClientResponse response = await request.close();
      final String payload = await response.transform(utf8.decoder).join();
      if (response.statusCode < 200 || response.statusCode >= 300) return null;
      final Object? decoded = payload.isEmpty ? null : jsonDecode(payload);
      if (decoded is! Map) return null;
      final Object? raw = decoded['keep'];
      if (raw is! List) return null;
      final List<int> keep = raw
          .map((Object? value) => value is num ? value.toInt() : -1)
          .where((int value) => value >= 0 && value < scenes.length)
          .toSet()
          .toList(growable: false)
        ..sort();
      if (keep.isEmpty) return null;
      return SceneSelectionResult(
        keep: keep,
        reason: '${decoded['reason'] ?? ''}',
        engine: '${decoded['engine'] ?? 'cloud'}',
        model: '${decoded['model'] ?? ''}',
      );
    } on Object {
      return null;
    } finally {
      client.close(force: true);
    }
  }
}

/// Builds the text for each detected scene from the current subtitle cues.
List<SceneSelectionScene> scenesWithText({
  required List<RecapScene> scenes,
  required List<SrtCue> cues,
}) {
  final List<SceneSelectionScene> result = <SceneSelectionScene>[];
  for (final RecapScene scene in scenes) {
    final StringBuffer buffer = StringBuffer();
    for (final SrtCue cue in cues) {
      if (cue.startMs >= scene.startMs && cue.startMs < scene.endMs) {
        final String text = cue.text.trim();
        if (text.isNotEmpty) {
          buffer
            ..write(text)
            ..write(' ');
        }
      }
    }
    result.add(
      SceneSelectionScene(
        startMs: scene.startMs,
        endMs: scene.endMs,
        text: buffer.toString().trim(),
      ),
    );
  }
  return result;
}
