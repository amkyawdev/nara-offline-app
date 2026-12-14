/// Asks the Nara worker to study the subtitles and write a recap script.
///
/// The worker holds the ModelScope/Groq keys, so the app only sends cues.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:nara_tts/features/auth/services/activation_api.dart';

class RecapCueInput {
  const RecapCueInput({
    required this.startMs,
    required this.endMs,
    required this.text,
  });

  final int startMs;
  final int endMs;
  final String text;
}

class RecapScriptScene {
  const RecapScriptScene({
    required this.startMs,
    required this.endMs,
    required this.narration,
  });

  final int startMs;
  final int endMs;
  final String narration;

  factory RecapScriptScene.fromJson(Map<dynamic, dynamic> value) => RecapScriptScene(
        startMs: (value['startMs'] as num?)?.toInt() ?? 0,
        endMs: (value['endMs'] as num?)?.toInt() ?? 0,
        narration: '${value['narration'] ?? ''}'.trim(),
      );
}

class RecapScript {
  const RecapScript({
    required this.title,
    required this.logline,
    required this.scenes,
    required this.engine,
    required this.model,
  });

  final String title;
  final String logline;
  final List<RecapScriptScene> scenes;
  final String engine;
  final String model;

  String get fullText =>
      scenes.map((RecapScriptScene scene) => scene.narration).join('\n\n');

  /// The script as an SRT document (1-based cues, HH:MM:SS,mmm).
  String get srt {
    final StringBuffer buffer = StringBuffer();
    for (int index = 0; index < scenes.length; index += 1) {
      final RecapScriptScene scene = scenes[index];
      buffer.writeln('${index + 1}');
      buffer.writeln(
          '${_srtTime(scene.startMs)} --> ${_srtTime(scene.endMs)}');
      buffer.writeln(scene.narration);
      buffer.writeln();
    }
    return buffer.toString().trimRight();
  }

  static String _srtTime(int ms) {
    final int value = ms < 0 ? 0 : ms;
    final int hours = value ~/ 3600000;
    final int minutes = (value ~/ 60000) % 60;
    final int seconds = (value ~/ 1000) % 60;
    final int millis = value % 1000;
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(hours)}:${two(minutes)}:${two(seconds)},'
        '${millis.toString().padLeft(3, '0')}';
  }

  factory RecapScript.fromJson(Map<dynamic, dynamic> value) {
    final Object? raw = value['scenes'];
    final List<RecapScriptScene> scenes = raw is List
        ? raw
            .whereType<Map>()
            .map(RecapScriptScene.fromJson)
            .where((RecapScriptScene scene) => scene.narration.isNotEmpty)
            .toList(growable: false)
        : const <RecapScriptScene>[];
    return RecapScript(
      title: '${value['title'] ?? ''}'.trim(),
      logline: '${value['logline'] ?? ''}'.trim(),
      scenes: scenes,
      engine: '${value['engine'] ?? ''}',
      model: '${value['model'] ?? ''}',
    );
  }
}

class RecapScriptService {
  RecapScriptService({String? baseUrl})
      : _baseUrl = (baseUrl ?? ActivationApi.defaultBaseUrl)
            .replaceFirst(RegExp(r'/$'), '');

  final String _baseUrl;

  Future<RecapScript> generate({
    required String email,
    required String license,
    required List<RecapCueInput> cues,
    int targetSeconds = 120,
  }) async {
    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final HttpClientRequest request =
          await client.postUrl(Uri.parse('$_baseUrl/api/recap-script'));
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(<String, Object?>{
        'email': email,
        'license': license,
        'targetSeconds': targetSeconds,
        'cues': cues
            .map((RecapCueInput cue) => <String, Object?>{
                  'startMs': cue.startMs,
                  'endMs': cue.endMs,
                  'text': cue.text,
                })
            .toList(growable: false),
      }));
      final HttpClientResponse response = await request.close();
      final String payload = await response.transform(utf8.decoder).join();
      final Object? decoded = payload.isEmpty ? null : jsonDecode(payload);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final Object? raw = decoded is Map ? decoded['script'] : null;
        if (raw is Map) {
          final RecapScript script = RecapScript.fromJson(raw);
          if (script.scenes.isNotEmpty) return script;
        }
        throw StateError('Recap script တုံ့ပြန်မှု မမှန်ပါ။');
      }
      if (decoded is Map) {
        throw StateError(
          '${decoded['message'] ?? decoded['error'] ?? 'HTTP ${response.statusCode}'}',
        );
      }
      throw StateError('HTTP ${response.statusCode}');
    } on SocketException {
      throw StateError('အင်တာနက် ချိတ်ဆက်မှု မရပါ။');
    } on TimeoutException {
      throw StateError('Recap script ဆာဗာ အချိန်ကျော်သွားပါသည်။');
    } finally {
      client.close(force: true);
    }
  }
}
